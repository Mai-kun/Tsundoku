"""Measure a published Tsundoku process against a disposable local workload."""

import argparse
import base64
from contextlib import closing
import ctypes
import http.client
import json
import math
import os
from pathlib import Path
import platform
import shutil
import signal
import socket
import sqlite3
import subprocess
import tempfile
import time


SOAK_PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRP0AAAAASUVORK5CYII="
)


def guarded_path(value, must_exist=False):
    raw = Path(value).absolute()
    if "databases" in (part.casefold() for part in raw.parts):
        raise ValueError("Use isolated paths outside Databases")
    resolved = raw.resolve(strict=must_exist)
    if "databases" in (part.casefold() for part in resolved.parts):
        raise ValueError("Use isolated paths outside Databases")
    return resolved


def copy_artifact(binary, destination):
    destination.mkdir()
    shutil.copy2(binary, destination / binary.name)
    for folder in (binary.parent, binary.parent / "lib"):
        if not folder.is_dir():
            continue
        target = destination if folder == binary.parent else destination / "lib"
        target.mkdir(exist_ok=True)
        for library in folder.iterdir():
            if library.is_file() and (library.suffix == ".dll" or ".so" in library.suffixes):
                source = guarded_path(library, True)
                if not source.is_relative_to(binary.parent):
                    raise ValueError("A native library points outside the artifact")
                shutil.copy2(source, target / library.name)
    return destination / binary.name


def windows_counters(pid):
    from ctypes import wintypes

    class Memory(ctypes.Structure):
        _fields_ = [("size", wintypes.DWORD), ("faults", wintypes.DWORD)] + [
            (name, ctypes.c_size_t)
            for name in ("peak_ws", "ws", "peak_pool", "pool", "peak_np", "np", "page", "peak_page", "private")
        ]

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
    kernel.OpenProcess.restype = wintypes.HANDLE
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    kernel.GetProcessHandleCount.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
    kernel.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.POINTER(wintypes.FILETIME)] * 4
    kernel.K32GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.POINTER(Memory), wintypes.DWORD]
    handle = kernel.OpenProcess(0x0410, False, pid)
    if not handle:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        memory = Memory()
        memory.size = ctypes.sizeof(memory)
        handles = wintypes.DWORD()
        created, exited, kernel_time, user_time = (wintypes.FILETIME() for _ in range(4))
        if not (kernel.K32GetProcessMemoryInfo(handle, ctypes.byref(memory), memory.size)
                and kernel.GetProcessHandleCount(handle, ctypes.byref(handles))
                and kernel.GetProcessTimes(handle, ctypes.byref(created), ctypes.byref(exited),
                                           ctypes.byref(kernel_time), ctypes.byref(user_time))):
            raise ctypes.WinError(ctypes.get_last_error())
        ticks = sum((value.dwHighDateTime << 32) + value.dwLowDateTime for value in (kernel_time, user_time))
        return {"rssBytes": memory.ws, "privateCommitBytes": memory.private,
                "handles": handles.value, "fileDescriptors": None, "cpuSeconds": ticks / 10_000_000}
    finally:
        kernel.CloseHandle(handle)


def process_counters(pid):
    if os.name == "nt":
        return windows_counters(pid)
    proc = Path("/proc") / str(pid)
    status = dict(line.split(":", 1) for line in (proc / "status").read_text().splitlines() if ":" in line)
    stat = (proc / "stat").read_text().rsplit(")", 1)[1].split()
    return {"rssBytes": int(status["VmRSS"].split()[0]) * 1024, "privateCommitBytes": None,
            "handles": None, "fileDescriptors": len(list((proc / "fd").iterdir())),
            "threads": int(status["Threads"]), "cpuSeconds": (int(stat[11]) + int(stat[12])) / os.sysconf("SC_CLK_TCK")}


def disk_bytes(directory):
    return sum(entry.stat().st_size for entry in directory.rglob("*") if entry.is_file()) if directory.exists() else 0


def workload(args, output):
    binary = guarded_path(args.binary, True)
    client_artifact = guarded_path(args.client, True) if args.client else None
    with tempfile.TemporaryDirectory(prefix="tsundoku-soak-") as work:
        root = guarded_path(work)
        exe = copy_artifact(binary, root / "bin")
        data, temp, profile = (root / part for part in ("data", "temp", "profile"))
        for folder in (data / "offline", temp, profile):
            folder.mkdir(parents=True)
        database = data / "tracker.db"
        (data / "offline/title.basics.tsv").write_text(
            "tconst\ttitleType\tprimaryTitle\toriginalTitle\tisAdult\tstartYear\tendYear\truntimeMinutes\tgenres\n"
            "tt1234567\tmovie\tSoak fixture\tSoak fixture\t0\t2020\t\\N\t91\tDrama\n", encoding="utf-8")
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        env = {**{k: v for k, v in os.environ.items() if not k.startswith("TSUNDOKU_")},
               "ASPNETCORE_ENVIRONMENT": "Production", "DOTNET_RUNNING_IN_CONTAINER": "false",
               "TMPDIR": str(temp), "TMP": str(temp), "TEMP": str(temp), "XDG_DATA_HOME": str(profile / "share"),
               "XDG_CONFIG_HOME": str(profile / "config"), "APPDATA": str(profile), "LOCALAPPDATA": str(profile)}
        counts = {}
        errors, timeouts = 0, 0
        client = None
        token = None
        completed_jobs = set()

        def request(label, route, expected=200, method="GET", body=None, content="application/json", credential=True):
            nonlocal errors, timeouts
            counts[label] = counts.get(label, 0) + 1
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            headers = {"Content-Type": content}
            if token and credential:
                headers["Authorization"] = "Bearer " + token
            try:
                conn.request(method, route, json.dumps(body).encode() if isinstance(body, dict) else body, headers)
                with conn.getresponse() as response:
                    payload = response.read()
                    if response.status != expected:
                        raise RuntimeError(f"{label} returned {response.status}, expected {expected}")
                    if response.headers.get("Content-Type", "").startswith("application/json") and payload:
                        return json.loads(payload)
                    return payload
            except TimeoutError:
                timeouts += 1
                raise
            except (OSError, RuntimeError, http.client.HTTPException, ValueError):
                errors += 1
                raise
            finally:
                conn.close()

        def record(entry):
            output.write(json.dumps(entry, separators=(",", ":")) + "\n")
            output.flush()

        def poll_jobs():
            jobs = request("jobs", "/api/jobs")
            for job in jobs:
                if job["status"] in ("Cancelled", "Failed"):
                    raise RuntimeError("The offline fixture job did not complete")
                if job["status"] == "Completed":
                    completed_jobs.add(job["jobId"])
            return len(jobs)

        stdout = output.name + ".server.log"
        with open(stdout, "wb") as log, subprocess.Popen(
            [str(exe), "--headless", "--host", "127.0.0.1", "--port", str(port), "--data-dir", str(data)],
            cwd=exe.parent, env=env, stdout=log, stderr=subprocess.STDOUT,
        ) as server:
            with open(output.name + ".client.log", "wb") as client_log:
                try:
                    for _ in range(150):
                        if server.poll() is not None:
                            raise RuntimeError(f"Server exited during startup ({server.returncode})")
                        try:
                            request("startup", "/healthz", 204)
                            break
                        except OSError:
                            time.sleep(.1)
                    else:
                        raise RuntimeError("Server startup timed out")
                    errors = timeouts = 0
                    counts.clear()
                    token = request("create_admin", "/api/settings/tokens", 201, "POST",
                                    {"name": "soak-fixture", "canRead": True, "canWrite": True, "canDelete": True})["rawToken"]
                    if client_artifact is None:
                        request("set_policy", "/api/settings/auth-policy", 200, "PUT", {"authRequirementMode": "always"})
                        request("unauthenticated", "/api/media", 401, credential=False)
                    ids = [
                        request("seed_media", "/api/media", 201, "POST",
                                {"type": "manga", "title": f"Soak synthetic title {i:03d}", "totalChapters": 100})["id"]
                        for i in range(args.rows)
                    ]
                    body = (b"--soakboundary\r\nContent-Disposition: form-data; name=\"setAsActive\"\r\n\r\ntrue\r\n"
                            b"--soakboundary\r\nContent-Disposition: form-data; name=\"file\"; filename=\"soak.png\"\r\n"
                            b"Content-Type: image/png\r\n\r\n" + SOAK_PNG + b"\r\n--soakboundary--\r\n")
                    cover = request("upload_cover", f"/api/media/{ids[0]}/covers", 200, "POST", body,
                                    "multipart/form-data; boundary=soakboundary")["coverUrl"]
                    if not cover.startswith(("/media-assets/", "/covers/")):
                        raise RuntimeError("Fixture cover was not stored locally")
                    if client_artifact:
                        client_dir = root / "ui"
                        shutil.copytree(client_artifact.parent, client_dir, ignore=shutil.ignore_patterns(
                            "connections.json", "settings.jsonc", "storage.json", ".secret.key", "Databases"))
                        client = subprocess.Popen([str(client_dir / client_artifact.name), "--url", f"http://127.0.0.1:{port}"],
                                                  cwd=client_dir, env=env, stdout=client_log, stderr=subprocess.STDOUT)

                    start = time.monotonic()
                    deadline = start + args.seconds
                    next_sample = start
                    next_job = start
                    cycles = samples = 0
                    record({"type": "start", "platform": platform.platform(), "pid": server.pid,
                            "clientPid": client.pid if client else None, "rows": args.rows,
                            "durationSeconds": args.seconds, "sampleSeconds": args.sample_seconds,
                            "intervalSeconds": args.interval_seconds})
                    while time.monotonic() < deadline:
                        if client and client.poll() is not None:
                            raise RuntimeError("The Flutter client exited before the soak ended")
                        cycle_start = time.monotonic()
                        try:
                            request("list", "/api/media?type=manga&limit=25&offset=0")
                            request("search", "/api/media?search=synthetic&limit=25")
                            request("update_progress", f"/api/media/{ids[cycles % len(ids)]}/progress", 204, "PUT",
                                    {"currentProgress": 1 + cycles % 90})
                            request("cover", cover)
                            request("statistics", "/api/media/stats")
                            if cycles % 20 == 0:
                                request("advanced_statistics", "/api/media/stats/advanced")
                            if cycle_start >= next_job:
                                request("reindex", "/api/settings/offline-databases/reindex", 202, "POST")
                                next_job = cycle_start + 30
                            active = poll_jobs()
                            if cycle_start >= next_sample:
                                telemetry = request("telemetry", "/api/logs/telemetry")
                                sample = {"type": "sample", "seconds": round(cycle_start - start, 3),
                                          "server": process_counters(server.pid), "managedHeapMiB": telemetry["gcHeapMb"],
                                          "serverThreads": telemetry["threads"], "registryJobs": active,
                                          "completedJobs": len(completed_jobs), "requests": sum(counts.values()),
                                          "errors": errors, "timeouts": timeouts,
                                          "sqliteWalBytes": (data / "tracker.db-wal").stat().st_size if (data / "tracker.db-wal").exists() else 0,
                                          "cacheBytes": disk_bytes(data / "search_cache_images"), "tempBytes": disk_bytes(temp)}
                                if client:
                                    sample["client"] = process_counters(client.pid)
                                record(sample)
                                samples += 1
                                next_sample = cycle_start + args.sample_seconds
                        except (TimeoutError, OSError, RuntimeError, http.client.HTTPException, ValueError) as error:
                            record({"type": "error", "seconds": round(cycle_start - start, 3), "error": str(error)})
                            raise
                        cycles += 1
                        time.sleep(max(0, min(deadline, cycle_start + args.interval_seconds) - time.monotonic()))
                    runtime = time.monotonic() - start
                    request("shutdown", "/api/system/shutdown", 204, "POST")
                    server.wait(timeout=20)
                    with closing(sqlite3.connect(database.as_uri() + "?mode=ro", uri=True)) as db:
                        integrity = db.execute("PRAGMA integrity_check").fetchall() == [("ok",)]
                    passed = (runtime >= args.seconds and integrity and server.returncode == 0
                              and errors == 0 and timeouts == 0 and bool(completed_jobs))
                    record({"type": "summary", "passed": passed, "elapsedSeconds": round(runtime, 3),
                            "cycles": cycles, "samples": samples, "requestsByOperation": counts,
                            "errors": errors, "timeouts": timeouts, "completedJobs": len(completed_jobs),
                            "sqliteIntegrity": integrity, "serverExitCode": server.returncode})
                    return 0 if passed else 1
                finally:
                    for child in (client, server):
                        if child is not None and child.poll() is None:
                            child.terminate()
                            try:
                                child.wait(timeout=10)
                            except subprocess.TimeoutExpired:
                                child.kill()
                                child.wait(timeout=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary")
    parser.add_argument("output")
    parser.add_argument("--client", help="Flutter bundle executable in an isolated desktop account")
    parser.add_argument("--seconds", type=int, default=7200)
    parser.add_argument("--sample-seconds", type=float, default=60)
    parser.add_argument("--interval-seconds", type=float, default=1)
    parser.add_argument("--rows", type=int, default=60)
    args = parser.parse_args()
    if args.seconds <= 0 or args.rows <= 0 or not all(
        math.isfinite(value) and value > 0 for value in (args.sample_seconds, args.interval_seconds)
    ):
        parser.error("All workload parameters must be finite and positive")

    def stop(signum, _frame):
        raise SystemExit(128 + signum)

    signal.signal(signal.SIGTERM, stop)
    destination = guarded_path(args.output)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with destination.open("x", encoding="utf-8") as output:
        return workload(args, output)


if __name__ == "__main__":
    raise SystemExit(main())
