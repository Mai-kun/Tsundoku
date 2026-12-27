"""Verify media write boundaries with a disposable published server and SQLite triggers."""

import json
import os
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
from contextlib import closing, contextmanager
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import ProxyHandler, Request, build_opener


LOOPBACK = build_opener(ProxyHandler({}))


def copy_server(binary, target):
    package_root = binary.parent.resolve(strict=True)
    target.mkdir()
    executable = target / binary.name
    shutil.copy2(binary, executable)
    for folder in (binary.parent, binary.parent / "lib"):
        if not folder.is_dir() or folder.is_symlink():
            continue
        destination = target / folder.relative_to(binary.parent)
        destination.mkdir(exist_ok=True)
        for item in folder.iterdir():
            if item.is_file() and (item.suffix == ".dll" or ".so" in item.suffixes):
                library = item.resolve()
                assert library.is_relative_to(package_root), library
                shutil.copy2(library, destination / item.name)
    return executable


def server_environment(temporary):
    env = {key: value for key, value in os.environ.items()
           if not key.upper().startswith("TSUNDOKU_")
           and key.upper() not in {"APPIMAGE", "ASPNETCORE_URLS"}}
    env.update(TEMP=str(temporary), TMP=str(temporary), TMPDIR=str(temporary),
               DOTNET_RUNNING_IN_CONTAINER="false", ASPNETCORE_ENVIRONMENT="Production",
               DOTNET_ENVIRONMENT="Production")
    return env


@contextmanager
def serve(executable, data, temporary, log_path):
    with closing(socket.socket()) as port:
        port.bind(("127.0.0.1", 0))
        number = port.getsockname()[1]
    base_url = f"http://127.0.0.1:{number}"
    env = server_environment(temporary)

    def request(route, method="GET", body=None):
        payload = json.dumps(body).encode() if body is not None else None
        message = Request(base_url + route, payload, method=method,
                          headers={"Content-Type": "application/json"})
        try:
            result = LOOPBACK.open(message, timeout=15)
        except HTTPError as error:
            result = error
        with result:
            content = result.read()
            return result.status, json.loads(content) if content else None

    with log_path.open("wb") as log, subprocess.Popen(
        [str(executable), "--headless", "--host", "127.0.0.1", "--port", str(number),
         "--data-dir", str(data)], cwd=executable.parent, env=env, stdout=log, stderr=subprocess.STDOUT,
    ) as process:
        try:
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline:
                assert process.poll() is None, (process.returncode, log_path)
                try:
                    if request("/healthz")[0] == 204:
                        break
                except URLError:
                    pass
                time.sleep(0.1)
            else:
                raise AssertionError(f"Native startup timed out: {log_path}")
            yield request, base_url
            assert request("/api/system/shutdown", "POST")[0] == 204
            assert process.wait(timeout=20) == 0
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=10)


def rows(database, query, *params):
    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
        return db.execute(query, params).fetchall()


def sql(database, statement):
    with closing(sqlite3.connect(database)) as db, db:
        db.execute(statement)


@contextmanager
def reject(database, timing, condition=""):
    sql(database, f"CREATE TRIGGER reject_probe {timing} {condition} BEGIN SELECT RAISE(ABORT, 'fixture write rejected'); END")
    try:
        yield
    finally:
        sql(database, "DROP TRIGGER reject_probe")


def snapshot(database, media_id):
    key = media_id.upper()
    return (
        rows(database, "SELECT * FROM MediaItems WHERE Id = ?", key),
        rows(database, "SELECT * FROM TvSeasons WHERE TvShowId = ? ORDER BY SeasonNumber", key),
        rows(database, "SELECT * FROM Events WHERE MediaId = ? ORDER BY rowid", key),
    )


def create(request, title):
    return request("/api/media", "POST", {
        "type": "tvshow", "title": title, "seasons": [
            {"seasonNumber": 1, "title": "First season", "totalEpisodes": 3},
            {"seasonNumber": 2, "title": "Second season", "totalEpisodes": 4},
        ],
    })


def run(binary, logs, fixture, before):
    executable = copy_server(binary, fixture / "bin")
    temporary = fixture / "tmp"
    temporary.mkdir()
    data = fixture / "library"
    database = data / "tracker.db"
    with serve(executable, data, temporary, logs / "first-start.log") as (request, _):
        result, media = create(request, "Phase 4.2 synthetic title")
        assert result == 201 and len(media["seasons"]) == 2, (result, media)
        media_id = media["id"]
        detail = f"/api/media/{media_id}"
        season_paths = [f"/api/seasons/{season['id']}/progress" for season in media["seasons"]]
        key = media_id.upper()

        def episodes():
            return rows(database, "SELECT CurrentEpisode, Status FROM TvSeasons WHERE TvShowId = ? ORDER BY SeasonNumber", key)

        def status(value):
            return request(detail + "/status", "PUT", {"status": value})[0]

        original = snapshot(database, media_id)
        assert len(original[2]) == 1 and rows(database,
            "SELECT Type FROM Events WHERE MediaId = ?", key) == [(0,)]
        with reject(database, "BEFORE INSERT ON Events"):
            assert request(season_paths[0], "PUT", {"currentEpisode": 1})[0] == 500
        assert (snapshot(database, media_id) == original) != before
        print("Season write and history failure reproduced" if before else "PASS season, parent and history rollback")
        if before:
            assert request(season_paths[0], "PUT", {"currentEpisode": 0})[0] == 204

        assert request(season_paths[0], "PUT", {"currentEpisode": 1})[0] == 204
        assert rows(database, "SELECT Status FROM MediaItems WHERE Id = ?", key) == [(1,)]
        assert status(0) == 204 and episodes()[0][0] == 1
        assert rows(database, "SELECT Status FROM MediaItems WHERE Id = ?", key) == [(0,)]
        events = rows(database, "SELECT Type, NewValue FROM Events WHERE MediaId = ? ORDER BY rowid", key)
        assert events[-3:] == [(3, "S1 E1"), (1, "InProgress"), (1, "Planned")], events
        assert status(0) == 204
        assert request(season_paths[0], "PUT", {"currentEpisode": 1})[0] == 204
        assert rows(database, "SELECT Type, NewValue FROM Events WHERE MediaId = ? ORDER BY rowid", key) == events
        print("PASS first episode promotes the title and Keep Status retains the episode")

    with serve(executable, data, temporary, logs / "restart.log") as (request, _):
        result, media = request(detail)
        assert result == 200 and media["status"] == 0
        assert [season["currentEpisode"] for season in media["seasons"]] == [1, 0]
        assert request(season_paths[0], "PUT", {"currentEpisode": 0})[0] == 204
        assert status(0) == 204
        assert [number for number, _ in episodes()] == [0, 0]
        print("PASS Keep Status survived restart and Undo restored episode totals and title status")

        assert request(season_paths[0], "PUT", {"currentEpisode": 3})[0] == 204
        assert request(season_paths[1], "PUT", {"currentEpisode": 4})[0] == 204
        assert status(2) == 204
        completed = snapshot(database, media_id)
        with reject(database, "BEFORE INSERT ON Events"):
            assert status(0) == 500
        assert (snapshot(database, media_id) == completed) != before
        if before:
            assert status(2) == 204

        with reject(database, "BEFORE INSERT ON TvSeasons", "WHEN NEW.SeasonNumber = 2"):
            assert request(detail, "PUT", {"title": "Rejected edit", "status": 0})[0] == 500
            assert (snapshot(database, media_id) == completed) != before
            assert create(request, "Rejected creation")[0] == 500
        assert bool(rows(database, "SELECT Id FROM MediaItems WHERE Title = 'Rejected creation'")) == before
        print("Create, edit and status partial writes reproduced" if before else "PASS create, edit and status rollback")

        if before:
            assert status(2) == 204
        assert status(0) == 204
        assert (episodes() == [(0, 0), (0, 0)]) != before
        assert rows(database, "PRAGMA integrity_check") == [("ok",)]
        assert rows(database, "PRAGMA foreign_key_check") == []

        result, game = request("/api/media", "POST", {"type": "game", "title": "Synthetic hours fixture", "platform": "PC"})
        assert result == 201, (result, game)
        original_game = snapshot(database, game["id"])
        progress = f"/api/media/{game['id']}/progress"
        with reject(database, "BEFORE INSERT ON Events"):
            assert request(progress, "PUT", {"currentProgress": 1})[0] == 500
        assert (snapshot(database, game["id"]) == original_game) != before
        print("Media progress partial write reproduced" if before else "PASS media progress and history rollback")

    with serve(executable, data, temporary, logs / "final-restart.log") as (request, _):
        result, media = request(detail)
        assert result == 200 and media["status"] == 0
        assert ([season["currentEpisode"] for season in media["seasons"]] == [0, 0]) != before
        print("Reset mismatch reproduced after restart" if before else "PASS both season resets persisted after restart")


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) not in (3, 4) or (len(sys.argv) == 4 and sys.argv[3] != "--baseline"):
        raise SystemExit("Usage: python verify_native_media_transactions.py <published-binary> <log-directory> [--baseline]")
    binary = Path(sys.argv[1]).resolve(strict=True)
    logs = Path(sys.argv[2]).resolve()
    if any(part.casefold() == "databases" for path in (binary, logs) for part in path.parts):
        raise SystemExit("Use a published binary and logs outside the Databases tree.")
    logs.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="tsundoku-native-transactions-") as temporary:
        run(binary, logs, Path(temporary), len(sys.argv) == 4)
