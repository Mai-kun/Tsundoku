"""Run the workflow publication step with a local stand-in for GitHub."""

import hashlib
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
BASH_PATH = 'export PATH="/mingw64/bin:/usr/bin:$PATH"\n' if os.name == "nt" else ""
PACKAGES = ["Tsundoku-Linux-x64.zip", "Tsundoku-Windows-x64.zip", "Tsundoku.AppImage"]
SIGNATURES = [name + ".sig" for name in PACKAGES]


class PublicationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in PACKAGES + SIGNATURES + ["openapi.json", "unrelated.zip.sig"]:
            (self.root / name).write_bytes(b"fixture")

    def sign(self, algorithm):
        step = WORKFLOW.read_text(encoding="utf-8").split(
            "- name: Sign release packages when a release key is provisioned\n", 1)[1]
        script = textwrap.dedent(step.split("run: |\n", 1)[1].split(
            "\n      - name: Create release with all validated assets", 1)[0])
        # Only disposable keys generated inside this test shell enter the signing step.
        setup = 'set -eu\n' + BASH_PATH
        if algorithm:
            setup += ('SIGNING_KEY="$(openssl genpkey -algorithm ' + algorithm + ')"\n'
                      'printf "%s\\n" "$SIGNING_KEY" | openssl pkey -pubout -out fixture.pub\n')
        result = subprocess.run(
            [BASH, "-c", setup + script], cwd=self.root, capture_output=True, text=True,
            env=dict(os.environ, SIGNING_KEY="", TMPDIR=".", GITHUB_OUTPUT="result",
                     RELEASE_TAG="v1.2.3", GITHUB_REPOSITORY="Example/Tsundoku"),
        )
        if algorithm:
            self.assertTrue((self.root / "fixture.pub").is_file(), result.stderr)
        return result

    def test_incompatible_keys_are_rejected(self):
        for algorithm in (
            "RSA -pkeyopt rsa_keygen_bits:2048",
            "EC -pkeyopt ec_paramgen_curve:P-256",
            "RSA-PSS -pkeyopt rsa_keygen_bits:3072",
        ):
            with self.subTest(algorithm=algorithm):
                (self.root / "fixture.pub").unlink(missing_ok=True)
                result = self.sign(algorithm)
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse((self.root / "result").exists())

    def test_signing_covers_every_package(self):
        result = self.sign("RSA -pkeyopt rsa_keygen_bits:3072")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "result").read_text(), "signed=true\n")
        for name in PACKAGES:
            digest = hashlib.sha256((self.root / name).read_bytes()).hexdigest()
            message = f"tsundoku-release-v1\nexample/tsundoku\nv1.2.3\n{name}\n{digest}\n"
            subprocess.run(
                [BASH, "-c", BASH_PATH + 'openssl dgst -sha256 -verify fixture.pub -signature "$1"',
                 "verify", name + ".sig"],
                cwd=self.root, input=message.encode(), capture_output=True, check=True,
            )

    def test_missing_key_still_reports_unsigned(self):
        result = self.sign("")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.root / "result").read_text(), "signed=false\n")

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
