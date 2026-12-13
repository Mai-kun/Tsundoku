"""Exercise storage JSON and statistics through the published NativeAOT HTTP API."""

import json
import os
import socket
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import uuid
from contextlib import closing
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def verify_security_boundaries(request):
    status, _ = request("/api/media", headers={"Host": "untrusted.example.test"})
    assert status == 401, status
    status, _ = request("/api/system/open-ui", "POST", headers={"Forwarded": "for=192.0.2.2"})
    assert status == 403, status
    status, invalid = request("/api/external/image-proxy?" + urlencode({"url": "http://localhost/image.png"}))
    assert status == 400 and isinstance(invalid, dict) and isinstance(invalid.get("error"), str), status
    status, created = request("/api/settings/tokens", "POST", {
        "name": "Native smoke scoped token", "canRead": True, "canWrite": True, "canDelete": False,
    })
    assert status == 201, status
    headers = {"Authorization": f"Bearer {created['rawToken']}"}
    assert request("/api/media", headers=headers)[0] == 200
    assert request("/api/settings/backup/export", headers=headers)[0] == 403
    assert request("/api/settings/auth-policy", headers=headers)[0] == 403
    assert request("/api/settings/tokens/" + created["id"], "DELETE")[0] == 204
    assert request("/api/media", headers=headers)[0] == 401
    print("PASS native Host, egress, administrator scope and revocation boundaries")
    assert request("/api/logs/client", "POST", {
        "message": "native-synthetic-private-diagnostic",
        "stack": "native-synthetic-private-diagnostic",
        "url": "https://example.test/native-synthetic-private-diagnostic",
    })[0] == 204


def verify_media_stats(request, database):
    empty = dict.fromkeys((
        "totalItems", "completedItems", "inProgressItems", "plannedItems", "onHoldItems",
        "droppedItems", "totalHoursPlayed", "totalPagesRead", "totalChaptersRead",
        "totalEpisodesWatched", "completedGamesCount", "completedBooksCount", "completedMoviesCount",
    ), 0)

    def check(case, expected):
        status, actual = request("/api/media/stats")
        assert status == 200 and actual == expected, (case, status, actual, expected)
        assert all(type(value) is int for value in actual.values()), (case, actual)
        print(f"PASS media stats HTTP 200: {case}")

    check("empty database and null aggregates", empty)
    date = "2024-01-01T00:00:00.0000000Z"
    franchise = str(uuid.uuid4()).upper()
    def add(db, title, media_type, status, *, group=None, hours=None, pages=None, chapters=None,
            genres=None, book_format=None, tags=None):
        item = str(uuid.uuid4()).upper()
        db.execute("""
            INSERT INTO MediaItems
                (Id, Title, MediaType, Status, SyncStatus, CreatedAt, UpdatedAt, FranchiseId,
                 AutoRefreshIntervalDays, IsCustomEdited, HoursPlayed, CurrentPage,
                 CurrentChapter, Genres, Book_Format, Tags)
            VALUES (?, ?, ?, ?, 0, ?, ?, ?, 10, 0, ?, ?, ?, ?, ?, ?)
            """, (item, title, media_type, status, date, date, group, hours, pages,
                  chapters, genres, book_format, tags))
        return item

    with closing(sqlite3.connect(database)) as db, db:
        # A partial library leaves all progress fields null.
        add(db, "Planned film", "Movie", 0)
    check("one item with null progress", {**empty, "totalItems": 1, "plannedItems": 1})

    with closing(sqlite3.connect(database)) as db, db:
        db.execute("PRAGMA foreign_keys = ON")
        db.execute(
            "INSERT INTO Franchises (Id, Name, MediaType, UpdatedAt, IsUserConfirmed) VALUES (?, ?, 'Book', ?, 1)",
            (franchise, "Synthetic book series", date),
        )
        add(db, "Series volume one", "Book", 2, group=franchise, pages=120, chapters=3)
        add(db, "Series volume two", "Book", 2, group=franchise, pages=40, genres="history, comics")
        add(db, "Imported comic", "Book", 2, pages=10, genres="КОМИКСЫ")
        add(db, "Light novel", "Book", 2, pages=15, book_format="light-novel")
        add(db, "Tagged book", "Book", 2, pages=5, tags="other, fixture-tag")
        add(db, "Finished game", "Game", 2, hours=1.75)
        add(db, "Active game", "Game", 1, hours=0.75)
        add(db, "Active manga", "Manga", 1, chapters=37)
        show = add(db, "Paused series", "TvShow", 3)
        add(db, "Dropped film", "Movie", 4)
        add(db, "Finished film", "Movie", 2)
        db.executemany("""
            INSERT INTO TvSeasons (Id, SeasonNumber, Title, CurrentEpisode, TotalEpisodes, Status, TvShowId)
            VALUES (?, ?, 'Synthetic season', ?, 10, 1, ?)
            """, [(str(uuid.uuid4()).upper(), 1, 5, show), (str(uuid.uuid4()).upper(), 2, 2, show)])

    def set_counting(mode):
        status, actual = request("/api/settings", "PUT", {"franchiseCountingMode": mode})
        assert status == 200 and actual["franchiseCountingMode"] == mode, (status, actual)

    set_counting("CountMembers")
    mixed = {
        "totalItems": 12, "completedItems": 7, "inProgressItems": 2, "plannedItems": 1,
        "onHoldItems": 1, "droppedItems": 1, "totalHoursPlayed": 2, "totalPagesRead": 190,
        "totalChaptersRead": 40, "totalEpisodesWatched": 7, "completedGamesCount": 1,
        "completedBooksCount": 5, "completedMoviesCount": 1,
    }
    check("mixed statuses, fraction truncation and two TV seasons", mixed)

    for offset, size in [(0, 2), (4, 1), (5, 0)]:
        query = urlencode({"type": " bOoK ", "includeGroupMembers": "true", "limit": 2, "offset": offset})
        status, page = request("/api/media?" + query, expected_total=5)
        assert status == 200 and len(page) == size, (status, page)
    print("PASS padded mixed-case type returns the same total on full, partial and empty pages")

    categories = [
        {"id": "audit-comics", "label": "Synthetic comics", "matchKind": "Genre", "matchValue": "Комиксы"},
        {"id": "audit-novels", "label": "Synthetic novels", "matchKind": "Format", "matchValue": "light-novel"},
        {"id": "audit-tag", "label": "Synthetic tag", "matchKind": "Tag", "matchValue": "fixture-tag"},
    ]
    for category in categories:
        category.update(parentType="Book", icon="book")
    status, actual = request("/api/settings/navigation-categories", "PUT", {"categories": categories})
    assert status == 200 and {item["id"] for item in actual} == {item["id"] for item in categories}, (status, actual)
    filtered = {**mixed, "completedBooksCount": 1}
    check("promoted genre alias, format and tag exclude book counts only", filtered)

    set_counting("GroupAsOne")
    check("group counted once with promoted member and full progress", {
        **filtered, "totalItems": 11, "completedItems": 6,
    })
    status, stats = request("/api/media/stats/advanced?scope=all")
    assert status == 200 and stats["totalTitles"] == 11, (status, stats)
    status, profile = request("/api/media/stats/taste-profile?scope=all")
    assert status == 200 and isinstance(profile["persona"], dict), (status, profile)
    print("PASS advanced and taste statistics HTTP 200")


if not __debug__:
    raise SystemExit("Run this storage check with Python assertions enabled")
if len(sys.argv) != 3:
    raise SystemExit("Usage: verify_native_storage.py <published-binary> <server-log>")

binary = Path(sys.argv[1]).absolute()
if any(part.lower() == "databases" for part in binary.parts):
    raise SystemExit("Use a published binary outside the Databases tree")
binary = binary.resolve(strict=True)
if any(part.lower() == "databases" for part in binary.parts):
    raise SystemExit("Use a published binary outside the Databases tree")
log_path = Path(sys.argv[2]).resolve()
if any(part.lower() == "databases" for part in log_path.parts):
    raise SystemExit("Use an isolated log directory")

with tempfile.TemporaryDirectory(prefix="tsundoku-native-storage-") as directory:
    fixture = Path(directory)
    executable_dir = fixture / "bin"
    executable_dir.mkdir()
    artifact = executable_dir / binary.name
    shutil.copyfile(binary, artifact)
    artifact.chmod(binary.stat().st_mode)
    # Copy native runtime libraries only. The server may also look beside its
    # executable for portable data, so it must run from this clean directory.
    for folder in (binary.parent, binary.parent / "lib"):
        if not folder.is_dir() or folder.is_symlink():
            continue
        target = executable_dir if folder == binary.parent else executable_dir / "lib"
        target.mkdir(exist_ok=True)
        for library in folder.iterdir():
            if (library.suffix == ".dll" or ".so" in library.suffixes) and library.is_file():
                resolved = library.resolve()
                if not resolved.is_relative_to(binary.parent):
                    raise RuntimeError(f"Native dependency leaves the artifact: {library.name}")
                shutil.copyfile(resolved, target / library.name)

    offline = fixture / "offline"
    offline.mkdir()
    (offline / "title.basics.tsv").write_text(
        "tconst\ttitleType\tprimaryTitle\toriginalTitle\tisAdult\tstartYear\tendYear\truntimeMinutes\tgenres\n"
        "tt1234567\tmovie\tAudit film\tAudit film\t0\t2020\t\\N\t91\tDrama\n",
        encoding="utf-8",
    )
    (offline / "anime-offline-database.jsonl").write_text(json.dumps({
        "title": "Audit anime", "type": "TV", "episodes": 12, "status": "FINISHED",
        "synonyms": ["Русский синоним"], "tags": ["Action", "умышленный троп"],
    }, ensure_ascii=False) + "\n", encoding="utf-8")
    with closing(sqlite3.connect(offline / "openvgdb.sqlite")) as db:
        db.executescript("""
            CREATE TABLE RELEASES (releaseID INTEGER PRIMARY KEY, romID INTEGER,
              releaseTitleName TEXT, TEMPsystemName TEXT, TEMPsystemShortName TEXT,
              releaseDate TEXT, releaseGenre TEXT, releaseDeveloper TEXT, releasePublisher TEXT,
              releaseCoverFront TEXT, releaseDescription TEXT);
            INSERT INTO RELEASES VALUES (1,1,'Audit game','Super Nintendo','SNES','1995',
              'RPG','Русская студия','Synthetic publisher',NULL,NULL);
        """)
    with closing(sqlite3.connect(offline / "legacy-anime.db")) as db:
        db.executescript("""
            CREATE TABLE OfflineMedia(Id TEXT, Title TEXT, OriginalTitle TEXT, Type TEXT,
              Year INTEGER, Genres TEXT, ExternalSource TEXT, ExternalId TEXT, ExtraDataJson TEXT);
            INSERT INTO OfflineMedia VALUES ('legacy','Legacy fixture',NULL,'anime',2024,
              'Action, искусственный троп','offline_anime','legacy','{"synonyms":["Старое название"]}');
        """)

    with closing(socket.socket()) as port:
        port.bind(("127.0.0.1", 0))
        url = f"http://127.0.0.1:{port.getsockname()[1]}"
        number = port.getsockname()[1]

    def request(path, method="GET", body=None, headers=None, *, expected_total=None):
        data = json.dumps(body, ensure_ascii=False).encode() if body is not None else None
        call = Request(url + path, data=data, method=method,
                       headers={"Content-Type": "application/json", **(headers or {})})
        try:
            response = urlopen(call, timeout=10)
        except HTTPError as error:
            response = error
        with response:
            if expected_total is not None:
                total = response.headers.get("X-Total-Count")
                assert total == str(expected_total), (path, total, expected_total)
            payload = response.read()
            return response.status, json.loads(payload) if payload else None

    def read_row(path, sql):
        with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True)) as db:
            return db.execute(sql).fetchone()

    with log_path.open("wb") as log, subprocess.Popen(
        [str(artifact), "--headless", "--host", "127.0.0.1", "--port", str(number), "--data-dir", directory],
        cwd=artifact.parent, stdout=log, stderr=subprocess.STDOUT,
        env={**os.environ, "DOTNET_RUNNING_IN_CONTAINER": "false", "ASPNETCORE_ENVIRONMENT": "Production"},
    ) as server:
        try:
            for _ in range(120):
                if server.poll() is not None:
                    raise RuntimeError(f"server exited during startup: {server.returncode}")
                try:
                    if request("/api/media")[0] == 200:
                        break
                except URLError:
                    pass
                time.sleep(.25)
            else:
                raise RuntimeError("native server never became ready")

            verify_security_boundaries(request)
            verify_media_stats(request, fixture / "tracker.db")

            alternate = "Кириллический тест 名称"
            status, created = request("/api/media", "POST", {"type": "movie", "title": "Audit original", "altTitles": [alternate]})
            assert status in (200, 201), (status, created)
            key = created["id"]
            stored, = read_row(fixture / "tracker.db", "SELECT AltTitles FROM MediaItems WHERE Title = 'Audit original'")
            assert alternate in stored and json.loads(stored) == [alternate], stored
            status, item = request("/api/media/" + key)
            assert status == 200 and item["altTitles"] == [alternate], item
            print("PASS alternate titles Serialize(IReadOnlyList) + Deserialize(List), literal Cyrillic and CJK")

            files = [offline / (name + "_offline.db") for name in ("anime", "movies", "games")]
            if not all(path.exists() for path in files):
                assert request("/api/settings/offline-databases/reindex", "POST")[0] == 202
            for _ in range(120):
                if all(path.exists() for path in files):
                    break
                time.sleep(.25)
            else:
                raise RuntimeError("offline import outputs did not appear")
            assert request("/api/settings/offline-databases")[0] == 200
            anime, movie, game = [read_row(path, "SELECT ExtraDataJson FROM OfflineMedia")[0] for path in files]
            assert "Русский синоним" in anime and json.loads(anime)["synonyms"] == ["Русский синоним"], anime
            print("PASS Anime JSONL importer wrote readable extra data")
            assert json.loads(movie)["runtimeMinutes"] == 91 and json.loads(movie)["imdbId"] == "tt1234567", movie
            print("PASS IMDb TSV importer wrote typed runtime and ID")
            assert "Русская студия" in game and json.loads(game)["developer"] == "Русская студия", game
            print("PASS OpenVGDB SQLite importer wrote readable developer metadata")
            genres, legacy = read_row(offline / "legacy-anime.db", "SELECT Genres,ExtraDataJson FROM OfflineMedia")
            assert genres == "action" and "искусственный троп" in legacy, (genres, legacy)
            assert json.loads(legacy)["synonyms"] == ["Старое название"], legacy
            print("PASS legacy genre cleanup preserved synonyms and moved the unknown tag")
            assert request("/api/system/shutdown", "POST")[0] == 204
            assert server.wait(timeout=20) == 0
            diagnostics = log_path.read_text(encoding="utf-8", errors="replace")
            assert "[Frontend Error] unspecified" in diagnostics
            assert "native-synthetic-private-diagnostic" not in diagnostics
            print("PASS native client diagnostics omitted fixture private text")
            print("PASS graceful native server exit")
        finally:
            if server.poll() is None:
                server.kill()
                server.wait(timeout=10)
