"""Run the workflow publication step with a local stand-in for GitHub."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import textwrap
import unittest


WORKFLOW = Path(__file__).resolve().parents[1] / ".github/workflows/release.yml"
BASH = (Path(shutil.which("git")).parents[1] / "bin/bash.exe"
        if os.name == "nt" else "bash")
PACKAGES = ["Tsundoku-Linux-x64.zip", "Tsundoku-Windows-x64.zip", "Tsundoku.AppImage"]
SIGNATURES = [name + ".sig" for name in PACKAGES]


class PublicationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in PACKAGES + SIGNATURES + ["openapi.json", "unrelated.zip.sig"]:
            (self.root / name).write_bytes(b"fixture")

    def publish(self, signed, *, existing="", failure=0):
        step = WORKFLOW.read_text(encoding="utf-8").split(
            "- name: Create release with all validated assets\n", 1)[1]
        script = textwrap.dedent(step.split("run: |\n", 1)[1])
        result = subprocess.run(
            [BASH, "-c", 'git() { echo "$EXISTING"; }\n'
             'gh() { printf "%s\\n" "$@" > arguments; return "$FAILURE"; }\n' + script],
            cwd=self.root, capture_output=True, text=True,
            env=dict(os.environ, SIGNED=signed, EXISTING=existing, FAILURE=str(failure),
                     RELEASE_TAG="v1.2.3", GITHUB_SHA="abc123", RUNNER_TEMP="."),
        )
        args = self.root / "arguments"
        if args.exists():
            self.assertEqual(result.returncode, failure, result.stderr)
            return args.read_text().splitlines()
        self.assertNotEqual(result.returncode, 0)
        return []

    def test_only_complete_asset_sets_are_submitted(self):
        for signed, signatures in [("true", SIGNATURES), ("false", [])]:
            with self.subTest(signed=signed):
                self.assertEqual(self.publish(signed), [
                    "release", "create", "v1.2.3", "--target", "abc123",
                    "--title", "Tsundoku v1.2.3", "--notes-file", "./tsundoku-release-notes.md",
                    *PACKAGES, *signatures, "openapi.json",
                ])

    def test_incomplete_or_existing_release_never_reaches_github(self):
        self.assertFalse(self.publish("true", existing="v1.2.3"))
        self.assertFalse(self.publish(""))
        (self.root / SIGNATURES[0]).unlink()
        self.assertFalse(self.publish("true"))
        (self.root / "openapi.json").write_bytes(b"")
        self.assertFalse(self.publish("false"))

    def test_failed_upload_fails_the_job(self):
        self.assertTrue(self.publish("true", failure=17))
