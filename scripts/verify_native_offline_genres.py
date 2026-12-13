"""Exercise one-pass genre migration on a disposable, published NativeAOT server."""

import json
import sqlite3
import sys
import tempfile
from contextlib import closing
from pathlib import Path

from verify_native_media_transactions import copy_server, rows, serve


def verify(binary, root, log):
    executable = copy_server(binary, root / "app")
    data = root / "library"
    offline = data / "offline"
    offline.mkdir(parents=True)
    database = offline / "anime_offline.db"
    tags = [f"trope-{number}" for number in range(25)]
    with closing(sqlite3.connect(database)) as db, db:
        db.executescript("""
            CREATE TABLE OfflineMedia (
                Id TEXT PRIMARY KEY, Title TEXT NOT NULL, OriginalTitle TEXT,
                Type TEXT NOT NULL, Year INTEGER, Genres TEXT, ExternalSource TEXT,
                ExternalId TEXT, ExtraDataJson TEXT
            );
            WITH RECURSIVE seq(id) AS (
                VALUES(1) UNION ALL SELECT id + 1 FROM seq WHERE id < 65536
            )
            INSERT INTO OfflineMedia (Id, Title, Type, Genres)
            SELECT id, 'Fixture', 'anime', 'action' FROM seq;
        """)
        db.execute("INSERT INTO OfflineMedia (Id,Title,Type,Genres) VALUES ('long','Fixture','anime',?)",
                   (", ".join(tags + ["action"]),))

    with serve(executable, data, root, log) as (request, _):
        assert request("/api/settings/offline-databases")[0] == 200
        assert rows(database, "SELECT Value FROM DbMeta WHERE Key='genres_dictionary_cleanup'") == [("1",)]
        assert rows(database, "SELECT COUNT(*) FROM OfflineMedia WHERE Genres='action'") == [(65537,)]
        extra, = rows(database, "SELECT ExtraDataJson FROM OfflineMedia WHERE Id='long'")[0]
        assert json.loads(extra)["tags"] == tags
    print("PASS: 65537 offline rows, long genre list, clean shutdown")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="tsundoku-genres-") as directory:
        verify(Path(sys.argv[1]).resolve(), Path(directory).resolve(), Path(sys.argv[2]).resolve())
