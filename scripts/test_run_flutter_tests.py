"""Exercise the machine-report classification for narrowly scoped golden failures."""

import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from run_flutter_tests import classify, flutter_exit_code, image_paths, read_events, signature


class FlutterTestGateTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.golden_dir = Path(temporary.name).resolve()
        failure_dir = self.golden_dir / "failures"
        failure_dir.mkdir()
        self.master, self.actual = image_paths(failure_dir, "snapshot")
        self.master.write_bytes(b"master")
        self.actual.write_bytes(b"actual")
        self.before = {self.master: None, self.actual: None}
        test = {"id": 1, "suiteID": 0, "name": "reviewed golden"}
        self.events = [
            {"type": "start"},
            {"type": "suite", "suite": {"id": 0, "path": str(self.golden_dir / "golden_test.dart")}},
            {"type": "testStart", "test": test},
            {"type": "print", "testID": 1, "message": (
                'EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK\n'
                'Golden "goldens/snapshot.png": Pixel test failed, 1.0%, 123px diff detected.\n'
                'LocalFileComparator.compare'
            )},
            {"type": "error", "testID": 1, "error": (
                "Test failed. See exception logs above.\nThe test description was: reviewed golden"
            )},
            {"type": "testDone", "testID": 1, "result": "error", "hidden": False, "skipped": False},
            {"type": "done", "success": False},
        ]
        recorded = {
            ("golden_test.dart", test["name"]): (
                "snapshot", 123, hashlib.sha256(b"master").hexdigest(), hashlib.sha256(b"actual").hexdigest(),
            ),
        }
        mock = patch("run_flutter_tests.KNOWN", recorded)
        mock.start()
        self.addCleanup(mock.stop)

    def classify(self):
        return classify(self.events, 1, self.golden_dir, self.before)

    def test_worker_limit_is_optional_and_only_accepts_a_positive_integer(self):
        from run_flutter_tests import worker_args

        self.assertEqual(worker_args(None), [])
        self.assertEqual(worker_args("3"), ["--concurrency=3"])
        for bad in ("0", "-1", "", "2 --no-coverage", "many"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                worker_args(bad)

    def test_exact_recorded_failure_is_reported(self):
        self.assertEqual(self.classify(), ["snapshot"])

    def test_only_the_gate_can_accept_the_recorded_difference(self):
        known = self.classify()
        self.assertEqual(flutter_exit_code(1, known, allow_known_goldens=False), 1)
        self.assertEqual(flutter_exit_code(1, known, allow_known_goldens=True), 0)
        self.assertEqual(flutter_exit_code(1, [], allow_known_goldens=True), 1)

    def test_unrelated_test_failure_is_rejected(self):
        self.events[2]["test"]["name"] = "unrelated test"
        with self.assertRaisesRegex(ValueError, "Unhandled test failure"):
            self.classify()

    def test_additional_flutter_exception_is_rejected(self):
        self.events.insert(4, {"type": "print", "testID": 1, "message": "EXCEPTION CAUGHT BY RENDERING LIBRARY"})
        with self.assertRaisesRegex(ValueError, "Unexpected failure"):
            self.classify()

    def test_changed_or_stale_image_is_rejected(self):
        self.before[self.actual] = signature(self.actual)
        with self.assertRaisesRegex(ValueError, "golden evidence differs"):
            self.classify()
        self.actual.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "golden evidence differs"):
            self.classify()

    def test_incomplete_report_is_rejected(self):
        self.events.pop()
        with self.assertRaisesRegex(ValueError, "machine report is incomplete"):
            self.classify()

    def test_coverage_process_notification_is_ignored(self):
        lines = ['{"type":"start"}', '[{"event":"test.startedProcess","params":{}}]', '{"type":"done"}']
        self.assertEqual(list(read_events(lines)), [{"type": "start"}, {"type": "done"}])
        with self.assertRaisesRegex(ValueError, "Unexpected Flutter machine-report entry"):
            list(read_events(['[{"event":"unexpected"}]']))
