"""Exercise the recovery sweep using only synthetic Git repositories."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import workspace_lifecycle as lifecycle


class WorkspaceTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="tsundoku-lifecycle-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve() / "primary"
        self.root.mkdir()
        self.path = self.root.parent / "agent"
        self.run_dir = self.root / "reports" / "phase" / "run"
        self.manifest = self.run_dir / "resources.json"
        self.git("init", "-b", "dev")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "core.hooksPath", str(self.root / ".git" / "empty-hooks"))
        (self.root / ".gitignore").write_text("reports/\ncache/\n")
        self.git("add", ".gitignore")
        self.git("commit", "-m", "test: create baseline")
        self.base = self.git("rev-parse", "HEAD")
        self.create = ["create", "--task", "phase", "--agent", "a", "--owner", "tester",
                       "--path", str(self.path), "--branch", "task/fixture"]
        self.attest = ["--owner-stopped", "--tests-passed", "--integration-passed",
                       "--evidence-retained", "--idle"]

    def git(self, *args, cwd=None):
        return subprocess.check_output(["git", *args], cwd=cwd or self.root, text=True).strip()

    def cli(self, *args, ok=True):
        result = subprocess.run(
            [sys.executable, lifecycle.__file__, "--run", str(self.run_dir), *args],
            cwd=self.root, capture_output=True, text=True, timeout=60, check=False,
        )
        self.assertEqual(result.returncode == 0, ok, (args, result.stderr, result.stdout))
        return result.stdout

    def record(self):
        return json.loads(self.manifest.read_text(encoding="utf-8"))[0]

    def complete(self, head=None, **kw):
        self.cli("complete", "--agent", "a", "--head", head or self.base, *self.attest, **kw)

    def test_only_merged_tip_is_released_and_evidence_survives(self):
        self.cli(*self.create)
        record = self.record()
        self.assertEqual(record["state"], "active")
        self.assertEqual(record["base"], self.base)
        evidence = Path(record["evidence"]) / "log.txt"
        evidence.write_text("test results")
        (self.path / "file").write_text("work")
        self.git("add", "file", cwd=self.path)
        self.git("commit", "-m", "test: simulate work", cwd=self.path)
        tip = self.git("rev-parse", "HEAD", cwd=self.path)
        self.complete(ok=False)
        self.complete(tip, ok=False)
        self.cli("sweep", "--apply")
        self.assertTrue(self.path.exists())
        self.git("merge", "--ff-only", tip)
        self.complete(tip)
        self.cli("sweep")
        self.assertTrue(self.path.exists())
        self.cli("sweep", "--apply")
        self.assertFalse(self.path.exists())
        self.assertEqual(self.record()["state"], "removed")
        self.assertEqual(evidence.read_text(), "test results")
        self.assertEqual(self.git("rev-parse", "dev"), tip)
        self.cli("sweep", "--apply")
        self.assertTrue(list(self.run_dir.glob("cleanup-*.json")))

    def test_active_dirty_ignored_and_locked_checkouts_are_kept(self):
        self.cli(*self.create)
        self.cli("complete", "--agent", "a", "--head", self.base, ok=False)
        self.cli("sweep", "--apply")
        self.assertTrue(self.path.exists())
        self.complete()
        self.git("worktree", "lock", str(self.path))
        self.cli("sweep", "--apply")
        self.assertTrue(self.path.exists())
        self.git("worktree", "unlock", str(self.path))
        folder = self.path / "cache"
        folder.mkdir()
        marker = folder / "result.log"
        marker.write_text("irreplaceable")
        self.cli("sweep", "--apply")
        self.assertEqual(marker.read_text(), "irreplaceable")
        marker.unlink()
        folder.rmdir()
        tracked = self.path / ".gitignore"
        tracked.write_text("user change")
        self.cli("sweep", "--apply")
        self.assertEqual(tracked.read_text(), "user change")

    def test_replacement_at_same_path_and_branch_is_not_owned(self):
        self.cli(*self.create)
        self.complete()
        self.git("worktree", "remove", str(self.path))
        self.git("worktree", "add", "--quiet", str(self.path), "task/fixture")
        self.cli("sweep", "--apply")
        self.assertTrue(self.path.exists())

    def test_external_registration_requires_explicit_binding_and_correct_head(self):
        self.run_dir.mkdir(parents=True)
        record = dict(agent="a", task="phase", owner="tester", branch="task/fixture",
                      base=self.base, path=str(self.path), state="active", created=lifecycle.now(),
                      evidence=str(self.run_dir / "a"), eligibility="manual attestation")
        self.manifest.write_text(json.dumps([record]), encoding="utf-8-sig")
        self.git("worktree", "add", "--quiet", "-b", record["branch"], str(self.path))
        self.complete(ok=False)
        self.cli("bind", "--agent", "a", "--head", "0" * 40, ok=False)
        self.cli("bind", "--agent", "a", "--head", self.base)
        self.complete()
        self.assertEqual(self.record()["state"], "complete")

    def test_process_in_command_line_blocks_removal(self):
        self.cli(*self.create)
        self.complete()
        child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(120)", str(self.path)])
        try:
            self.cli("sweep", "--apply")
            self.assertTrue(self.path.exists())
        finally:
            child.terminate()
            child.wait(timeout=10)

    def test_cwd_only_reference_blocks_removal(self):
        self.cli(*self.create)
        self.complete()
        child = subprocess.Popen(
            [sys.executable, "-c", "import time; print('ready', flush=True); time.sleep(120)"],
            cwd=self.path, stdout=subprocess.PIPE,
        )
        try:
            self.assertEqual(child.stdout.readline().strip(), b"ready")
            preview = json.loads(self.cli("sweep"))
            self.assertEqual(preview["resources"][0]["action"], "retained")
        finally:
            child.terminate()
            child.wait(timeout=10)
            child.stdout.close()

    def test_ambiguous_claim_is_never_applied(self):
        self.cli(*self.create)
        self.complete()
        first = self.record()
        self.manifest.write_text(json.dumps([first, dict(first, agent="b")]))
        self.cli("sweep", "--apply")
        self.assertTrue(self.path.exists())

    def test_protected_locations_and_existing_directories_are_rejected(self):
        for location in [self.root, self.root / "nested", self.root.parent / "existing"]:
            location.mkdir(exist_ok=True)
            args = self.create[:]
            args[args.index("--path") + 1] = str(location)
            self.cli(*args, ok=False)
            self.assertTrue(location.exists())
        self.cli(*self.create[:-1], "dev", ok=False)
        self.assertFalse(self.path.exists())

    def test_guard_sweeps_on_success_and_failure_without_claiming_unreleased_work(self):
        self.cli(*self.create)
        self.cli("guard", "--apply", "--", sys.executable, "-c", "pass")
        self.assertTrue(self.path.exists())
        self.complete()
        failed = subprocess.run(
            [sys.executable, lifecycle.__file__, "--run", str(self.run_dir),
             "guard", "--apply", "--", sys.executable, "-c", "raise SystemExit(17)"],
            cwd=self.root, capture_output=True, timeout=60, check=False,
        )
        self.assertEqual(failed.returncode, 17)
        self.assertFalse(self.path.exists())
        outcomes = [json.loads(report.read_text()) for report in self.run_dir.glob("cleanup-*.json")]
        self.assertEqual({report["command_exit"] for report in outcomes}, {0, 17})

    def test_guard_reports_interrupts_without_exposing_arguments(self):
        self.run_dir.mkdir(parents=True)
        self.manifest.write_text("[]")
        with patch("workspace_lifecycle.subprocess.run", side_effect=KeyboardInterrupt):
            with self.assertRaises(KeyboardInterrupt):
                lifecycle.guard(self.root, self.run_dir, ["private-command"], True)
        report = next(self.run_dir.glob("cleanup-*.json")).read_text()
        self.assertNotIn("private-command", report)
        self.assertIsNone(json.loads(report)["command_exit"])

    def test_unavailable_process_inventory_is_not_an_idle_result(self):
        with patch("workspace_lifecycle.subprocess.run", side_effect=OSError("denied")):
            with patch.object(lifecycle, "WINDOWS", True):
                with self.assertRaises(OSError):
                    lifecycle.check_processes(self.path)


if __name__ == "__main__":
    unittest.main()
