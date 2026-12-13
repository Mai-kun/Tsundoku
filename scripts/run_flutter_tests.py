"""Run the full Flutter suite and recognize the exact Phase 3.3 golden differences."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


# Each pair is the matcher-produced masterImage/testImage SHA-256 from Phase 3.3.
# An identical image pair gives the identical visual difference.
KNOWN = {
    ("media_detail_view_golden_test.dart", "media_detail_view golden"): (
        "media_detail_view", 102292,
        "3bafd836293168a8a781315c5e1835c30157770a11938aab802b1dc177c14ff6",
        "1871167afdf4dcc965ce73b59d2076c864aac8d930a11ef86afcd31de07157fb",
    ),
    ("view_screenshots_test.dart", "golden 09_settings_import"): (
        "09_settings_import", 537248,
        "64588d87a3af0e0d8a9191268ff227fbc523121f266e2e980292a285a3a254e0",
        "8ac42e59958673677750439fe60fe4f88368845d1cbcd7d8ca8f6d0ecac5b611",
    ),
    ("view_screenshots_test.dart", "golden 10_media_detail_view"): (
        "10_media_detail_view", 756,
        "a669e21841600e1faaf53683670a34198367361a675509b744a0bb1430367028",
        "b9461e4ac36485adc3afd83da34b3c7bf3e6966f87304a79265030f8bee36f7e",
    ),
}
EXCEPTION = "EXCEPTION CAUGHT BY "


def signature(path):
    if path.is_file():
        stat = path.stat()
        return stat.st_mtime_ns, stat.st_ctime_ns
    return None


def image_paths(directory, name):
    return [directory / f"{name}_{kind}.png" for kind in ("masterImage", "testImage")]


def read_events(lines):
    for line in lines:
        if not line.strip():
            continue
        event = json.loads(line)
        # With coverage enabled, Flutter also emits VM-service notifications.
        if isinstance(event, list) and event and all(
            isinstance(item, dict) and item.get("event") == "test.startedProcess" for item in event
        ):
            continue
        if not isinstance(event, dict):
            raise ValueError("Unexpected Flutter machine-report entry")
        yield event


def classify(events, returncode, golden_dir, before):
    if not events or events[0]["type"] != "start" or events[-1]["type"] != "done":
        raise ValueError("Flutter machine report is incomplete")
    suites = {e["suite"]["id"]: e["suite"]["path"] for e in events if e["type"] == "suite"}
    started = {e["test"]["id"]: e["test"] for e in events if e["type"] == "testStart"}
    finished = {e["testID"]: e for e in events if e["type"] == "testDone"}
    if not started or started.keys() != finished.keys():
        raise ValueError("Flutter did not complete every started test")

    failures = {test_id for test_id, e in finished.items() if e["result"] != "success"}
    errors = {}
    exceptions = {}
    for event in events:
        if event["type"] == "error":
            errors.setdefault(event["testID"], []).append(event["error"])
        if event["type"] == "print" and EXCEPTION in event["message"]:
            exceptions.setdefault(event["testID"], []).append(event["message"])

    passed = sum(not e["hidden"] and not e["skipped"] and e["result"] == "success" for e in finished.values())
    skipped = sum(not e["hidden"] and e["skipped"] for e in finished.values())
    print(f"Flutter exit {returncode}: {passed} passed, {skipped} skipped, {len(failures)} failed.")
    if returncode == 0 and events[-1]["success"] is True and not failures and not errors:
        return []
    if returncode != 1 or events[-1]["success"] is not False or not failures or failures != errors.keys():
        raise ValueError("Flutter failed without a complete test-failure report")

    known = []
    for test_id in sorted(failures):
        test = started[test_id]
        test_name = test["name"]
        suite = Path(suites[test["suiteID"]]).resolve()
        record = KNOWN.get((suite.name, test_name))
        if suite.parent != golden_dir or record is None:
            raise ValueError(f"Unhandled test failure: {suite}: {test_name}")

        image, pixels, master_hash, test_hash = record
        error = f"Test failed. See exception logs above.\nThe test description was: {test_name}"
        messages = exceptions.get(test_id, [])
        assertion = rf'^Golden "goldens/{image}\.png": Pixel test failed, [\d.]+%, {pixels}px diff detected\.$'
        if (errors[test_id] != [error] or len(messages) != 1
                or not re.search(assertion, messages[0], re.MULTILINE)
                or "LocalFileComparator.compare" not in messages[0]):
            raise ValueError(f"Unexpected failure for {test_name}")
        for path, digest in zip(image_paths(golden_dir / "failures", image), (master_hash, test_hash)):
            current = signature(path)
            if current is None or current == before[path] or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
                raise ValueError(f"Current golden evidence differs from Phase 3.3: {path.name}")
        known.append(image)
    return known


def flutter_exit_code(raw_code, known, allow_known_goldens):
    if allow_known_goldens and known:
        return 0
    return raw_code


def worker_args(limit):
    if limit is None:
        return []
    if not re.fullmatch(r"[1-9][0-9]*", limit):
        raise ValueError("TSUNDOKU_FLUTTER_TEST_CONCURRENCY must be a positive integer")
    return [f"--concurrency={limit}"]


def main(evidence, allow_known_goldens):
    package = Path(__file__).resolve().parents[1] / "tsundoku-flutter"
    golden_dir = package / "test" / "goldens"
    evidence = evidence.resolve()
    before = {
        path: signature(path)
        for image, *_ in KNOWN.values()
        for path in image_paths(golden_dir / "failures", image)
    }
    log = evidence / "flutter-machine.jsonl"
    flutter = shutil.which("flutter")
    if flutter is None:
        print("Flutter SDK was not found on PATH.", file=sys.stderr)
        return 1
    try:
        workers = worker_args(os.environ.get("TSUNDOKU_FLUTTER_TEST_CONCURRENCY"))
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    with log.open("wb") as output:
        result = subprocess.run(
            [flutter, "test", "--no-pub", "--no-enable-impeller", "--machine", "--coverage",
             f"--coverage-path={evidence / 'lcov.info'}", *workers],
            cwd=package, stdout=output, check=False,
        )
    print(f"Raw Flutter report (exit {result.returncode}): {log}")
    try:
        with log.open(encoding="utf-8") as report:
            events = list(read_events(report))
        known = classify(events, result.returncode, golden_dir, before)
    except (KeyError, OSError, TypeError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    for image in known:
        print(f"Known Phase 3.3 golden difference, byte-identical image pair: {image}.png")
        for path in image_paths(golden_dir / "failures", image):
            shutil.copyfile(path, evidence / path.name)
    return flutter_exit_code(result.returncode, known, allow_known_goldens)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--allow-known-goldens", action="store_true")
    args = parser.parse_args()
    sys.exit(main(args.evidence, args.allow_known_goldens))
