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
RSA = "RSA -pkeyopt rsa_keygen_bits:3072"


def workflow_script(name):
    workflow = WORKFLOW.read_text(encoding="utf-8")
    step = workflow.split(f"      - name: {name}\n", 1)[1].split("\n      - ", 1)[0]
    return textwrap.dedent(step.split("        run: |\n", 1)[1])


class TransferTests(unittest.TestCase):
    def run_step(self, name, **env):
        return subprocess.run(
            [BASH, "-c", BASH_PATH + workflow_script(name)],
            cwd=self.root, capture_output=True, text=True, env=dict(os.environ, **env),
        )

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        assets = self.root / "release-assets"
        assets.mkdir()
        portable = self.root / "dist/Tsundoku-Portable"
        portable.mkdir(parents=True)
        self.files = []
        for path in (self.root / PACKAGES[0], self.root / PACKAGES[1],
                     self.root / "dist/Tsundoku.AppImage", portable / "openapi.json"):
            path.write_bytes(path.name.encode() + b"\x00\r\n")
            destination = assets / path.name
            shutil.copyfile(path, destination)
            self.files.append(destination)
        self.receipts = []
        for rid in ("linux-x64", "win-x64"):
            result = self.run_step("Record package checksums", RID=rid)
            self.assertEqual(result.returncode, 0, result.stderr)
            target = self.root / "build-receipts" / ("checksums-" + rid)
            target.mkdir(parents=True)
            self.receipts.append((self.root / "build.sha256").rename(target / "build.sha256"))

    def test_exact_transfers_only(self):
        # The Windows producer must match GNU sha256sum on the Linux release host.
        windows = self.files[1]
        digest = hashlib.sha256(windows.read_bytes()).hexdigest()
        self.assertEqual(self.receipts[1].read_bytes(), f"{digest} *{windows.name}\n".encode())
        step = "Check downloaded package checksums"
        result = self.run_step(step)
        self.assertEqual(result.returncode, 0, result.stderr)
        for path in self.files + self.receipts:
            with self.subTest(path=path):
                original = path.read_bytes()
                path.write_bytes(original + b"changed")
                self.assertNotEqual(self.run_step(step).returncode, 0)
                path.unlink()
                self.assertNotEqual(self.run_step(step).returncode, 0)
                path.write_bytes(original)
        self.receipts[0].write_bytes(self.receipts[1].read_bytes())
        self.assertNotEqual(self.run_step(step).returncode, 0)
        self.assertNotEqual(self.run_step("Record package checksums", RID="other").returncode, 0)


class PublicationTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in PACKAGES + SIGNATURES + ["openapi.json", "unrelated.zip.sig"]:
            (self.root / name).write_bytes(b"fixture")

    def sign(self, algorithm, repository="Example/Tsundoku"):
        (self.root / "result").unlink(missing_ok=True)
        script = workflow_script("Sign release packages when a release key is provisioned")
        # Only disposable keys generated inside this test shell enter the signing step.
        setup = 'set -eu\n' + BASH_PATH
        if algorithm:
            setup += ('SIGNING_KEY="$(openssl genpkey -algorithm ' + algorithm + ')"\n'
                      'printf "%s\\n" "$SIGNING_KEY" | openssl pkey -pubout -out fixture.pub\n')
        result = subprocess.run(
            [BASH, "-c", setup + script], cwd=self.root, capture_output=True, text=True,
            env=dict(os.environ, SIGNING_KEY="", TMPDIR=".", GITHUB_OUTPUT="result",
                     RELEASE_TAG="v1.2.3", GITHUB_REPOSITORY=repository,
                     GITHUB_WORKSPACE=WORKFLOW.parents[2].as_posix()),
        )
        if algorithm:
            self.assertTrue((self.root / "fixture.pub").is_file(), result.stderr)
        return result

    def outputs(self):
        return dict(line.split("=", 1) for line in (self.root / "result").read_text().splitlines())

    def test_asset_validation_precedes_signing(self):
        workflow = WORKFLOW.read_text(encoding="utf-8")
        validation = workflow.index('run: python3 scripts/validate_release_assets.py release-assets "$VERSION"')
        transfer = workflow.index("- name: Check downloaded package checksums")
        self.assertLess(workflow.index("path: release-assets"), transfer)
        self.assertLess(workflow.index("path: build-receipts"), transfer)
        self.assertLess(transfer, validation)
        self.assertLess(validation, workflow.index("SIGNING_KEY:"))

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
        result = self.sign(RSA)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.outputs()["signed"], "true")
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
        self.assertEqual(self.outputs()["signed"], "false")

    def test_production_requires_the_embedded_identity(self):
        for algorithm in ("", RSA):
            with self.subTest(algorithm=algorithm):
                result = self.sign(algorithm, "Mai-kun/Tsundoku")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("production signing identity", result.stdout)
                self.assertFalse((self.root / "result").exists())

    def publish(self, signed, *, existing="", failure=0):
        script = workflow_script("Create release with all validated assets")
        result = subprocess.run(
            [BASH, "-c", BASH_PATH + 'git() { echo "$EXISTING"; }\n'
             'gh() { printf "%s\\n" "$@" > arguments; return "$FAILURE"; }\n' + script],
            cwd=self.root, capture_output=True, text=True,
            env=dict(os.environ, SIGNED=signed, EXISTING=existing, FAILURE=str(failure),
                     EXPECTED_CHECKSUM=self.outputs().get("checksum", ""),
                     RELEASE_TAG="v1.2.3", GITHUB_SHA="abc123", RUNNER_TEMP="."),
        )
        args = self.root / "arguments"
        if args.exists():
            self.assertEqual(result.returncode, failure, result.stderr)
            arguments = args.read_text().splitlines()
            args.unlink()
            return arguments
        self.assertNotEqual(result.returncode, 0)
        return []

    def test_only_complete_asset_sets_are_submitted(self):
        for signed, signatures in [("true", SIGNATURES), ("false", [])]:
            with self.subTest(signed=signed):
                result = self.sign(RSA if signatures else "")
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(self.publish(signed), [
                    "release", "create", "v1.2.3", "--target", "abc123",
                    "--title", "Tsundoku v1.2.3", "--notes-file", "./tsundoku-release-notes.md",
                    *PACKAGES, *signatures, "openapi.json",
                ])

    def test_asset_changes_after_signing_never_reach_github(self):
        for signed, signatures in [("true", SIGNATURES), ("false", [])]:
            result = self.sign(RSA if signatures else "")
            self.assertEqual(result.returncode, 0, result.stderr)
            for name in PACKAGES + signatures + ["openapi.json"]:
                with self.subTest(signed=signed, asset=name):
                    path = self.root / name
                    original = path.read_bytes()
                    path.write_bytes(b"modified")
                    self.assertFalse(self.publish(signed))
                    path.write_bytes(original)

    def test_incomplete_or_existing_release_never_reaches_github(self):
        self.assertEqual(self.sign(RSA).returncode, 0)
        self.assertFalse(self.publish("true", existing="v1.2.3"))
        self.assertFalse(self.publish(""))
        (self.root / SIGNATURES[0]).unlink()
        self.assertFalse(self.publish("true"))
        self.assertEqual(self.sign("").returncode, 0)
        (self.root / "openapi.json").write_bytes(b"")
        self.assertFalse(self.publish("false"))

    def test_failed_upload_fails_the_job(self):
        self.assertEqual(self.sign(RSA).returncode, 0)
        self.assertTrue(self.publish("true", failure=17))
