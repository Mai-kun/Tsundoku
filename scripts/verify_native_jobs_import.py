"""Verify admission, cancellation, SSE and import rollback on a private published server."""

import json
import sqlite3
import sys
import tempfile
from contextlib import closing
from pathlib import Path
from time import monotonic

from verify_native_media_transactions import LOOPBACK, copy_server, create, reject, rows, serve


def until(read, predicate):
    # Wait on received state, without using elapsed time as a success condition.
    deadline = monotonic() + 15
    while monotonic() < deadline:
        value = read()
        if predicate(value):
            return value
    raise AssertionError("Required job transition did not arrive")


def events(stream):
    for line in stream:
        if line.startswith(b"data:"):
            yield json.loads(line[5:])
    raise AssertionError("Unexpected SSE disconnect")


def exercise_jobs(request, url, data, before):
    # A private offline provider DB blocks only the manual lane. The application
    # library stays writable for admission and cancellation throughout the probe.
    provider = data / "offline" / "fixture.db"
    provider.parent.mkdir(exist_ok=True)
    titles = []
    for index in range(32):
        status, item = create(request, f"Synthetic fixture {index:02}")
        assert status == 201, status
        titles.append(item["id"])

    def schedule(index):
        return request(f"/api/media/{titles[index]}/enrich", "POST", {"source": "offline:fixture.db"})[0]

    def snapshot():
        return request("/api/jobs")[1]

    with closing(sqlite3.connect(provider)) as lock, LOOPBACK.open(url + "/api/jobs/stream", timeout=15) as stream:
        lock.execute("""CREATE TABLE OfflineMedia(Id,Title,OriginalTitle,Type,Year,Genres,
                      ExternalSource,ExternalId,ExtraDataJson)""")
        lock.execute("BEGIN EXCLUSIVE")
        updates = events(stream)
        assert schedule(0) == 200
        first = until(lambda: next(updates),
                      lambda j: j["mediaId"] == titles[0] and j["status"] == "Running")
        for index in range(1, 31):
            assert schedule(index) == 200, index
        result = schedule(31)
        current = snapshot()
        pending = [j for j in current if j["status"] == "Queued"]
        print("Manual admission", result, "pending", len(pending), "registry", len(current))
        assert result == (200 if before else 429)
        if not before:
            assert rows(data / "tracker.db", "SELECT SyncStatus FROM MediaItems WHERE Id=?",
                        titles[31].upper()) == [(0,)]
        assert len(pending) == (31 if before else 30)
        assert len(current) == len(pending) + 1
        cancelled = next(j["jobId"] for j in pending if j["mediaId"] == titles[1])
        assert request(f"/api/jobs/{cancelled}/cancel", "POST")[0] == 204
        observed = next(j for j in snapshot() if j["jobId"] == cancelled)
        assert observed["status"] == ("Queued" if before else "Cancelled")
        if not before:
            assert schedule(31) == 200
            with LOOPBACK.open(url + "/api/jobs/stream", timeout=15) as late:
                late_events = events(late)
                until(lambda: next(late_events),
                      lambda j: j["jobId"] == cancelled and j["status"] == "Cancelled")
        for job in snapshot():
            if job["status"] == "Queued" and job["jobId"] != cancelled and job["mediaId"] != titles[2]:
                assert request(f"/api/jobs/{job['jobId']}/cancel", "POST")[0] == 204
        if not before:
            # The first owner is still inside the blocked provider. Each subsequent
            # cancellation for that title must leave the running owner's row alone.
            def sync_status():
                return rows(data / "tracker.db", "SELECT SyncStatus FROM MediaItems WHERE Id=?",
                            titles[0].upper())

            until(sync_status, lambda state: state == [(1,)])
            for _ in range(3):
                assert schedule(0) == 200
                queued, = [j["jobId"] for j in snapshot()
                           if j["mediaId"] == titles[0] and j["status"] == "Queued"]
                assert request(f"/api/jobs/{queued}/cancel", "POST")[0] == 204
                assert sync_status() == [(1,)]
            print("PASS repeated queued cancellations preserve the running owner's Syncing state")
        assert request(f"/api/jobs/{first['jobId']}/cancel", "POST")[0] == 204
        lock.rollback()
        if not before:
            third = next(j["jobId"] for j in pending if j["mediaId"] == titles[2])
            expected = {first["jobId"]: (titles[0], "Cancelled"), cancelled: (titles[1], "Cancelled"),
                        third: (titles[2], "Completed")}
            for update in updates:
                job_id = update["jobId"]
                if job_id in expected and update["status"] in ("Cancelled", "Completed", "Failed"):
                    assert (update["mediaId"], update["status"]) == expected.pop(job_id), update
                if not expected:
                    break
            assert not expected
            until(lambda: rows(data / "tracker.db", "SELECT COUNT(*) FROM MediaItems WHERE SyncStatus=1"),
                  lambda counts: counts == [(0,)])
            print("PASS capacity, rejection, readmission, active and queued cancellation, late SSE and completion")


def exercise_import(request, url, database, before):
    csv = ("Title,Author,Number of Pages,My Rating,Exclusive Shelf,Book Id\n"
           "Cedar,Fixture,300,5,read,901\nOrchard,Example,150,0,to-read,902\n")
    preview = {"provider": "goodreads", "fileName": "fixture.csv", "content": csv}
    route = "/api/media/import/"
    status, parsed = request(route + "preview", "POST", preview)
    assert status == 200 and parsed["totalCount"] == 2, (status, parsed)
    selected = next(i for i in parsed["items"] if i["title"] == "Cedar")
    commit = {"items": [selected], "newListName": "Fixture selection", "skipDuplicates": True}

    def counts():
        return rows(database, """SELECT (SELECT COUNT(*) FROM MediaItems WHERE Title IN ('Cedar','Orchard')),
            (SELECT COUNT(*) FROM CustomLists WHERE Name='Fixture selection'),
            (SELECT COUNT(*) FROM CustomListItems)""")[0]

    assert counts() == (0, 0, 0)
    with reject(database, "BEFORE INSERT ON CustomListItems"):
        assert request(route + "commit", "POST", commit)[0] == 500
    print("After rejected membership (media, lists, links)", counts())
    if before:
        assert counts() == (1, 1, 0)
        return
    assert counts() == (0, 0, 0)
    with closing(sqlite3.connect(database.parent / "offline" / "fixture.db")) as lock:
        lock.execute("BEGIN EXCLUSIVE")
        status, result = request(route + "commit", "POST", commit)
        assert status == 200 and result["importedCount"] == 1
        assert counts() == (1, 1, 1)
        assert request(route + "preview", "POST", preview)[1]["existingCount"] == 1
        # The second enrichment is queued behind the blocked offline lookup.
        other = next(i for i in parsed["items"] if i["title"] == "Orchard")
        assert request(route + "commit", "POST", {"items": [other]})[1]["importedCount"] == 1
        pending = [j for j in request("/api/jobs")[1] if j["status"] == "Queued"]
        assert len(pending) == 1
        assert request(f"/api/jobs/{pending[0]['jobId']}/cancel", "POST")[0] == 204
        until(lambda: rows(database, "SELECT SyncStatus FROM MediaItems WHERE Title='Orchard'"),
              lambda state: state == [(0,)])
        active, = [j["jobId"] for j in request("/api/jobs")[1] if j["status"] == "Running"]
        with LOOPBACK.open(url + "/api/jobs/stream", timeout=15) as stream:
            updates = events(stream)
            lock.rollback()
            terminal = until(lambda: next(updates),
                             lambda j: j["jobId"] == active and j["status"] not in ("Queued", "Running"))
            assert terminal["status"] == "Completed", terminal
    assert rows(database, "SELECT SyncStatus FROM MediaItems WHERE Title='Cedar'") == [(0,)]
    assert request(route + "commit", "POST", {"items": [selected], "skipDuplicates": True})[0] == 200
    assert counts() == (2, 1, 1)
    print("PASS queued batch cancellation releases Syncing without losing the imported row")
    print("PASS preview, selection, rollback, retry and duplicate prevention")


def verify(binary, logs, fixture, before):
    executable = copy_server(binary, fixture / "bin")
    data = fixture / "library"
    database = data / "tracker.db"
    with serve(executable, data, fixture, logs / "startup.log") as (request, url):
        assert request("/api/settings/offline-mode", "PUT", {"offlineMode": True})[0] == 200
        exercise_jobs(request, url, data, before)
        exercise_import(request, url, database, before)
    with serve(executable, data, fixture, logs / "restart.log") as (request, _):
        assert rows(database, "PRAGMA integrity_check") == [("ok",)]
        assert not rows(database, "PRAGMA foreign_key_check")
        expected = [("Cedar",)] if before else [("Cedar",), ("Orchard",)]
        assert rows(database, "SELECT Title FROM MediaItems WHERE Title IN ('Cedar','Orchard') ORDER BY Title") == expected
        assert not request("/api/jobs")[1]
    if not before:
        for name in ("startup.log", "restart.log"):
            log = (logs / name).read_bytes()
            assert b"[ExternalHttp]" not in log and b"[ExternalApi] Querying" not in log, name
        print("PASS offline import without external provider requests in server logs")
    print("PASS restart, SQLite integrity and graceful shutdown")


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) not in (3, 4) or sys.argv[3:] not in ([], ["--before"]):
        sys.exit("Usage: python verify_native_jobs_import.py <published Tsundoku> <new log directory> [--before]")
    artifact = Path(sys.argv[1]).resolve(strict=True)
    output = Path(sys.argv[2]).resolve()
    if any(part.casefold() == "databases" for path in (artifact, output) for part in path.parts):
        sys.exit("Use isolated paths outside the Databases tree.")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix="native-jobs-") as directory:
        verify(artifact, output, Path(directory).resolve(), bool(sys.argv[3:]))
