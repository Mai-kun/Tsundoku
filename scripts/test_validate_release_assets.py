"""Exercise pre-signing validation without executing a package or accessing keys."""

import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from validate_release_assets import validate


PE = b"MZ" + bytes(58) + (64).to_bytes(4, "little") + b"PE\x00\x00\x64\x86"
ELF = b"\x7fELF\x02\x01" + bytes(12) + b"\x3e\x00" + bytes(44)
RUNTIME = ELF[:8] + b"AI\x02" + ELF[11:]
SQUASH = b"hsqs" + bytes(24) + b"\x04\x00" + bytes(10) + (100).to_bytes(8, "little") + bytes(52)


class ReleaseAssetTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        schema = json.loads((Path(__file__).resolve().parents[1] / "docs/openapi.json").read_bytes())
        schema["info"]["version"] = "1.2.3"
        document = json.dumps(schema, ensure_ascii=False).encode()
        (self.root / "openapi.json").write_bytes(document)
        self.image = self.root / "Tsundoku.AppImage"
        self.image.write_bytes(RUNTIME + SQUASH)
        shared = {"openapi.json": document, "ui/data/icudtl.dat": b"icu",
                  "ui/data/flutter_assets/AssetManifest.bin": b"manifest",
                  "ui/data/flutter_assets/assets/images/default.png": b"asset"}
        self.windows = {
            **shared, "Tsundoku.exe": PE, "Tsundoku.pdb": b"symbols", "e_sqlite3.dll": PE,
            "ui/tsundoku_flutter.exe": PE, "ui/flutter_windows.dll": PE, "ui/data/app.so": b"aot",
            "ui/msvcp140.dll": PE, "ui/vcruntime140.dll": PE, "ui/vcruntime140_1.dll": PE,
        }
        self.linux = {
            **shared, "Tsundoku": ELF, "Tsundoku.dbg": b"symbols", "lib/libe_sqlite3.so": ELF,
            "lib/libcodec.so.1.2": ELF, "ui/lib/libplugin.so": ELF,
            "ui/tsundoku_flutter": ELF, "ui/lib/libflutter_linux_gtk.so": ELF, "ui/lib/libapp.so": ELF,
            "install-linux.sh": b"script", "uninstall-linux.sh": b"script",
            "Tsundoku.desktop": b"desktop", "icon.png": b"icon",
        }
        self.package("Windows", self.windows)
        self.package("Linux", self.linux)

    def package(self, platform, files, *, mode=0o755):
        path = self.root / f"Tsundoku-{platform}-x64.zip"
        with zipfile.ZipFile(path, "w") as archive:
            for name, content in files.items():
                entry = zipfile.ZipInfo(name)
                entry.external_attr = mode << 16
                archive.writestr(entry, content)
        return path

    def test_complete_portable_packages_and_appimage(self):
        validate(self.root, "1.2.3")

    def test_missing_flutter_assets_or_empty_manifest(self):
        for platform, files in (("Windows", self.windows), ("Linux", self.linux)):
            without_assets = {k: v for k, v in files.items() if not k.startswith("ui/data/flutter_assets/")}
            for package in (without_assets, {**files, "ui/data/flutter_assets/AssetManifest.bin": b""}):
                with self.subTest(platform=platform, files=len(package)):
                    self.package(platform, package)
                    with self.assertRaisesRegex(ValueError, "AssetManifest"):
                        validate(self.root, "1.2.3")
            self.package(platform, files)

    def test_linux_non_library_suffixes(self):
        for name in ("lib/file.source", "ui/lib/foo.so.txt", "lib/foo.so/data"):
            with self.subTest(name=name):
                self.package("Linux", {**self.linux, name: b"bad"})
                with self.assertRaisesRegex(ValueError, "unexpected file"):
                    validate(self.root, "1.2.3")

    def test_mislabelled_and_incomplete_packages(self):
        for files in (self.linux, {**self.windows, "Tsundoku.exe": ELF},
                      {**self.windows, "ui/tsundoku_flutter.exe": PE[:-2] + b"\x64\xaa"},
                      {**self.windows, "ui/data/app.so": b""}):
            self.package("Windows", files)
            with self.assertRaises(ValueError):
                validate(self.root, "1.2.3")
        self.package("Windows", self.windows)
        del self.linux["lib/libe_sqlite3.so"]
        self.package("Linux", self.linux)
        with self.assertRaisesRegex(ValueError, "libe_sqlite3"):
            validate(self.root, "1.2.3")

    def test_unsafe_duplicate_or_private_entries(self):
        for name in ("../outside", "TSUNDOKU.EXE", "data/tracker.db", "ui/connections.json",
                     "ui/data/flutter_assets/.secret.key", "settings.jsonc", "extra.exe"):
            with self.subTest(name=name):
                self.package("Windows", {**self.windows, name: b"bad"})
                with self.assertRaises(ValueError):
                    validate(self.root, "1.2.3")

    def test_rejects_paths_and_directory_payloads_incompatible_with_installer(self):
        for suffix in ("CON.png", "aUx.txt", "conout$/item", "COM0", "lpt².bin", "a?b", "a\x85b",
                       "x" * 256, "\U0001f600" * 128, ("x" * 250 + "/") * 4 + "x", "directory/"):
            with self.subTest(suffix=suffix):
                name = "ui/data/flutter_assets/" + suffix
                self.package("Windows", {**self.windows, name: b"bad"})
                with self.assertRaisesRegex(ValueError, "unsafe entry"):
                    validate(self.root, "1.2.3")

    def test_missing_execute_permission_and_links(self):
        for mode in (0o644, 0o120777):
            self.package("Linux", self.linux, mode=mode)
            with self.assertRaises(ValueError):
                validate(self.root, "1.2.3")

    def test_wrong_version_and_different_embedded_schema(self):
        with self.assertRaisesRegex(ValueError, "version"):
            validate(self.root, "1.2.4")
        self.package("Linux", {**self.linux, "openapi.json": b"{}"})
        with self.assertRaisesRegex(ValueError, "OpenAPI"):
            validate(self.root, "1.2.3")

    def test_corrupt_zip_payload(self):
        path = self.package("Windows", self.windows)
        path.write_bytes(path.read_bytes().replace(b"symbols", b"altered"))
        with self.assertRaisesRegex(ValueError, "Damaged"):
            validate(self.root, "1.2.3")

    def test_wrong_or_truncated_appimage(self):
        for image in (PE, ELF + SQUASH, RUNTIME, RUNTIME + SQUASH[:-1]):
            self.image.write_bytes(image)
            with self.assertRaisesRegex(ValueError, "AppImage"):
                validate(self.root, "1.2.3")
