#!/usr/bin/env python3
"""Verify the journal with a published native executable and disposable installs."""

import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
import uuid


JOURNAL = ".tsundoku-package-update"
LIBRARY = "ui/lib/fixture.so"
ADDED = "ui/bundled/optional/new-fixture.so"
LOOPBACK = urllib.request.build_opener(urllib.request.ProxyHandler({}))
PRESERVED = {
    "settings.jsonc": b'{"fixture":true}',
    "storage.json": b'{"storageMode":"portable"}',
    "connections.json": b'{"fixture":true}',
    "selected-storage/marker": b"custom",
    "ui/connections.json": b'{"fixture":true}',
}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest().upper()


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)


def free_port():
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def request(port, route, method="GET", body=None, *, decode=False, timeout=1):
    with LOOPBACK.open(urllib.request.Request(
        f"http://127.0.0.1:{port}{route}", method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json"} if body is not None else {},
    ), timeout=timeout) as response:
        if decode:
            return response.status, json.load(response)
        return response.status


def wait_for(predicate, seconds=30):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        try:
            result = predicate()
            if result:
                return result
        except (OSError, urllib.error.URLError):
            pass
        time.sleep(0.02)
    raise AssertionError("Fixture did not reach expected state before deadline")


def process_alive(pid):
    if os.name == "nt":
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.restype = ctypes.c_void_p
        handle = kernel.OpenProcess(0x00100000, False, pid)  # SYNCHRONIZE
        if not handle:
            return False
        try:
            return kernel.WaitForSingleObject(ctypes.c_void_p(handle), 0) == 0x102
        finally:
            kernel.CloseHandle(ctypes.c_void_p(handle))
    try:
        return Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1][1] != "Z"
    except FileNotFoundError:
        return False


class Fixture:
    def __init__(self, artifact, root, release_tag=None):
        self.root = root
        self.target = root / artifact.name
        self.port = free_port()
        self.environment = {
            key: value for key, value in os.environ.items()
            if not key.startswith(("TSUNDOKU_", "ASPNETCORE_")) and key != "APPIMAGE"
        }
        self.environment.update({
            "DOTNET_RUNNING_IN_CONTAINER": "false",
            "APPDATA": str(root.parent), "LOCALAPPDATA": str(root.parent),
            "XDG_DATA_HOME": str(root.parent), "XDG_CONFIG_HOME": str(root.parent),
        })
        self.processes = []
        self.active_pid = None
        self.node = root / JOURNAL / "pending"
        self.id = uuid.uuid4().hex
        self.release_tag = release_tag
        self.data = root.parent / "data"
        self.args = [
            "--headless", "--host", "127.0.0.1", "--port", str(self.port),
            "--data-dir", str(self.data),
        ]
        root.mkdir()
        # Native SQLite and other packaged dependencies may live beside the binary.
        for item in artifact.parent.iterdir():
            if item.is_file() and item.suffix not in {".pdb", ".dbg"}:
                shutil.copy2(item, root / item.name)
        write(root / LIBRARY, b"old library")
        for path, content in PRESERVED.items():
            write(root / path, content)
        self.original = digest(self.target)
        self.library_item = None

    def create_library(self):
        process = self.start(self.target, *self.args)
        self.server_ready()
        status, item = request(self.port, "/api/media", "POST",
                               {"title": "Keep through update", "type": "movie"}, decode=True)
        assert status in (200, 201)
        self.library_item = item["id"]
        write(self.data / "media" / "fixture.bin", b"preserve media")
        assert request(self.port, "/api/system/shutdown", "POST") == 204
        assert process.wait(timeout=30) == 0
        self.active_pid = None

    def prepare(self, *, bad_launcher=False, additional_libraries=0, expected_release_tag=None):
        entries = [LIBRARY, ADDED] + [
            f"ui/lib/bulk/{i:05}.so" for i in range(additional_libraries)
        ]
        for entry in entries:
            if entry not in (LIBRARY, ADDED):
                write(self.root / entry, b"old library")
            write(self.node / "incoming" / entry, b"new library")
        incoming = self.node / "incoming" / self.target.name
        if bad_launcher:
            write(incoming, b"#!/bin/sh\nexit 91\n")
            if os.name != "nt":
                incoming.chmod(0o755)
        else:
            shutil.copy2(self.target, incoming)
            # Give an otherwise identical test binary a distinct package digest.
            with incoming.open("ab") as stream:
                stream.write(b"Tsundoku disposable fixture package")
        plan = []
        for entry in [*entries, self.target.name]:
            current = self.root / entry
            previous = self.node / "previous" / entry
            if current.exists():
                previous.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(current, previous)
            plan.append({
                "path": entry, "incomingHash": digest(self.node / "incoming" / entry),
                "previousHash": digest(previous) if previous.exists() else None,
            })
        write(self.node / "plan.json", json.dumps({
            "id": self.id, "ownerPid": 2147483647, "ownerStarted": 1,
            "arguments": self.args, "files": plan,
            "expectedReleaseTag": expected_release_tag,
        }).encode())

    def start(self, executable, *arguments, cwd=None):
        with (self.root.parent / "process.log").open("ab") as log:
            process = subprocess.Popen(
                [str(executable), *arguments], cwd=cwd or self.root, env=self.environment,
                stdout=log, stderr=subprocess.STDOUT,
            )
        self.processes.append(process)
        return process

    def worker(self):
        worker = self.target
        if os.name == "nt":
            worker = self.node.parent / "worker.exe"
            shutil.copy2(self.target, worker)
        return self.start(worker, "--tsundoku-package-worker", str(self.root), self.id)

    def recover(self):
        executable = self.target
        if digest(executable) != self.original:
            if os.name == "nt":
                executable = self.node.parent / "worker.exe"
                if not executable.exists():
                    shutil.copy2(self.node / "previous" / self.target.name, executable)
            else:
                executable = self.node / "previous" / self.target.name
            return self.start(executable, "--tsundoku-package-recover").wait(timeout=30)
        return self.start(executable, *self.args)

    def seed_replacement(self, *files):
        write(self.node / "installing", b"")
        for entry in files:
            target = self.root / entry
            target.parent.mkdir(parents=True, exist_ok=True)
            (self.node / "incoming" / entry).replace(target)

    def server_ready(self, process=None):
        def healthy():
            if process is not None:
                assert process.poll() is None, f"Native startup exited {process.returncode}"
            if request(self.port, "/healthz") != 204:
                return None
            try:
                return json.loads((self.data / "server-instance.json").read_text())["pid"]
            except (FileNotFoundError, json.JSONDecodeError):
                # Kestrel can answer before Program publishes the server instance file.
                return None

        self.active_pid = wait_for(healthy, seconds=100)
        assert request(self.port, "/api/media/stats") == 200
        if self.library_item:
            status, item = request(self.port, f"/api/media/{self.library_item}", decode=True)
            assert status == 200 and item["title"] == "Keep through update"
            assert (self.data / "media" / "fixture.bin").read_bytes() == b"preserve media"

    def preserved(self):
        for entry, content in PRESERVED.items():
            assert (self.root / entry).read_bytes() == content, entry

    def rolled_back(self):
        assert digest(self.target) == self.original
        assert (self.root / LIBRARY).read_bytes() == b"old library"
        assert not (self.root / ADDED).exists()
        assert not self.node.exists()
        self.preserved()

    def close(self):
        try:
            if self.active_pid is None:
                marker = self.data / "server-instance.json"
                if marker.exists():
                    self.active_pid = json.loads(marker.read_text())["pid"]
            request(self.port, "/api/system/shutdown", "POST")
            if self.active_pid:
                wait_for(lambda: not process_alive(self.active_pid), seconds=20)
        except OSError:
            pass
        finally:
            for process in reversed(self.processes):
                if process.poll() is None:
                    process.kill()
                process.wait(timeout=10)

def check_valid(fixture):
    fixture.create_library()
    fixture.prepare(expected_release_tag=fixture.release_tag)
    worker = fixture.worker()
    assert worker.wait(timeout=100) == 0
    fixture.server_ready()
    assert (fixture.root / LIBRARY).read_bytes() == b"new library"
    assert (fixture.root / ADDED).exists() and not fixture.node.exists()
    fixture.preserved()


def check_failed_startup(fixture):
    fixture.create_library()
    fixture.prepare(bad_launcher=True)
    worker = fixture.worker()
    assert worker.wait(timeout=100) == 1
    fixture.rolled_back()
    fixture.server_ready()


def check_wrong_release_version(fixture):
    fixture.create_library()
    fixture.prepare(expected_release_tag=(
        "v999999.0.0" if fixture.release_tag != "v999999.0.0" else "v999998.0.0"
    ))
    assert fixture.worker().wait(timeout=100) == 1
    fixture.rolled_back()
    fixture.server_ready()
    log = (fixture.root.parent / "process.log").read_text(encoding="utf-8", errors="replace")
    assert "but the signed release is" in log


def check_integrity(fixture):
    fixture.prepare()
    write(fixture.node / "incoming" / LIBRARY, b"modified after staging")
    assert fixture.worker().wait(timeout=30) == 1
    fixture.rolled_back()
    fixture.server_ready()


def check_abandoned_staging(fixture):
    fixture.prepare()
    fixture.recover()
    fixture.server_ready()
    fixture.rolled_back()


def check_killed_worker(fixture):
    fixture.prepare(additional_libraries=1600)
    worker = fixture.worker()
    wait_for(lambda: (fixture.root / LIBRARY).read_bytes() == b"new library")
    worker.kill()
    worker.wait(timeout=10)
    assert fixture.node.exists() and (fixture.node / "installing").exists()
    assert (fixture.node / "incoming" / fixture.target.name).exists()
    fixture.recover()
    fixture.server_ready()
    fixture.rolled_back()
    assert all(path.read_bytes() == b"old library" for path in
               (fixture.root / "ui/lib/bulk").glob("*.so"))


def check_interrupted_after_executable(fixture):
    fixture.prepare(bad_launcher=True)
    fixture.seed_replacement(LIBRARY, ADDED, fixture.target.name)
    assert fixture.recover() == 0
    fixture.rolled_back()
    active = fixture.recover()
    fixture.server_ready()
    assert request(fixture.port, "/api/system/shutdown", "POST") == 204
    assert active.wait(timeout=30) == 0


def check_killed_after_executable(fixture):
    fixture.prepare()
    worker = fixture.worker()
    incoming = fixture.node / "incoming" / fixture.target.name
    wait_for(lambda: not incoming.exists())
    worker.kill()
    worker.wait(timeout=10)
    assert fixture.node.exists() and not (fixture.node / "committed").exists()
    wait_for(lambda: fixture.recover() == 0)
    fixture.rolled_back()
    fixture.recover()
    fixture.server_ready()


def check_windows_normal_restart_after_worker_killed(fixture, restart_args=None, restart_directory=None):
    fixture.create_library()
    fixture.prepare()
    worker = fixture.worker()
    incoming = fixture.node / "incoming" / fixture.target.name
    wait_for(lambda: not incoming.exists())
    worker.kill()
    assert worker.wait(timeout=10) != 0
    assert fixture.node.exists() and not (fixture.node / "committed").exists()
    assert digest(fixture.target) != fixture.original

    # The current executable is still loadable, but Windows keeps its image mapped
    # while that process runs. A normal restart must hand recovery to a separate image.
    restart = fixture.start(fixture.target, *(restart_args or fixture.args), cwd=restart_directory)
    assert restart.wait(timeout=30) == 0
    fixture.server_ready()
    fixture.rolled_back()


def check_windows_recovery_preserves_relative_data_dir(fixture):
    launch_directory = fixture.root.parent / "operator-working-directory"
    launch_directory.mkdir()
    relative_data = Path("relative-library")
    fixture.data = launch_directory / relative_data
    data_index = fixture.args.index("--data-dir") + 1
    fixture.args[data_index] = str(fixture.data)
    restart_args = fixture.args.copy()
    restart_args[data_index] = str(relative_data)

    check_windows_normal_restart_after_worker_killed(fixture, restart_args, launch_directory)
    assert (fixture.data / "tracker.db").is_file()
    assert not (fixture.root / relative_data).exists()


def check_restarted_rollback(fixture):
    fixture.prepare(bad_launcher=True)
    fixture.seed_replacement(LIBRARY, ADDED, fixture.target.name)
    # Persist the exact state following an atomic restore of the launcher.
    (fixture.node / "previous" / fixture.target.name).replace(fixture.target)
    previous_library = fixture.node / "previous" / LIBRARY
    previous_library.rename(previous_library.with_suffix(".held"))
    assert fixture.recover().wait(timeout=30) == 2
    assert fixture.node.exists() and digest(fixture.target) == fixture.original
    previous_library.with_suffix(".held").rename(previous_library)
    fixture.recover()
    fixture.server_ready()
    fixture.rolled_back()


def check_repeated_kills_during_rollback(fixture):
    # Keep the replay near the size of a desktop bundle. Linux flushes each
    # rename for durability and large stress fixtures can outlast the harness.
    count = 150
    fixture.prepare(additional_libraries=count, bad_launcher=True)
    paths = [f"ui/lib/bulk/{i:05}.so" for i in range(count)]
    fixture.seed_replacement(LIBRARY, ADDED, *paths, fixture.target.name)
    # Leave an installed launcher to run the ordinary startup recovery path.
    (fixture.node / "previous" / fixture.target.name).replace(fixture.target)
    for attempt in range(2):
        index = max(
            i for i, path in enumerate(paths)
            if (fixture.root / path).read_bytes() == b"new library"
        ) - 5
        assert index >= 0, attempt
        recovery = fixture.recover()
        # Observe rollback changing an actual package file before stopping the process.
        wait_for(lambda: (fixture.root / paths[index]).read_bytes() == b"old library")
        recovery.kill()
        recovery.wait(timeout=10)
        assert fixture.node.exists(), attempt
        assert (fixture.root / LIBRARY).read_bytes() == b"new library", attempt
    fixture.server_ready(fixture.recover())
    fixture.rolled_back()
    assert all((fixture.root / entry).read_bytes() == b"old library" for entry in paths)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact", type=Path)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--release-tag", help="Checks an accepting startup with the expected release tag")
    arguments = parser.parse_args()
    artifact = arguments.artifact.resolve(strict=True)
    evidence = arguments.evidence.resolve()
    if not __debug__ or any(
        part.casefold() == "databases" for path in (artifact, evidence) for part in path.parts
    ):
        parser.error("Use isolated paths outside the Databases tree and keep assertions enabled.")
    evidence.mkdir(parents=True, exist_ok=True)
    checks = [
        check_valid, check_failed_startup, check_wrong_release_version, check_integrity,
        check_abandoned_staging, check_killed_worker,
        check_interrupted_after_executable, check_killed_after_executable, check_restarted_rollback,
        check_repeated_kills_during_rollback,
    ]
    if os.name == "nt":
        checks.extend([
            check_windows_normal_restart_after_worker_killed,
            check_windows_recovery_preserves_relative_data_dir,
        ])
    for check in checks:
        with tempfile.TemporaryDirectory(prefix="tsundoku-package-") as directory:
            fixture = Fixture(artifact, Path(directory) / "app", arguments.release_tag)
            try:
                check(fixture)
                print(f"PASS {check.__name__}", flush=True)
            finally:
                fixture.close()
                log = Path(directory) / "process.log"
                if log.exists():
                    shutil.copyfile(log, evidence / f"{check.__name__}.log")


if __name__ == "__main__":
    main()
