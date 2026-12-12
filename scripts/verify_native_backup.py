"""Verify backup and crash recovery using a published server and disposable data."""

import concurrent.futures
import contextlib
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile


def wait_for(predicate, description, timeout=30):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if predicate():
            return
        time.sleep(0.002)
    raise AssertionError(f"Timed out waiting for {description}")


def run(binary, logs, fixture):
    bin_dir = fixture / "bin"
    bin_dir.mkdir()
    executable = bin_dir / binary.name
    shutil.copy2(binary, executable)
    for folder in (binary.parent, binary.parent / "lib"):
        if folder.is_symlink() or not folder.is_dir():
            continue
        target = bin_dir if folder == binary.parent else bin_dir / "lib"
        target.mkdir(exist_ok=True)
        for item in folder.iterdir():
            if item.is_file() and (item.suffix == ".dll" or ".so" in item.suffixes):
                resolved = item.resolve()
                assert resolved.is_relative_to(binary.parent), item
                shutil.copyfile(resolved, target / item.name)

    data = fixture / "data"
    temporary = fixture / "tmp"
    temporary.mkdir()
    pending = data / ".restore-tracker.db" / "pending"
    environment = {
        **os.environ,
        "TMPDIR": str(temporary),
        "TMP": str(temporary),
        "TEMP": str(temporary),
        "DOTNET_RUNNING_IN_CONTAINER": "false",
        "ASPNETCORE_ENVIRONMENT": "Production",
    }

    @contextlib.contextmanager
    def server(name, ready=True):
        with contextlib.closing(socket.socket()) as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        with (logs / f"{name}.log").open("wb") as log, subprocess.Popen([
            str(executable), "--headless", "--host", "127.0.0.1",
            "--port", str(port), "--data-dir", str(data),
        ], cwd=bin_dir, env=environment, stdout=log, stderr=subprocess.STDOUT) as process:
            def request(path, method="GET", body=None, content="application/json"):
                call = urllib.request.Request(f"http://127.0.0.1:{port}{path}", data=body, method=method,
                                              headers={"Content-Type": content})
                try:
                    response = urllib.request.urlopen(call, timeout=45)
                except urllib.error.HTTPError as error:
                    response = error
                with response:
                    return response.status, response.read()

            def listening():
                assert process.poll() is None, (name, process.returncode)
                try:
                    return request("/api/media")[0] == 200
                except urllib.error.URLError:
                    return False

            try:
                if ready:
                    wait_for(listening, f"{name} startup")
                yield process, request
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=20)

    def stop(process, request):
        assert request("/api/system/shutdown", "POST")[0] == 204
        assert process.wait(timeout=20) == 0

    def create(request, title):
        body = json.dumps({"type": "movie", "title": title}).encode()
        status, response = request("/api/media", "POST", body)
        assert status == 201, (status, response)
        return json.loads(response)["id"]

    def restore(request, archive):
        boundary = "TsundokuAuditBackupBoundary"
        header = (
            f"--{boundary}\r\n"
            'Content-Disposition: form-data; name="backupFile"; filename="backup.zip"\r\n'
            "Content-Type: application/zip\r\n\r\n"
        ).encode()
        return request("/api/settings/backup/restore", "POST", header + archive + f"\r\n--{boundary}--\r\n".encode(),
                       f"multipart/form-data; boundary={boundary}")

    def check_library(request, kept, omitted):
        assert request(f"/api/media/{kept}")[0] == 200
        assert request(f"/api/media/{omitted}")[0] == 404

    def interrupt(process, action, predicate, label):
        with concurrent.futures.ThreadPoolExecutor(max_workers=1) as pool:
            call = pool.submit(action)
            wait_for(lambda: predicate() or call.done(), label)
            assert predicate() and not call.done(), label
            process.kill()
            assert process.wait(timeout=20) != 0
            with contextlib.suppress(urllib.error.URLError, OSError):
                status, _ = call.result(timeout=45)
                assert not 200 <= status < 300, (label, status)
        print(f"PASS process killed during {label}", flush=True)

    @contextlib.contextmanager
    def small_volume(path):
        path.mkdir(parents=True, exist_ok=True)
        assert path.resolve().is_relative_to(fixture), path
        subprocess.run(["mount", "-t", "tmpfs", "-o", "size=8M", "tmpfs", str(path)], check=True)
        try:
            yield
        finally:
            subprocess.run(["umount", str(path)], check=True)

    def legacy_zip(database, settings=None, assets=()):
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w") as archive:
            archive.writestr("database.db", database)
            if settings is not None:
                archive.writestr("settings.jsonc", settings)
            for name, payload in assets:
                archive.writestr(name, payload)
        return buffer.getvalue()

    with server("source") as (process, request):
        archived_id = create(request, "Saved in archive")
        # A large payload gives the observer time to catch real subprocess boundaries.
        with (data / "media" / "probe.bin").open("wb") as asset:
            for _ in range(32):
                asset.write(os.urandom(1024 * 1024))
        status, archive = request("/api/settings/backup/export")
        assert status == 200, (status, archive[:200])
        with zipfile.ZipFile(io.BytesIO(archive)) as backup:
            assert backup.testzip() is None
            manifest = json.loads(backup.read("manifest.json"))
            assert manifest["formatVersion"] == 1
            for file in manifest["files"]:
                payload = backup.read(file["path"])
                assert file["size"] == len(payload)
                assert file["sha256"].lower() == hashlib.sha256(payload).hexdigest()
            stored = fixture / "backup-snapshot.db"
            stored.write_bytes(backup.read("database.db"))
        with contextlib.closing(sqlite3.connect(stored)) as snapshot:
            assert snapshot.execute("PRAGMA integrity_check").fetchone() == ("ok",)
            assert snapshot.execute("PRAGMA foreign_key_check").fetchall() == []
            assert snapshot.execute("SELECT COUNT(*) FROM MediaItems").fetchone() == (1,)
        kept_archive = fixture / "known-good.zip"
        kept_archive.write_bytes(archive)
        active_id = create(request, "Only in the live library")
        assert restore(request, b"Not a ZIP")[0] == 400
        assert restore(request, legacy_zip(b"SQLite format 3\0" + bytes(4096)))[0] == 400
        unrelated = fixture / "wrong-schema.db"
        with contextlib.closing(sqlite3.connect(unrelated)) as connection, connection:
            connection.execute("CREATE TABLE unrelated_fixture (id INTEGER PRIMARY KEY)")
        assert restore(request, legacy_zip(unrelated.read_bytes()))[0] == 400
        incomplete = fixture / "incomplete-schema.db"
        shutil.copyfile(stored, incomplete)
        with contextlib.closing(sqlite3.connect(incomplete)) as connection, connection:
            connection.execute("DROP TABLE Goals")
        status, problem = restore(request, legacy_zip(incomplete.read_bytes()))
        assert status == 400 and b"Required database column missing" in problem, (status, problem)
        assert restore(request, legacy_zip(stored.read_bytes(), "{ invalid settings"))[0] == 400
        missing_assets = fixture / "missing-assets.db"
        shutil.copyfile(stored, missing_assets)
        with contextlib.closing(sqlite3.connect(missing_assets)) as edited, edited:
            edited.execute("UPDATE MediaItems SET CoverUrl = ?", ("/media-assets/probe/missing.webp",))
        invalid_archive = legacy_zip(missing_assets.read_bytes())
        status, problem = restore(request, invalid_archive)
        assert status == 400 and b"Missing or truncated media" in problem, (status, problem)
        assert request(f"/api/media/{active_id}")[0] == 200
        print("PASS manifest, SQLite snapshot and rejection of corrupt archive, invalid database/settings and missing media", flush=True)
        if os.environ.get("TSUNDOKU_BACKUP_LOW_SPACE_PROBE") == "1":
            assert sys.platform == "linux" and os.geteuid() == 0
            with small_volume(temporary):
                status, error = request("/api/settings/backup/export")
                assert status == 400, (status, error[:200])
                assert kept_archive.read_bytes() == archive
            with small_volume(pending.parent):
                status, error = restore(request, archive)
                problem = json.loads(error)
                assert status == 400 and any("Недостаточно места" in str(value) for value in problem.values()), (status, problem)
            assert not pending.exists() and request(f"/api/media/{active_id}")[0] == 200
            print("PASS actual disk exhaustion during export and insufficient space before restore extraction", flush=True)
        interrupt(process, lambda: request("/api/settings/backup/export"),
                  lambda: any(temporary.glob("tsundoku_backup_*/database.db")), "archive creation")
        assert kept_archive.read_bytes() == archive

    with server("after-export-crash") as (process, request):
        assert request(f"/api/media/{active_id}")[0] == 200
        interrupt(process, lambda: restore(request, archive),
                  lambda: any(pending.parent.glob("preparing-*/new/database.db")) and not pending.exists(),
                  "restore extraction")

    with server("after-extraction-crash") as (process, request):
        assert not pending.exists() and request(f"/api/media/{active_id}")[0] == 200
        status, error = restore(request, archive)
        assert status == 202, (status, error)
        assert request(f"/api/media/{active_id}")[0] == 200
        assert restore(request, archive)[0] == 409
        stop(process, request)

    with server("installed") as (process, request):
        check_library(request, archived_id, active_id)
        assert len(list(pending.parent.glob("committed-*/previous/tracker.db"))) == 1
        # A reader holds the old snapshot while a separate connection writes.
        with contextlib.closing(sqlite3.connect(data / "tracker.db")) as reader:
            reader.execute("BEGIN")
            assert reader.execute("SELECT COUNT(*) FROM MediaItems").fetchone() == (1,)
            rollback_id = create(request, "Must survive interrupted installation")
            with contextlib.closing(sqlite3.connect(data / "tracker.db")) as writer:
                writer.execute("BEGIN IMMEDIATE")
                writer.execute("UPDATE MediaItems SET Notes = ?", ("Uncommitted marker",))
                status, new_archive = request("/api/settings/backup/export")
                writer.rollback()
            assert status == 200, (status, new_archive[:200])
            with zipfile.ZipFile(io.BytesIO(new_archive)) as backup:
                stored.write_bytes(backup.read("database.db"))
            with contextlib.closing(sqlite3.connect(stored)) as snapshot:
                assert snapshot.execute("SELECT COUNT(*) FROM MediaItems").fetchone() == (2,)
                assert snapshot.execute("SELECT COUNT(*) FROM MediaItems WHERE Notes='Uncommitted marker'").fetchone() == (0,)
            assert reader.execute("SELECT COUNT(*) FROM MediaItems").fetchone() == (1,)
        assert restore(request, archive)[0] == 202
        stop(process, request)
        print("PASS staged restore, retained previous library and snapshot with concurrent SQLite reader and writer", flush=True)

    with server("interrupted-installation", ready=False) as (process, _):
        previous_db = pending / "previous" / "tracker.db"
        wait_for(previous_db.exists, "database moved into the rollback journal")
        process.kill()
        assert process.wait(timeout=20) != 0
        assert (pending / "installing").exists() and not (pending / "committed").exists()
        print("PASS process killed after the original database moved", flush=True)

    with server("after-installation-crash") as (process, request):
        assert request(f"/api/media/{rollback_id}")[0] == 200
        assert not pending.exists()
        assert len(list(pending.parent.glob("interrupted-*"))) == 1
        with zipfile.ZipFile(io.BytesIO(archive)) as backup:
            legacy = legacy_zip(backup.read("database.db"), assets=[("media/probe.bin", backup.read("media/probe.bin"))])
        assert restore(request, legacy)[0] == 202
        stop(process, request)

    with server("repeated-restore") as (process, request):
        check_library(request, archived_id, rollback_id)
        staged_corruption_id = create(request, "Keep if a staged file changes")
        assert restore(request, archive)[0] == 202
        stop(process, request)
        print("PASS restart rolled back the interrupted install and a legacy ZIP then restored successfully", flush=True)

    (pending / "new" / "media" / "probe.bin").write_bytes(b"damaged after verification")
    with server("rejected-staging") as (process, request):
        assert request(f"/api/media/{staged_corruption_id}")[0] == 200
        assert not pending.exists() and len(list(pending.parent.glob("rejected-*"))) == 1
        stop(process, request)
        print("PASS altered staging was rejected before opening the unchanged library", flush=True)


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 3:
        raise SystemExit("Usage: python verify_native_backup.py <published-binary> <log-directory>")
    artifact = Path(sys.argv[1]).resolve(strict=True)
    output = Path(sys.argv[2]).resolve()
    if any(part.lower() == "databases" for path in (artifact, output) for part in path.parts):
        raise SystemExit("Use isolated paths outside the Databases tree.")
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tsundoku-native-backup-") as directory:
        run(artifact, output, Path(directory))
