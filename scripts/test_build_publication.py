"""Run the build entry point with disposable compiler and AppImage outputs."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


BASH = (Path(os.environ.get("ProgramFiles", "C:/Program Files")) / "Git/bin/bash.exe"
        if os.name == "nt" else shutil.which("bash"))

# Source the real script so test doubles apply only in this test shell.
HARNESS = r"""
flutter() { :; }
dotnet() {
  local op=$1
  while [[ $# -gt 0 && $1 != -o ]]; do shift; done
  if [[ $op == publish ]]; then
    mkdir -p "$2/data"
    echo unshipped > "$2/data/tracker.db"
    echo unshipped > "$2/settings.jsonc"
  fi
  if [[ $op == build ]]; then
    if [[ $# -gt 0 ]]; then
      mkdir -p "$2"
      echo current > "$2/Tsundoku.dll"
    fi
  elif [[ $TARGET == linux ]]; then
    echo new > "$2/Tsundoku"
    echo sqlite > "$2/libe_sqlite3.so"
  else
    echo new > "$2/Tsundoku.exe"
    echo sqlite > "$2/e_sqlite3.dll"
  fi
}
dart() {
  if [[ $2 == scripts/export_openapi.dart ]]; then
    cat "$3" > "$4"
  fi
}
appstreamcli() { :; }
sha256sum() { cat >/dev/null; }
curl() {
  while [[ $1 != -o ]]; do shift; done
  cat > "$2" <<'TOOL'
#!/usr/bin/env bash
set -eu
cat "$5/bin/Tsundoku" "$5/openapi.json" "$5/ui/lib/libapp.so" > "$6"
[[ $FAIL != image ]] || exit 23
[[ $FAIL != empty ]] || : > "$6"
test ! -e "$5/bin/obsolete.so"
test ! -e "$5/ui/connections.json"
TOOL
}
cp() {
  if [[ $FAIL == copy && $* == *install-linux.sh* ]]; then return 42; fi
  command cp "$@"
}
mv() {
  if [[ $FAIL == promote && ${!#} == */dist/Tsundoku-Portable/ui/data && ! -e injected ]]; then
    touch injected
    return 42
  fi
  if [[ $FAIL == final && ${!#} == */dist/Tsundoku.AppImage && ! -e injected ]]; then
    touch injected
    return 42
  fi
  command mv "$@"
}
source ./build.sh "$@"
"""


class BuildPublicationTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="tsundoku build ")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.portable = self.root / "dist/Tsundoku-Portable"
        shutil.copyfile(Path(__file__).resolve().parents[1] / "build.sh", self.root / "build.sh")
        (self.root / "fixture.sh").write_bytes(HARNESS.encode())
        self.write("VERSION", "1.0.0")
        for path in ("install-linux.sh", "uninstall-linux.sh", "tsundoku-flutter/web/icons/default.png"):
            self.write(path)
        # A stale RID-specific build must never supply the schema.
        for rid in ("", "win-x64/", "linux-x64/"):
            self.write(f"MediaTracker.Server/bin/Release/net10.0/{rid}Tsundoku.dll", "stale")
        for target, files in (
            ("windows/x64/runner/Release", ("tsundoku_flutter.exe", "data/app.so", "flutter_windows.dll",
                                            "msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll")),
            ("linux/x64/release/bundle", ("tsundoku_flutter", "lib/libapp.so", "lib/libflutter_linux_gtk.so")),
        ):
            for name in (*files, "data/icudtl.dat", "settings.jsonc", "connections.json"):
                self.write(f"tsundoku-flutter/build/{target}/{name}")
        for path in ("Tsundoku", "Tsundoku.exe", "openapi.json", "lib/obsolete.so", "ui/data/old",
                     "ui/tsundoku_flutter.exe", "ui/tsundoku_flutter", "e_sqlite3.dll", "install-linux.sh"):
            self.write(self.portable / path, "old")
        self.profiles = ("ui/connections.json", "ui/settings.jsonc", "ui/settings.schema.json",
                         "settings.jsonc", "storage.json", "data/tracker.db", "custom.txt")
        for path in self.profiles:
            self.write(self.portable / path, "synthetic")
        self.write("dist/Tsundoku.AppImage", "previous image")

    def write(self, name, content="fresh"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content.encode())

    def build(self, target, failure="", *extra):
        result = subprocess.run(
            [BASH, "fixture.sh", "--target", target, *extra], cwd=self.root, timeout=60,
            env=dict(os.environ, FAIL=failure), text=True, capture_output=True, encoding="utf-8", errors="replace",
        )
        self.assertEqual(result.returncode == 0, not failure, result.stdout + result.stderr)

    def contents(self):
        return {p.relative_to(self.root): p.read_bytes() for p in (self.root / "dist").rglob("*") if p.is_file()}

    def test_failed_build_preserves_previous_outputs(self):
        before = self.contents()
        for target, failure in (("linux", "copy"), ("linux", "image"), ("linux", "empty"),
                                ("linux", "final"), ("windows", "promote")):
            with self.subTest(target=target, failure=failure):
                self.build(target, failure)
                self.assertEqual(self.contents(), before)
                self.assertFalse(list((self.root / "dist").glob(".tsundoku-*")))
                if failure in ("final", "promote"):
                    self.assertTrue((self.root / "injected").exists())
                    (self.root / "injected").unlink()

    def test_successful_build_replaces_only_shipped_paths(self):
        for target, exe in (("linux", "Tsundoku"), ("windows", "Tsundoku.exe")):
            with self.subTest(target=target):
                self.build(target)
                self.assertEqual((self.portable / exe).read_text().strip(), "new")
                self.assertEqual((self.portable / "openapi.json").read_text().strip(), "current")
                self.assertFalse((self.portable / "ui/data/old").exists())
                for path in self.profiles:
                    self.assertEqual((self.portable / path).read_text(), "synthetic")
                self.assertEqual((self.root / "dist/Tsundoku.AppImage").read_text(), "new\ncurrent\nfresh")

    def test_audit_destination_is_independent(self):
        before = self.contents()
        self.build("linux", "", "--dist-dir=run evidence/dist")
        self.assertEqual(self.contents(), before)
        output = self.root / "run evidence/dist"
        self.assertEqual((output / "Tsundoku.AppImage").read_text(), "new\ncurrent\nfresh")
        for path in self.profiles:
            self.assertFalse((output / "Tsundoku-Portable" / path).exists())

    def test_conflicting_output_directory_is_never_replaced(self):
        image = self.root / "dist/Tsundoku.AppImage"
        image.unlink()
        self.write(image / "custom.txt", "unowned")
        before = self.contents()
        self.build("linux", "conflict")
        self.assertEqual(self.contents(), before)

    def test_interrupted_build_is_never_overwritten(self):
        self.write("dist/.tsundoku-build/previous/Tsundoku.AppImage", "previous")
        before = self.contents()
        self.build("linux", "locked")
        self.assertEqual(self.contents(), before)
