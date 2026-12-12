"""Exercise a signed test-only AppImage update through the published backend."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from urllib.error import HTTPError, URLError
from urllib.request import build_opener, ProxyHandler, Request


OPEN = build_opener(ProxyHandler({}))


def wait_for(predicate, seconds=100):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            value = predicate()
            if value:
                return value
        except (FileNotFoundError, ConnectionError, URLError, TimeoutError, json.JSONDecodeError):
            pass
        time.sleep(0.06)
    raise AssertionError("AppImage fixture did not reach expected state before deadline")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


class Install:
    def __init__(self, base, transfer, old, mode, evidence, data_base=None, desktop=False):
        self.base = base
        self.application = base / "application"
        self.application.mkdir()
        self.data = (data_base or base) / "library"
        self.data_argument = str(self.data) if data_base else self.data.name
        self.desktop = desktop
        self.preferences_last_write = 0
        self.data.mkdir()
        self.transfer = transfer
        self.evidence = evidence
        self.live = self.application / "My library.AppImage"
        shutil.copyfile(old, self.live)
        self.live.chmod(0o750)
        self.target = self.application / "launcher"
        self.target.symlink_to(self.live.name)
        self.previous = digest(self.live)
        self.mode = mode
        self.settings = self.application / "settings.jsonc"
        self.settings.write_text('{"fixture":"keep app-side settings"}')
        self.storage = self.application / "storage.json"
        self.storage.write_text('{"storageMode":"portable"}')
        self.connections = self.application / "connections.json"
        self.connections.write_text('{"profiles":[{"id":"fixture","url":"https://profiles.example.test"}]}')
        self.protected = {path: path.read_bytes() for path in (self.settings, self.storage, self.connections)}
        self.marker = self.data / "server-instance.json"
        self.active_transfer = self.data / ".tsundoku-update-transfer" / "active"
        self.media = self.data / "media" / "fixture.jpg"
        self.media.parent.mkdir()
        self.media.write_bytes(b"fixture cover")
        self.children = []
        self.preferences = base / "isolated-home/dev.tsundoku.tsundoku_flutter/shared_preferences.json"
        self.saved_profile = {"id": "keep-fixture-profile", "name": "Saved fixture profile",
                              "url": "https://profiles.example.test", "isLocalAuto": False}
        if desktop:
            self.preferences.parent.mkdir(parents=True)
            data = json.dumps({"profiles": [self.saved_profile], "activeProfileId": self.saved_profile["id"]})
            self.preferences.write_text(json.dumps({"flutter.tsundoku_server_connections": data}))
        self.environment = {key: value for key, value in os.environ.items()
                            if not key.startswith(("TSUNDOKU_", "APPIMAGE", "ASPNETCORE_"))}
        for key in ("APPDIR", "ARGV0", "OWD", "TARGET_APPIMAGE", "LD_PRELOAD"):
            self.environment.pop(key, None)
        self.environment.update(
            TMPDIR=str(transfer), XDG_DATA_HOME=str(base / "isolated-home"),
            XDG_CONFIG_HOME=str(base / "isolated-config"), DOTNET_RUNNING_IN_CONTAINER="false",
        )
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            self.port = sock.getsockname()[1]

    def request(self, route, method="GET", body=None):
        data = json.dumps(body).encode() if body is not None else None
        headers = {"Content-Type": "application/json"} if data is not None else {}
        call = Request(f"http://127.0.0.1:{self.port}{route}", method=method, data=data, headers=headers)
        try:
            response = OPEN.open(call, timeout=1)
        except HTTPError as error:
            response = error
        with response:
            content = response.read()
            return response.status, json.loads(content) if content else None

    def start(self):
        arguments = [str(self.target)]
        if self.mode == "extract":
            # Use the CLI form to verify that restart preserves extraction even though the runtime strips this flag.
            arguments.append("--appimage-extract-and-run")
        if not self.desktop:
            arguments.append("--headless")
        arguments.extend(["--host", "127.0.0.1", "--port", str(self.port),
                          "--data-dir", self.data_argument])
        with self.evidence.open("ab") as log:
            process = subprocess.Popen(arguments, cwd=self.base, env=self.environment,
                                       stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        self.children.append(process)
        return process

    def set_release(self, release):
        self.environment.update(
            TSUNDOKU_PHASE33_FIXTURE_ROOT=str(release),
            TSUNDOKU_GITHUB_REPO="phase33-fixture/tsundoku",
            TSUNDOKU_UPDATE_PUBLIC_KEY_FILE=str(release / "trusted.pem"),
            TSUNDOKU_ENABLE_SIGNED_SELF_UPDATE="1",
        )

    def ready(self, prior_pid=None):
        def probe():
            pid = json.loads(self.marker.read_text())["pid"]
            return pid if pid != prior_pid and self.request("/healthz")[0] == 204 else None

        return wait_for(probe)

    def verify_mode(self, pid, private=False, original_temp=False):
        mountinfo = Path(f"/proc/{pid}/mountinfo").read_text()
        environment = Path(f"/proc/{pid}/environ").read_bytes().split(b"\0")
        paths = [entry for entry in environment if entry.startswith(b"APPDIR=")]
        assert len(paths) == 1, paths
        appdir = paths[0].removeprefix(b"APPDIR=").decode()
        if self.mode == "extract":
            extracted = Path(appdir)
            assert extracted.name.startswith("appimage_extracted_"), appdir
            if private:
                assert extracted.parent.parent == self.journal, appdir
                assert extracted.parent.stat().st_mode & 0o777 == 0o700, appdir
        else:
            mount_point = appdir.replace(chr(92), chr(92) + "134").replace(" ", chr(92) + "040")
            assert any(line.split()[4] == mount_point and " - fuse" in line
                       for line in mountinfo.splitlines()), appdir
        if original_temp:
            assert b"TMPDIR=" + os.fsencode(self.transfer) in environment
            assert not any(entry.startswith(b"TSUNDOKU_APPIMAGE_PROCESS_TMPDIR=") for entry in environment)
            if private and self.mode == "extract":
                assert len(os.fsencode(Path(appdir).parent)) > 108
            wait_for(lambda: any(path.is_socket() for path in
                                 self.transfer.glob(f"CoreFxPipe_tsundoku-ui-*-{self.port}")), seconds=15)

    def verify_desktop(self, server):
        if not self.desktop:
            return

        def visible():
            windows = subprocess.run(["xdotool", "search", "--onlyvisible", "--name", "^Tsundoku"],
                                     stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            for window in windows.stdout.splitlines():
                result = subprocess.run(["xdotool", "getwindowpid", window],
                                        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
                if result.returncode:
                    continue
                pid = int(result.stdout.strip())
                status = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1]
                if int(status.split()[1]) == server:
                    return window
            return None

        wait_for(visible, seconds=30)

        def loaded_profile():
            written_at = self.preferences.stat().st_mtime_ns
            if written_at <= self.preferences_last_write:
                return None
            preferences = json.loads(self.preferences.read_text())
            connections = json.loads(preferences["flutter.tsundoku_server_connections"])
            if self.saved_profile not in connections["profiles"]:
                return None
            return written_at if any(
                profile["url"] == f"http://127.0.0.1:{self.port}" and
                profile["id"] == connections["activeProfileId"] for profile in connections["profiles"]
            ) else None

        self.preferences_last_write = wait_for(loaded_profile, seconds=15)

    @property
    def journal(self):
        return self.application / (".tsundoku-appimage-update-" +
                                   hashlib.sha256(self.live.name.encode()).hexdigest())

    def seed(self):
        status, item = self.request("/api/media", "POST", {"title": "Keep through update", "type": "movie"})
        assert status in (200, 201), (status, item)
        return item["id"]

    def preserved(self, media_id):
        assert self.request(f"/api/media/{media_id}")[1]["title"] == "Keep through update"
        assert self.media.read_bytes() == b"fixture cover"
        assert all(path.read_bytes() == content for path, content in self.protected.items())
        assert self.target.is_symlink() and self.target.readlink() == Path(self.live.name)
        assert self.live.stat().st_mode & 0o777 == 0o750
        assert self.live.stat().st_uid == os.geteuid() and self.live.stat().st_gid == self.application.stat().st_gid

    def cleanup(self):
        try:
            self.request("/api/system/shutdown", "POST")
            wait_for(lambda: not self.marker.exists(), seconds=15)
        except (AssertionError, ConnectionError, URLError, TimeoutError):
            pass
        for process in self.children:
            try:
                process.wait(timeout=8)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait(timeout=8)
        if self.mode == "fuse":
            base = str(self.transfer).replace(chr(92), chr(92) + "134").replace(" ", chr(92) + "040") + "/"
            wait_for(lambda: not any(line.split()[4].startswith(base) and " - fuse" in line for line in
                                     Path("/proc/self/mountinfo").read_text().splitlines()), seconds=20)


def prepare(signer, candidate, root, tag, variant):
    subprocess.run([sys.executable, str(signer), str(candidate), str(root),
                    "--asset-name", "Tsundoku.AppImage", "--tag", tag, "--variant", variant],
                   check=True)


def exercise(args, label, mode, variant="valid", candidate=None, tag="v0.9.1", outcome="commit",
             transfer_root=None, install_root=None, expect_windowless=False, failure_text=None):
    with tempfile.TemporaryDirectory(prefix="tsundoku-appimage-", dir=install_root) as directory, \
         tempfile.TemporaryDirectory(prefix="tsundoku-appimage-transfer-", dir=transfer_root) as transfer:
        base = Path(directory)
        payload = candidate or args.new
        release = Path(transfer) / "release"
        prepare(args.signer, payload, release, tag, variant)
        case = Install(base, Path(transfer), args.old, mode, args.evidence / f"{label}.log",
                       data_base=Path(transfer) if transfer_root or install_root else None, desktop=args.desktop)
        case.set_release(release)
        if transfer_root is not None:
            assert case.live.stat().st_dev != case.transfer.stat().st_dev
        try:
            case.start()
            owner = case.ready()
            case.verify_mode(owner, original_temp=args.check_original_tmpdir)
            case.verify_desktop(owner)
            media = case.seed()
            status, details = case.request("/api/system/updates/apply", "POST")
            if outcome in ("commit", "rollback"):
                assert status == 202, (status, details)
                if expect_windowless:
                    trial = case.ready(owner)
                    wait_for(lambda: subprocess.run(
                        ["pgrep", "-P", str(trial), "-x", "sleep"],
                        stdout=subprocess.DEVNULL, check=False
                    ).returncode == 0, seconds=15)
                    assert (case.journal / "pending").is_dir()
                    assert digest(case.live) == digest(payload)

                def completed():
                    failure = case.journal / "last-failure.txt"
                    pending = case.journal / "pending"
                    if outcome == "rollback":
                        return failure.is_file() and not pending.exists()
                    return digest(case.live) == digest(payload) and not pending.exists()

                wait_for(completed)
                pid = case.ready(owner)
                case.verify_mode(pid, private=args.expect_private_extraction, original_temp=args.check_original_tmpdir)
                case.verify_desktop(pid)
                expected = digest(payload) if outcome == "commit" else case.previous
                assert digest(case.live) == expected
                if expect_windowless:
                    assert "did not show a window" in case.evidence.read_text()
                if failure_text is not None:
                    assert failure_text in case.evidence.read_text()
            elif outcome == "download-failed":
                assert status == 202, (status, details)
                failure = wait_for(lambda: error_progress(case), seconds=35)
                reason = "space" if install_root is not None else "Release signature verification failed"
                assert reason in failure, failure
                assert not (case.journal / "pending").exists()
                assert case.ready() == owner
            else:
                assert status >= 400, (status, details)
                check_status, check = case.request("/api/settings/update/check")
                assert check_status == 200 and check["currentVersion"] == "0.9.0" and check["latestVersion"] == tag, check
                assert check["isUpdateAvailable"] is False and check["canSelfUpdate"] is False, check
                assert case.ready() == owner
            case.preserved(media)
            if outcome != "commit":
                assert digest(case.live) == case.previous
            assert not list(case.transfer.glob("tsundoku-update-*"))
            assert not case.active_transfer.exists()
        finally:
            case.cleanup()
        print(f"PASS {label}", flush=True)


def set_fault(case, library, phase):
    marker = case.base / "paused-rename.pid"
    marker.unlink(missing_ok=True)
    case.environment.update(
        LD_PRELOAD=str(library), TSUNDOKU_PHASE33_FAULT_TARGET=str(case.live),
        TSUNDOKU_PHASE33_FAULT_PHASE=phase, TSUNDOKU_PHASE33_FAULT_MARKER=str(marker),
    )
    return marker


def clear_fault(case):
    for name in ("LD_PRELOAD", "TSUNDOKU_PHASE33_FAULT_TARGET", "TSUNDOKU_PHASE33_FAULT_PHASE",
                 "TSUNDOKU_PHASE33_FAULT_MARKER"):
        case.environment.pop(name, None)


def kill_at_marker(marker):
    def stopped():
        if not marker.is_file() or not (value := marker.read_text().strip()):
            return None
        pid = int(value)
        status = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1]
        return pid if status.strip().startswith("T") else None

    pid = wait_for(stopped)
    os.kill(pid, signal.SIGKILL)

    def inactive():
        p = Path(f"/proc/{pid}/stat")
        return not p.exists() or p.read_text().rsplit(")", 1)[1].strip().startswith("Z")

    wait_for(inactive)
    return pid


def kill_recovery(case, marker):
    with case.evidence.open("ab") as log:
        process = subprocess.Popen([str(case.journal / "worker"), "--tsundoku-package-recover", str(case.live)],
                                   cwd=case.base, env=case.environment,
                                   stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
    case.children.append(process)
    try:
        assert kill_at_marker(marker) == process.pid
        assert process.wait(timeout=10) == -signal.SIGKILL
    finally:
        if process.poll() is None:
            process.kill()
            process.wait(timeout=10)


def interrupted_handoff(args, rollback=False, before_install=False):
    operation = "rollback" if rollback else "staged" if before_install else "install"
    with tempfile.TemporaryDirectory(prefix="tsundoku-appimage-fault-") as directory:
        base = Path(directory)
        transfer = base / "transfer"
        transfer.mkdir()
        candidate = args.broken if rollback else args.new
        release = transfer / "release"
        prepare(args.signer, candidate, release, "v0.9.1", "valid")
        case = Install(base, transfer, args.old, "extract", args.evidence / f"killed-{operation}.log")
        case.set_release(release)
        phase = "rollback-before" if rollback else "install-before" if before_install else "install-after"
        marker = set_fault(case, args.rename_fixture, phase)
        try:
            case.start()
            owner = case.ready()
            case.verify_mode(owner)
            media = case.seed()
            assert case.request("/api/system/updates/apply", "POST")[0] == 202
            kill_at_marker(marker)
            pending = case.journal / "pending"
            assert pending.is_dir() and (pending / "installing").is_file()
            plan = json.loads((pending / "plan.json").read_text())
            assert plan["appImageRuntimePid"] != plan["ownerPid"]
            assert plan["appImageRuntimeStarted"] > 0
            assert plan["extractAppImage"]
            expected = case.previous if before_install else digest(candidate)
            assert digest(case.live) == expected
            if rollback:
                # A second interruption before restoring the old artifact must keep the staged prior image.
                marker = set_fault(case, args.rename_fixture, "rollback-before")
                kill_recovery(case, marker)
                assert digest(case.live) == digest(candidate) and (pending / "previous" / case.live.name).is_file()
                # A third interruption after the atomic restore must leave startup able to retire the journal.
                marker = set_fault(case, args.rename_fixture, "rollback-after")
                kill_recovery(case, marker)
                assert digest(case.live) == case.previous and pending.is_dir()
            clear_fault(case)
            case.start()
            restored = case.ready(owner)
            case.verify_mode(restored)
            case.preserved(media)
            assert digest(case.live) == case.previous and not pending.exists()
        finally:
            case.cleanup()
        print(f"PASS killed-{operation} and fresh AppImage restart", flush=True)


def interrupted_download(args):
    with tempfile.TemporaryDirectory(prefix="tsundoku-appimage-download-fault-") as directory:
        base = Path(directory)
        transfer = base / "transfer"
        transfer.mkdir()
        release = transfer / "release"
        prepare(args.signer, args.new, release, "v0.9.1", "valid")
        pause = release / "pause-transfer"
        pause.touch()
        case = Install(base, transfer, args.old, "extract", args.evidence / "killed-download.log")
        case.set_release(release)
        partial = case.active_transfer / "Tsundoku.AppImage.new"
        try:
            runtime = case.start()
            owner = case.ready()
            media = case.seed()
            assert case.request("/api/system/updates/apply", "POST")[0] == 202
            wait_for(lambda: 0 < partial.stat().st_size < args.new.stat().st_size)
            assert not (case.journal / "pending").exists()
            os.kill(owner, signal.SIGKILL)
            assert runtime.wait(timeout=15) != 0
            assert partial.is_file()
            assert digest(case.live) == case.previous
            pause.unlink()
            case.start()
            old = case.ready(owner)
            assert not case.active_transfer.exists()
            case.preserved(media)
            assert case.request("/api/system/updates/apply", "POST")[0] == 202
            wait_for(lambda: digest(case.live) == digest(args.new) and not (case.journal / "pending").exists())
            pid = case.ready(old)
            case.verify_mode(pid, private=args.expect_private_extraction)
            case.preserved(media)
            assert not case.active_transfer.exists()
        finally:
            case.cleanup()
        print("PASS killed download, removed only owned transfer data on restart and retried successfully", flush=True)


def interrupted_extraction(args):
    with tempfile.TemporaryDirectory(prefix="tsundoku-appimage-extract-fault-") as directory:
        base = Path(directory)
        transfer = base / "transfer"
        transfer.mkdir()
        release = transfer / "release"
        prepare(args.signer, args.interrupt_extract, release, "v0.9.1", "valid")
        case = Install(base, transfer, args.old, "extract", args.evidence / "killed-appimage-extraction.log")
        case.set_release(release)
        with args.interrupt_extract.open("rb") as stream:
            # This identifies the extraction path used by the pinned runtime. The signature uses SHA-256.
            image_cache_id = hashlib.file_digest(stream, lambda: hashlib.md5(usedforsecurity=False)).hexdigest()
        relative_padding = Path(f"appimage_extracted_{image_cache_id}") / "bin" / "zz-phase33-fixture-padding.bin"

        def runtime_during_extraction():
            if args.expect_private_extraction:
                matches = list(case.journal.glob(f"extract-*/{relative_padding}"))
                if len(matches) != 1:
                    return None
                padding = matches[0]
            else:
                padding = transfer / relative_padding
            if not padding.is_file() or not 0 < padding.stat().st_size < 256 * 1024 * 1024:
                return None
            active_image = case.live.stat()
            for item in Path("/proc").iterdir():
                if not item.name.isdigit():
                    continue
                try:
                    running_image = (item / "exe").stat()
                    if (running_image.st_dev, running_image.st_ino) == (active_image.st_dev, active_image.st_ino):
                        return int(item.name), padding
                except (FileNotFoundError, PermissionError, ProcessLookupError):
                    continue
            return None

        try:
            case.start()
            owner = case.ready()
            case.verify_mode(owner)
            media = case.seed()
            assert case.request("/api/system/updates/apply", "POST")[0] == 202
            pid, padding = wait_for(runtime_during_extraction, seconds=100)
            if args.expect_private_extraction:
                assert padding.parents[2].stat().st_mode & 0o777 == 0o700
            os.kill(pid, signal.SIGSTOP)
            try:
                assert padding.stat().st_size < 256 * 1024 * 1024
            finally:
                os.kill(pid, signal.SIGKILL)
            wait_for(lambda: (case.journal / "last-failure.txt").is_file() and
                             not (case.journal / "pending").exists())
            restored = case.ready(owner)
            case.verify_mode(restored, private=args.expect_private_extraction)
            case.preserved(media)
            assert digest(case.live) == case.previous
        finally:
            case.cleanup()
        print("PASS killed candidate runtime during extraction and restored prior image", flush=True)


def error_progress(case):
    status, progress = case.request("/api/system/updates/progress")
    return progress["errorMessage"] if status == 200 and progress["stage"] == "failed" else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old", type=Path)
    parser.add_argument("new", type=Path)
    parser.add_argument("broken", type=Path)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--signer", type=Path, default=Path(__file__).with_name("prepare_signed_desktop_fixture.py"))
    parser.add_argument("--broken-library", type=Path, help="Signed test candidate missing its required native library.")
    parser.add_argument("--interrupt-extract", type=Path, help="Valid candidate with a 256 MiB native extraction fixture.")
    parser.add_argument("--rename-fixture", type=Path, help="Preload the supplied test-only rename barrier in interruption fixtures.")
    parser.add_argument("--fault-only", action="store_true", help="Run subprocess interruption cases without repeating the signed matrix.")
    parser.add_argument("--interrupt-download", action="store_true", help="Kill the server during the test-only paused transfer.")
    parser.add_argument("--missing-ui", type=Path, help="Signed desktop candidate without its packaged runner.")
    parser.add_argument("--check-original-tmpdir", action="store_true", help="Require original temp location and a live desktop activation socket.")
    parser.add_argument("--expect-private-extraction", action="store_true", help="Require private updater extraction workspaces.")
    parser.add_argument("--windowless", type=Path, help="Signed desktop candidate with an alive but invisible Flutter process.")
    parser.add_argument("--desktop", action="store_true", help="Require a visible Flutter window for both running generations.")
    parser.add_argument("--fuse", action="store_true", help="Require a real FUSE mount for both generations.")
    parser.add_argument("--cross-fs", type=Path, help="Transfer scratch directory on a second filesystem.")
    parser.add_argument("--low-space", type=Path, help="Dedicated small installation filesystem.")
    args = parser.parse_args()
    for name in ("old", "new", "broken", "signer", "rename_fixture", "broken_library", "interrupt_extract",
                 "cross_fs", "low_space", "windowless", "missing_ui", "evidence"):
        path = getattr(args, name)
        if path is not None:
            path = path.resolve(strict=name != "evidence")
            if any(part.casefold() == "databases" for part in path.parts):
                parser.error("Use disposable fixture paths outside Databases.")
            setattr(args, name, path)
    if os.name != "posix" or not sys.platform.startswith("linux") or not __debug__:
        parser.error("Use Linux with assertions enabled.")
    if args.check_original_tmpdir and not args.desktop:
        parser.error("--check-original-tmpdir needs --desktop.")
    args.evidence.mkdir(parents=True, exist_ok=True)
    if args.fault_only:
        if args.rename_fixture is None:
            parser.error("--fault-only needs --rename-fixture.")
        interrupted_handoff(args, before_install=True)
        interrupted_handoff(args)
        interrupted_handoff(args, rollback=True)
        return
    mode = "fuse" if args.fuse else "extract"
    exercise(args, f"signed-{mode}-commit", mode)
    exercise(args, f"startup-failure-{mode}-rollback", mode, candidate=args.broken, outcome="rollback")
    if args.broken_library is not None:
        exercise(args, f"missing-native-library-{mode}-rollback", mode,
                 candidate=args.broken_library, outcome="rollback")
    if args.missing_ui is not None:
        if not args.desktop:
            parser.error("--missing-ui needs --desktop.")
        exercise(args, f"missing-desktop-{mode}-rollback", mode, candidate=args.missing_ui,
                 outcome="rollback", failure_text="does not contain its desktop application")
    if args.windowless is not None:
        if not args.desktop:
            parser.error("--windowless needs --desktop.")
        exercise(args, f"windowless-desktop-{mode}-rollback", mode, candidate=args.windowless,
                 outcome="rollback", expect_windowless=True)
    if args.fuse or args.desktop:
        return
    if args.interrupt_download:
        interrupted_download(args)
    if args.interrupt_extract is not None:
        interrupted_extraction(args)
    for variant in ("modified", "corrupt-signature", "wrong-tag", "wrong-asset"):
        exercise(args, variant, mode, variant=variant, outcome="download-failed")
    exercise(args, "downgrade", mode, tag="v0.8.9", outcome="rejected")
    exercise(args, "mismatched-running-version", mode, tag="v0.9.2", outcome="rollback",
             failure_text="reports 0.9.1, but the signed release is v0.9.2")
    if args.cross_fs is not None:
        exercise(args, "cross-filesystem-stage", mode, transfer_root=args.cross_fs)
    if args.low_space is not None:
        exercise(args, "insufficient-installation-space", mode,
                 outcome="download-failed", install_root=args.low_space)
    if args.rename_fixture is not None:
        interrupted_handoff(args, before_install=True)
        interrupted_handoff(args)
        interrupted_handoff(args, rollback=True)


if __name__ == "__main__":
    main()
