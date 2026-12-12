"""Exercise SQLite startup and restore compatibility using a published server."""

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


def build_archive(database, manifest=None):
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w") as archive:
        archive.writestr("database.db", database)
        if manifest is not None:
            archive.writestr("manifest.json", json.dumps(manifest))
            archive.writestr("media/", b"")
            archive.writestr("covers/", b"")
    return output.getvalue()


def edit(database, sql):
    with contextlib.closing(sqlite3.connect(database)) as connection, connection:
        connection.executescript(sql)


def inspect(database, statement):
    with contextlib.closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as connection:
        return connection.execute(statement).fetchall()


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

    temporary = fixture / "tmp"
    temporary.mkdir()
    environment = {
        **{key: value for key, value in os.environ.items() if not key.upper().startswith("TSUNDOKU_")},
        "TMPDIR": str(temporary), "TMP": str(temporary), "TEMP": str(temporary),
        "DOTNET_RUNNING_IN_CONTAINER": "false",
        "ASPNETCORE_ENVIRONMENT": "Production", "DOTNET_ENVIRONMENT": "Production",
    }
    for key in ("APPIMAGE", "ASPNETCORE_URLS"):
        environment.pop(key, None)

    @contextlib.contextmanager
    def server(name, data, ready=True):
        with contextlib.closing(socket.socket()) as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        with (logs / f"{name}.log").open("wb") as log, subprocess.Popen([
            str(executable), "--headless", "--host", "127.0.0.1", "--port", str(port),
            "--data-dir", str(data),
        ], cwd=bin_dir, env=environment, stdout=log, stderr=subprocess.STDOUT) as process:
            def request(path, method="GET", body=None, content="application/json"):
                call = urllib.request.Request(f"http://127.0.0.1:{port}{path}", data=body, method=method,
                                              headers={"Content-Type": content})
                try:
                    response = urllib.request.urlopen(call, timeout=10)
                except urllib.error.HTTPError as error:
                    response = error
                with response:
                    return response.status, response.read()

            try:
                if ready:
                    deadline = time.monotonic() + 30
                    while time.monotonic() < deadline:
                        assert process.poll() is None, (name, process.returncode)
                        try:
                            if request("/api/media")[0] == 200:
                                break
                        except urllib.error.URLError:
                            time.sleep(0.05)
                    else:
                        raise AssertionError(f"Timed out waiting for {name} startup")
                yield process, request
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait(timeout=20)

    def stop(process, request):
        assert request("/api/system/shutdown", "POST")[0] == 204
        assert process.wait(timeout=20) == 0

    def restore(request, archive):
        boundary = "TsundokuSchemaProbe"
        header = (
            f"--{boundary}\r\n"
            'Content-Disposition: form-data; name="backupFile"; filename="backup.zip"\r\n'
            "Content-Type: application/zip\r\n\r\n"
        ).encode()
        return request("/api/settings/backup/restore", "POST", header + archive + f"\r\n--{boundary}--\r\n".encode(),
                       f"multipart/form-data; boundary={boundary}")

    def copy_database(name, payload):
        directory = temporary / name
        directory.mkdir()
        database = directory / "tracker.db"
        database.write_bytes(payload)
        return database

    source = temporary / "source"
    with server("source", source) as (process, request):
        status, response = request("/api/media", "POST", b'{"type":"game","title":"Schema probe","platform":"PC"}')
        assert status == 201, (status, response)
        item = json.loads(response)["id"]
        status, response = request("/api/settings/backup/export")
        assert status == 200, (status, response[:200])
        with zipfile.ZipFile(io.BytesIO(response)) as archive:
            snapshot = archive.read("database.db")
            current = json.loads(archive.read("manifest.json"))["schemaVersion"]

        future = current + 1
        future_db = copy_database("future", snapshot)
        edit(future_db, f"PRAGMA journal_mode = DELETE; PRAGMA user_version = {future};")
        payload = future_db.read_bytes()
        manifest = {
            "formatVersion": 1, "appVersion": "99.0.0", "schemaVersion": future,
            "createdAtUtc": "2026-01-01T00:00:00Z",
            "files": [{"path": "database.db", "size": len(payload), "sha256": hashlib.sha256(payload).hexdigest().upper()}],
        }
        for marker in (None, manifest):
            status, response = restore(request, build_archive(payload, marker))
            assert status == 400 and f"Unsupported SQLite schema version {future}".encode() in response, (status, response)
        assert not (source / ".restore-tracker.db" / "pending").exists()
        assert request(f"/api/media/{item}")[0] == 200
        stop(process, request)
    print("PASS future legacy and manifested ZIPs rejected; live library retained", flush=True)

    for name, database, version in (("future", future_db, future), ("negative", copy_database("negative", snapshot), -1)):
        edit(database, f"PRAGMA journal_mode = DELETE; PRAGMA user_version = {version};")
        before = database.read_bytes()
        with server(name, database.parent, ready=False) as (process, _):
            assert process.wait(timeout=25) == 1, (name, process.returncode)
        assert f"SQLite schema version {version}".encode() in (logs / f"{name}.log").read_bytes()
        assert before == database.read_bytes(), name
        assert inspect(database, "PRAGMA user_version") == [(version,)]
        assert inspect(database, "PRAGMA journal_mode") == [("delete",)]
        assert not list(database.parent.glob("tracker.db-*"))
        print(f"PASS {name} schema {version} rejected at startup with unchanged database and journal mode", flush=True)

    wal_db = copy_database("future-wal", snapshot)
    subprocess.run([sys.executable, "-c", """
import os, sqlite3, sys
connection = sqlite3.connect(sys.argv[1])
connection.executescript('PRAGMA journal_mode = WAL; CREATE TABLE FutureMarker (Value TEXT); '
                         'PRAGMA user_version = ' + sys.argv[2] + ';')
os._exit(0)
""", str(wal_db), str(future)], check=True)
    wal = wal_db.with_name("tracker.db-wal")
    before = wal_db.read_bytes(), wal.read_bytes()
    with server("future-wal", wal_db.parent, ready=False) as (process, _):
        assert process.wait(timeout=25) == 1, process.returncode
    assert f"SQLite schema version {future}".encode() in (logs / "future-wal.log").read_bytes()
    assert before == (wal_db.read_bytes(), wal.read_bytes())
    print("PASS future version committed only in WAL rejected with unchanged DB and WAL payloads", flush=True)

    for version in (0, 7, 8, current):
        name = f"accepted-v{version}"
        database = copy_database(name, snapshot)
        if version < current:
            edit(database, f"ALTER TABLE MediaItems DROP COLUMN AutoRefreshOverrideDays; PRAGMA user_version = {version};")
        with server(name, database.parent) as (process, request):
            assert request(f"/api/media/{item}")[0] == 200
            stop(process, request)
        assert inspect(database, "PRAGMA user_version") == [(current,)]
        library_query = "SELECT lower(Id), Title, lower(MediaType), AutoRefreshOverrideDays FROM MediaItems"
        before = inspect(database, library_query)
        assert before == [(item.lower(), "Schema probe", "game", None)], before
        schema = inspect(database, "PRAGMA schema_version")
        with server(f"{name}-restart", database.parent) as (process, request):
            assert request(f"/api/media/{item}")[0] == 200
            stop(process, request)
        assert inspect(database, "PRAGMA user_version") == [(current,)]
        assert inspect(database, "PRAGMA schema_version") == schema
        assert inspect(database, library_query) == before
        print(f"PASS schema {version} starts at {current} and preserves schema and library on repeat", flush=True)

    database = copy_database("interrupted", snapshot)
    edit(database, """
        ALTER TABLE MediaItems DROP COLUMN AutoRefreshOverrideDays;
        PRAGMA user_version = 7;
        UPDATE MediaItems SET NextAutoRefreshAt = '2026-01-01';
        CREATE TRIGGER InterruptedMigration BEFORE UPDATE OF NextAutoRefreshAt ON MediaItems
        BEGIN SELECT RAISE(ABORT, 'fixture interrupted'); END;
        """)
    with server("interrupted", database.parent, ready=False) as (process, request):
        interrupted_log = logs / "interrupted.log"
        deadline = time.monotonic() + 25
        while "SQLite Error 19: 'fixture interrupted'" not in interrupted_log.read_text(encoding="utf-8"):
            assert process.poll() is None and time.monotonic() < deadline, interrupted_log.read_text(encoding="utf-8")
            time.sleep(0.05)
        try:
            assert process.wait(timeout=5) != 0
        except subprocess.TimeoutExpired:
            # Windows crash reporting can hold the unhandled-exception process open.
            # Verify that the failed startup did not serve the API before cleaning up.
            if os.name != "nt":
                raise
            try:
                response = request("/api/media")
            except urllib.error.URLError:
                process.kill()
                assert process.wait(timeout=20) != 0
                print("Cleaned up the failed startup after its fatal SQLite error", flush=True)
            else:
                raise AssertionError(f"Interrupted migration served an API response: {response[0]}")
    assert inspect(database, "PRAGMA user_version") == [(7,)]
    assert inspect(database, "SELECT AutoRefreshOverrideDays FROM MediaItems") == [(None,)]
    edit(database, "DROP TRIGGER InterruptedMigration;")
    with server("interrupted-retry", database.parent) as (process, request):
        assert request(f"/api/media/{item}")[0] == 200
        stop(process, request)
    assert inspect(database, "PRAGMA user_version") == [(current,)]
    assert inspect(database, "SELECT NextAutoRefreshAt FROM MediaItems") == [(None,)]
    print("PASS interrupted migration retained its old stamp and successfully retried partial DDL", flush=True)

    database = copy_database("pending", snapshot)
    pending = database.parent / ".restore-tracker.db" / "pending"
    (pending / "new" / "media").mkdir(parents=True)
    (pending / "new" / "covers").mkdir()
    (pending / "new" / "database.db").write_bytes(payload)
    (pending / "verified.json").write_text(json.dumps(manifest), encoding="utf-8")
    with server("pending-future", database.parent) as (process, request):
        assert request(f"/api/media/{item}")[0] == 200
        stop(process, request)
    assert inspect(database, "PRAGMA user_version") == [(current,)]
    assert not pending.exists()
    retained, = pending.parent.glob("rejected-*/new/database.db")
    assert retained.read_bytes() == payload
    print("PASS pending restore from newer release retained before any live component was replaced", flush=True)


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 3:
        raise SystemExit("Usage: python verify_native_sqlite_schema.py <published-binary> <log-directory>")
    artifact = Path(sys.argv[1]).resolve(strict=True)
    output = Path(sys.argv[2]).resolve()
    if any(part.lower() == "databases" for path in (artifact, output) for part in path.parts):
        raise SystemExit("Use isolated paths outside the Databases tree.")
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tsundoku-native-schema-") as directory:
        run(artifact, output, Path(directory))
