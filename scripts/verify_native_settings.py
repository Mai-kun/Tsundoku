"""Verify settings ownership across real processes using a disposable published server."""

import io
import json
import secrets
import socket
import subprocess
import sys
import tempfile
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from threading import Barrier
from urllib.request import Request

from verify_native_backup import wait_for
from verify_native_media_transactions import LOOPBACK, copy_server, rows, serve, server_environment, sql


ROOT = "/api/settings/"
PAIR = {"bookPageMinutes": 3.25, "mangaChapterMinutes": 8.5}


def settings(client, route, method="GET", body=None, expected=200):
    status, payload = client(ROOT + route, method, body)
    assert status == expected, (method, route, status)
    return payload


def merge(url, patch):
    request = Request(url + ROOT + "unified", json.dumps(patch).encode(),
                      {"Content-Type": "application/merge-patch+json"}, method="PATCH")
    with LOOPBACK.open(request, timeout=15) as result:
        assert result.status == 200
        return json.load(result)


def contend(executable, data, temporary, log):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    with log.open("wb") as stream:
        result = subprocess.run([
            str(executable), "--headless", "--host", "127.0.0.1", "--port", str(port),
            "--data-dir", str(data),
        ], env=server_environment(temporary), cwd=executable.parent,
            stdout=stream, stderr=subprocess.STDOUT, timeout=30)
    assert result.returncode == 1, (result.returncode, log)
    assert b"Unable to lock the data directory" in log.read_bytes(), log


def verify_pair(client, database, pace):
    assert settings(client, "reading") == PAIR
    actual = settings(client, "unified")["readingAndPace"]
    assert actual["bookMinutesPerPage"] == PAIR["bookPageMinutes"], "stale unified book speed"
    assert actual["mangaMinutesPerChapter"] == PAIR["mangaChapterMinutes"]
    assert actual["defaultPagePace"] == pace
    values = rows(database, "SELECT Key, Value FROM Settings WHERE Key IN (?, ?)",
                  "Reading_BookPageMinutes", "Reading_MangaChapterMinutes")
    assert {k: float(v) for k, v in values} == {
        "Reading_BookPageMinutes": PAIR["bookPageMinutes"],
        "Reading_MangaChapterMinutes": PAIR["mangaChapterMinutes"],
    }


def concurrent_edits(client, url):
    start = Barrier(5, timeout=15)

    def update(action):
        start.wait()
        action()

    with ThreadPoolExecutor(max_workers=5) as pool:
        list(pool.map(update, [
            lambda: settings(client, "reading", "PUT", PAIR),
            lambda: merge(url, {"sourcesAndSearch": {"sourcePriorities": {"anime": ["anilist"]}}}),
            lambda: merge(url, {"sourcesAndSearch": {"sourcePriorities": {"manga": ["shikimori"]}}}),
            lambda: merge(url, {"readingAndPace": {"defaultPagePace": 41}}),
            lambda: merge(url, {"importPresets": {"anilist": {"mode": "profile", "skipDuplicates": True}}}),
        ]))
    snapshot = settings(client, "unified")
    assert snapshot["importPresets"]["anilist"]["skipDuplicates"]
    priorities = snapshot["sourcesAndSearch"]["sourcePriorities"]
    assert priorities["anime"] == ["anilist"] and priorities["manga"] == ["shikimori"]


def backup(url, secret, token):
    with LOOPBACK.open(url + ROOT + "backup/export", timeout=45) as result:
        archive = result.read()
    with zipfile.ZipFile(io.BytesIO(archive)) as bundle:
        assert bundle.testzip() is None
        assert all(Path(name).name != ".secret.key" for name in bundle.namelist())
        assert json.loads(bundle.read("manifest.json"))["formatVersion"] == 1
        for name in ("database.db", "settings.jsonc"):
            payload = bundle.read(name)
            assert secret.encode() not in payload and token.encode() not in payload
    return archive


def restore(url, archive):
    boundary = secrets.token_hex()
    header = (f'--{boundary}\r\nContent-Disposition: form-data; name="backupFile"; '
              'filename="backup.zip"\r\nContent-Type: application/zip\r\n\r\n')
    request = Request(url + ROOT + "backup/restore",
                      header.encode() + archive + f"\r\n--{boundary}--\r\n".encode(),
                      {"Content-Type": f"multipart/form-data; boundary={boundary}"})
    with LOOPBACK.open(request, timeout=45) as result:
        assert result.status == 202


def run(binary, logs, fixture):
    executable = copy_server(binary, fixture / "bin")
    data = fixture / "first"
    database = data / "tracker.db"
    config = data / "settings.jsonc"
    temporary = fixture / "tmp"
    temporary.mkdir()
    with serve(executable, data, temporary, logs / "startup.log") as (client, url):
        settings(client, "reading", "PUT", PAIR)
        verify_pair(client, database, 20)
        contend(executable, data, temporary, logs / "contender.log")
        original = config.read_bytes()
        sql(database, """CREATE TRIGGER reject_reading BEFORE UPDATE ON Settings
                         WHEN NEW.Key = 'Reading_MangaChapterMinutes'
                         BEGIN SELECT RAISE(ABORT, 'fixture rejection'); END""")
        try:
            status_code, _ = client(ROOT + "reading", "PUT",
                                    {"bookPageMinutes": 4, "mangaChapterMinutes": 11})
            assert 400 <= status_code < 600
            assert config.read_bytes() == original
            verify_pair(client, database, 20)
        finally:
            sql(database, "DROP TRIGGER reject_reading")
        print("PASS projection failure preserved SQLite, JSONC and both reads")
        merge(url, {"readingAndPace": {"bookMinutesPerPage": 3.125}})
        assert settings(client, "reading")["bookPageMinutes"] == 3.125
        concurrent_edits(client, url)
        verify_pair(client, database, 41)
        original = config.read_bytes()
        settings(client, "unified/import", "POST", {"window": {"width": 1}}, 400)
        assert config.read_bytes() == original
        # Simulate an editor which replaces the complete file on the same volume.
        snapshot = settings(client, "unified")
        snapshot["readingAndPace"]["defaultPagePace"] = 42
        pending = data / "edited.tmp"
        pending.write_text("// editor\n" + json.dumps(snapshot), encoding="utf-8")
        pending.replace(config)
        wait_for(lambda: settings(client, "unified")["readingAndPace"]["defaultPagePace"] == 42,
                 "settings watcher")
        verify_pair(client, database, 42)
        print("PASS same-directory exclusion, five concurrent clients, invalid import and hot reload")
        secret = secrets.token_hex(16)
        status = settings(client, "sources/steam/key", "PUT", {"apiKey": secret})
        assert status["hasKey"]
        token = settings(client, "tokens", "POST", {
            "name": "Disposable smoke", "canRead": True, "canWrite": False, "canDelete": False,
        }, 201)
        settings(client, "offline-mode", "PUT", {"offlineMode": True})

    with serve(executable, fixture / "second", temporary, logs / "other.log") as (client, url):
        assert settings(client, "reading") != PAIR
        assert not settings(client, "sources/steam/key")["hasKey"]
        merge(url, {"readingAndPace": {"defaultPagePace": 55}})

    with serve(executable, data, temporary, logs / "restart.log") as (client, url):
        verify_pair(client, database, 42)
        assert settings(client, "offline-mode")["offlineMode"]
        assert settings(client, "sources/steam/key")["maskedKey"] == status["maskedKey"]
        assert settings(client, "unified")["importPresets"]["anilist"]["skipDuplicates"]
        archive = backup(url, secret, token["rawToken"])
        settings(client, "tokens/" + token["id"], "DELETE", expected=204)
        settings(client, "sources/steam/key", "PUT", {"apiKey": ""})
        settings(client, "offline-mode", "PUT", {"offlineMode": False})
        merge(url, {"readingAndPace": {"bookMinutesPerPage": 2}})
        assert not settings(client, "sources/steam/key")["hasKey"]
        assert settings(client, "reading")["bookPageMinutes"] == 2
        restore(url, archive)

    with serve(executable, data, temporary, logs / "restored.log") as (client, url):
        verify_pair(client, database, 42)
        assert settings(client, "offline-mode")["offlineMode"]
        assert settings(client, "sources/steam/key")["maskedKey"] == status["maskedKey"]
        request = Request(url + "/api/media", headers={"Authorization": "Bearer " + token["rawToken"]})
        with LOOPBACK.open(request, timeout=15) as result:
            assert result.status == 200
    assert rows(database, "PRAGMA integrity_check") == [("ok",)]
    assert not rows(database, "PRAGMA foreign_key_check")
    with serve(executable, fixture / "second", temporary, logs / "other-restart.log") as (client, _):
        assert settings(client, "unified")["readingAndPace"]["defaultPagePace"] == 55
    print("PASS two profiles, restart, backup and restore, credentials, integrity and graceful shutdown")


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 3:
        sys.exit("Usage: python verify_native_settings.py <published Tsundoku> <new log directory>")
    artifact = Path(sys.argv[1]).resolve(strict=True)
    output = Path(sys.argv[2]).resolve()
    if any(part.casefold() == "databases" for path in (artifact, output) for part in path.parts):
        sys.exit("Use isolated paths outside the Databases tree.")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix="native-settings-") as directory:
        run(artifact, output, Path(directory).resolve())
