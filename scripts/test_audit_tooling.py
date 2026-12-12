"""Exercise audit exit codes and unavailable metrics with disposable fixtures."""

import json
import os
import shutil
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path


SCRIPTS = Path(__file__).resolve().parent
DART = os.environ.get("TSUNDOKU_DART") or shutil.which("dart")


@unittest.skipUnless(DART, "Dart SDK is required")
class AuditToolingTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="tsundoku-audit-tests-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "scripts").mkdir()

    def run_script(self, name, *args):
        source = self.root / "scripts" / name
        shutil.copy2(SCRIPTS / name, source)
        environment = dict(os.environ, TEMP=str(self.root), TMP=str(self.root))
        return subprocess.run(
            [DART, "run", str(source), *map(str, args)],
            capture_output=True, text=True, cwd=self.root, env=environment,
            encoding="utf-8", errors="replace", timeout=60, check=False,
        )

    def test_dead_process_cannot_pass_smoke(self):
        binary = Path(os.environ["SystemRoot"]) / "System32" / "where.exe" if os.name == "nt" else "/bin/false"
        result = self.run_script("smoke_test_artifact.dart", binary)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Server boot", result.stderr)

    def test_benchmark_export_without_statistics_fails(self):
        artifact = self.root / "benchmarks"
        results = artifact / "results"
        results.mkdir(parents=True)
        (results / "stats-report-full.json").write_text(json.dumps({
            "Benchmarks": [{"Method": "CalculateAdvancedStats", "Statistics": None}]
        }), encoding="utf-8")
        result = self.run_script("run_benchmarks.dart", "--skip-run", artifact)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Missing/invalid mean", result.stderr)

    def test_sqlite_inspection_requires_an_explicit_fixture(self):
        shutil.copy2(SCRIPTS / "sqlite_ffi.dart", self.root / "scripts/sqlite_ffi.dart")
        with closing(sqlite3.connect(self.root / "healthy.db")) as db:
            db.execute("CREATE TABLE fixture (id INTEGER)")
        result = self.run_script("inspect_sqlite_health.dart")
        self.assertNotEqual(result.returncode, 0)
        result = self.run_script("inspect_sqlite_health.dart", self.root / "healthy.db")
        self.assertEqual(result.returncode, 0, result.stderr)
        data = json.loads((self.root / "reports/sqlite-health.json").read_text())
        self.assertEqual(data["integrityStatus"], "ok")
        self.assertNotIn("walCheckpoint", data)


if __name__ == "__main__":
    unittest.main()
