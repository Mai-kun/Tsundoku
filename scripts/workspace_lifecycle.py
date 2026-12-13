#!/usr/bin/env python3
"""Register and safely retire sibling Git worktrees. Run from the primary dev checkout.

A sweep is a preview unless --apply is given. Agent shutdown, successful tests,
integration verification, evidence retention and absence of open handles require
explicit owner confirmation. Process checks supplement those attestations. No
sweep deletes branches, stops processes or removes unregistered directories.
"""

import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import uuid


WINDOWS = os.name == "nt"
ATTESTATIONS = ("owner-stopped", "tests-passed", "integration-passed", "evidence-retained", "idle")
FAILURES = (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError)


def now():
    return datetime.now(timezone.utc).isoformat()


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def git(repo, *args):
    result = subprocess.run(
        ["git", "-C", str(repo), *args], stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, check=False, timeout=120,
    )
    require(result.returncode == 0, f"git {args[0]} failed")
    return result.stdout.decode("utf-8").rstrip("\r\n")


def save(path, data):
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex)
    with temporary.open("x", encoding="utf-8") as file:
        json.dump(data, file, indent=2)
        file.write("\n")
        file.flush()
        os.fsync(file.fileno())
    temporary.replace(path)


def lock(file):
    # The OS releases this lock even when the orchestrator dies.
    if WINDOWS:
        import msvcrt
        msvcrt.locking(file.fileno(), msvcrt.LK_NBLCK, 1)
    else:
        import fcntl
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)


def check_processes(path):
    if WINDOWS:
        # Keep command lines in the inspecting process. Never include them in reports.
        command = r"""
$ErrorActionPreference = 'Stop'
$target = $env:TSUNDOKU_WORKTREE.Replace('/', '\')
$inventory = @(Get-CimInstance Win32_Process)
if (!$inventory.Count) { throw 'No inventory' }
foreach ($p in $inventory) {
    foreach ($s in @($p.CommandLine, $p.ExecutablePath)) {
        if ($s -and $s.Replace('/', '\').IndexOf($target, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            Write-Output $p.ProcessId
            break
        }
    }
}
"""
        result = subprocess.run(
            ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command],
            env=dict(os.environ, TSUNDOKU_WORKTREE=str(path)), capture_output=True, timeout=45,
        )
        require(result.returncode == 0, "process inspection failed")
        require(not result.stdout.strip(), "process references worktree")
        return

    proc = Path("/proc")
    require((proc / "self").exists(), "process inspection unavailable")
    for folder in proc.iterdir():
        if not folder.name.isdigit():
            continue
        try:
            if folder.stat().st_uid != os.getuid():
                continue
            require(os.fsencode(path) not in (folder / "cmdline").read_bytes(),
                    "process references worktree")
            for link in (folder / "cwd", folder / "exe", *(folder / "fd").iterdir()):
                try:
                    require(not Path(os.readlink(link)).is_relative_to(path),
                            "process uses worktree")
                except FileNotFoundError:
                    continue
        except (FileNotFoundError, ProcessLookupError):
            continue


def check_windows_handles(path):
    # A running child can have a cwd or open file in the tree with no path in
    # its command line. Probe for sharing violations before Git touches files.
    import ctypes
    from ctypes import wintypes

    api = ctypes.WinDLL("kernel32", use_last_error=True)
    api.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                               ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
    api.CreateFileW.restype = wintypes.HANDLE
    api.CloseHandle.argtypes = [wintypes.HANDLE]
    api.CloseHandle.restype = wintypes.BOOL

    def inspect(entry):
        require(not entry.lstat().st_file_attributes & 0x400, "reparse point in worktree")
        # DELETE access, exclusive, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS.
        # No delete-on-close flag, data reads or writes.
        handle = api.CreateFileW(str(entry), 0x10000, 0, None, 3, 0x02000000, None)
        if handle == wintypes.HANDLE(-1).value:
            raise OSError(ctypes.get_last_error(), "worktree busy or handle probe denied")
        require(api.CloseHandle(handle), "could not close probe handle")

    def denied(error):
        raise error

    inspect(path)
    for folder, directories, files in os.walk(path, onerror=denied):
        for name in directories + files:
            inspect(Path(folder) / name)


def validate(record, root, run):
    for key in ("task", "agent", "owner", "created", "eligibility"):
        require(isinstance(record[key], str) and record[key].strip(), f"missing {key}")
    require(re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._-]*", record["agent"]), "invalid agent ID")
    require(re.fullmatch("[0-9a-f]{40,64}", record["base"]), "invalid base")
    require(record["branch"].startswith("task/"), "expected task/... branch")
    path = Path(record["path"])
    require(path.is_absolute() and path.parent == root.parent and path != root
            and path.resolve() == path, "expected a physical sibling of the primary checkout")
    evidence = run / record["agent"]
    require(Path(record["evidence"]) == evidence and evidence.resolve() == evidence,
            "evidence must be in the run directory")
    return path


def registration(root, path, branch, head):
    require(re.fullmatch("[0-9a-f]{40,64}", head), "expected full commit ID")
    records = git(root, "worktree", "list", "--porcelain", "-z").split("\0\0")
    for entry in records:
        fields = dict(line.partition(" ")[::2] for line in entry.split("\0") if line)
        if Path(fields["worktree"]) == path:
            require(fields.get("branch") == "refs/heads/" + branch and fields["HEAD"] == head,
                    "worktree branch or HEAD changed")
            require("locked" not in fields and "prunable" not in fields, "locked or stale worktree")
            admin = Path(git(path, "rev-parse", "--absolute-git-dir")).resolve(strict=True)
            require(admin.parent == root / ".git" / "worktrees" and
                    Path((admin / "gitdir").read_text(encoding="utf-8").strip()) == path / ".git",
                    "worktree administration directory mismatch")
            return admin / "tsundoku-owner.json"
    raise ValueError("unregistered worktree")


def identity(record, path):
    keys = ("task", "agent", "owner", "branch", "base", "created", "evidence", "nonce")
    return {key: record[key] for key in keys} | {
        "path": str(path), "file_id": path.stat().st_ino,
    }


def bind(record, root, run, head):
    require(record["state"] in ("active", "planned") and "nonce" not in record,
            "already bound or not active")
    path = validate(record, root, run)
    marker = registration(root, path, record["branch"], head)
    git(root, "merge-base", "--is-ancestor", record["base"], head)
    Path(record["evidence"]).mkdir(exist_ok=True)
    record["nonce"] = uuid.uuid4().hex
    with marker.open("x", encoding="utf-8") as file:
        json.dump(identity(record, path), file)
    record.update(state="active", bound=now())


def check_owner(record, root, run, head):
    path = validate(record, root, run)
    require(Path(record["evidence"]).is_dir(), "evidence directory missing")
    marker = registration(root, path, record["branch"], head)
    require(json.loads(marker.read_text(encoding="utf-8")) == identity(record, path),
            "owner or checkout identity changed")
    git(root, "merge-base", "--is-ancestor", record["base"], head)
    git(root, "merge-base", "--is-ancestor", head, "refs/heads/dev")
    return path


def create(args, root, run, records):
    record = dict(task=args.task, agent=args.agent, owner=args.owner, created=now(),
                  base=git(root, "rev-parse", "--verify", "--end-of-options", args.base + "^{commit}"),
                  path=args.path, branch=args.branch, evidence=str(run / args.agent),
                  eligibility="complete, integrated, clean and idle", state="planned")
    path = validate(record, root, run)
    require(not path.exists() and not Path(record["evidence"]).exists(), "path already exists")
    require(not any(r["agent"] == args.agent or Path(r["path"]) == path for r in records),
            "resource already registered")
    git(root, "check-ref-format", "--branch", args.branch)
    records.append(record)
    save(run / "resources.json", records)
    git(root, "worktree", "add", "--quiet", "-b", args.branch, str(path), record["base"])
    bind(record, root, run, record["base"])


def clean(path):
    require(not git(path, "status", "--porcelain", "--untracked-files=all", "--ignored",
                    "--ignore-submodules=none"), "tracked, untracked or ignored changes")
    require(all(line.startswith("H ") for line in git(path, "ls-files", "-v", "-z").split("\0")
                if line), "hidden index entries")


def sweep(records, root, run, apply, **metadata):
    report = dict(timestamp=now(), apply=apply, resources=[], **metadata)
    output = run / f"cleanup-{uuid.uuid4().hex}.json"
    try:
        for record in records:
            outcome = dict(agent=record.get("agent"), path=record.get("path"), action="retained")
            report["resources"].append(outcome)
            try:
                require(record.get("state") == "complete", "not a completed resource")
                require(all(record.get(key) is True for key in ATTESTATIONS), "missing attestation")
                require(not any(other is not record and (
                    record["agent"] == other.get("agent") or record["branch"] == other.get("branch")
                    or Path(record["path"]) == Path(other.get("path", ""))
                ) for other in records), "ambiguous resource registration")
                path = check_owner(record, root, run, record["head"])
                check_processes(path)
                clean(path)
                if WINDOWS:
                    check_windows_handles(path)
                if apply:
                    # Revalidate identity and cleanliness after slow process/file probes.
                    check_owner(record, root, run, record["head"])
                    clean(path)
                    git(root, "worktree", "remove", str(path))
                    record.update(state="removed", removed=now())
                    save(run / "resources.json", records)
                    outcome.update(action="removed")
                else:
                    outcome.update(action="eligible")
            except FAILURES as error:
                outcome.update(reason=str(error))
    finally:
        save(output, report)
    print(json.dumps(report, indent=2))


@contextmanager
def inventory(run, allow_new=False):
    manifest = run / "resources.json"
    require(not manifest.is_symlink(), "manifest link refused")
    with (run / ".lifecycle.lock").open("a+b") as handle:
        lock(handle)
        records = ([] if allow_new and not manifest.exists()
                   else json.loads(manifest.read_text(encoding="utf-8-sig")))
        require(isinstance(records, list) and all(isinstance(r, dict) for r in records),
                "expected resource array")
        yield manifest, records


def guard(root, run, command, apply):
    # The orchestrator can create resources and confirm completion in child
    # commands. Hold no manifest lock while it runs. Never record its argv.
    with inventory(run, allow_new=True) as (manifest, records):
        if not manifest.exists():
            save(manifest, records)
    exit_code = None
    try:
        exit_code = subprocess.run(command, check=False).returncode
        return exit_code
    finally:
        with inventory(run) as (_, records):
            sweep(records, root, run, apply, command_exit=exit_code)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", required=True, type=Path, help="reports/<phase>/<run-id>")
    sub = parser.add_subparsers(dest="action", required=True)
    create_parser = sub.add_parser("create", help="register before creating a new sibling worktree")
    for name in ("task", "agent", "owner", "branch", "path"):
        create_parser.add_argument("--" + name, required=True)
    create_parser.add_argument("--base", default="dev")
    adopt = sub.add_parser("bind", help="attest and bind an already registered resource")
    complete = sub.add_parser("complete", help="attest completion after verified integration into dev")
    for action in (adopt, complete):
        action.add_argument("--agent", required=True)
        action.add_argument("--head", required=True)
    for check in ATTESTATIONS:
        complete.add_argument("--" + check, required=True, action="store_true")
    sub.add_parser("sweep", help="report all resources and optionally remove eligible ones").add_argument(
        "--apply", action="store_true")
    wrapper = sub.add_parser("guard", help="run an orchestrator and always sweep on exit")
    wrapper.add_argument("--apply", action="store_true")
    wrapper.add_argument("command", nargs=argparse.REMAINDER, help="-- PROGRAM [ARG ...]")
    args = parser.parse_args()
    root = Path.cwd().resolve()
    require(not any(name in os.environ for name in
                    ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE")),
            "unset Git repository overrides before running")
    require(Path(git(root, "rev-parse", "--absolute-git-dir")) == root / ".git"
            and git(root, "symbolic-ref", "HEAD") == "refs/heads/dev", "run from primary dev")
    run = args.run.absolute()
    require(run.parent.parent == root / "reports" and run.resolve() == run, "invalid run directory")
    if args.action in ("create", "guard"):
        run.mkdir(parents=True, exist_ok=True)
    if args.action == "guard":
        command = args.command[1:] if args.command[:1] == ["--"] else args.command
        require(command, "guard requires a command after --")
        signal.signal(signal.SIGTERM, signal.default_int_handler)
        if WINDOWS:
            signal.signal(signal.SIGBREAK, signal.default_int_handler)
        sys.exit(guard(root, run, command, args.apply))
    with inventory(run, args.action == "create") as (manifest, records):
        if args.action == "sweep":
            sweep(records, root, run, args.apply)
            return
        if args.action == "create":
            create(args, root, run, records)
        else:
            matches = [r for r in records if r.get("agent") == args.agent]
            require(len(matches) == 1, "expected exactly one matching agent")
            record = matches[0]
            if args.action == "bind":
                bind(record, root, run, args.head)
            else:
                require(record["state"] == "active", "not active")
                check_owner(record, root, run, args.head)
                record.update(state="complete", head=args.head, completed=now())
                record.update(dict.fromkeys(ATTESTATIONS, True))
        save(manifest, records)


if __name__ == "__main__":
    try:
        main()
    except FAILURES as error:
        print(f"Workspace lifecycle refused: {error}", file=sys.stderr)
        sys.exit(1)
