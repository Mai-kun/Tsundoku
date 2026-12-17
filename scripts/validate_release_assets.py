"""Check downloaded desktop packages before signing or publishing them."""

import argparse
import json
import mmap
from pathlib import Path
import re
import stat
import zipfile


WINDOWS = (
    "Tsundoku.exe", "ui/tsundoku_flutter.exe", "e_sqlite3.dll", "ui/flutter_windows.dll",
    "ui/msvcp140.dll", "ui/vcruntime140.dll", "ui/vcruntime140_1.dll",
)
LINUX = (
    "Tsundoku", "ui/tsundoku_flutter", "lib/libe_sqlite3.so", "ui/lib/libflutter_linux_gtk.so",
    "ui/lib/libapp.so",
)
INSTALLERS = ("install-linux.sh", "uninstall-linux.sh")
PRIVATE = {"settings.jsonc", "settings.schema.json", "storage.json", "connections.json", ".portable", ".env",
           "server-instance.json", "shared_preferences.json"}


def asset(directory, name):
    path = directory / name
    # Match the updater's 2 GiB download budget.
    if path.is_symlink() or not path.is_file() or not 0 < path.stat().st_size <= 2**31:
        raise ValueError(f"Missing, linked or incorrectly sized asset: {name}")
    return path


def elf_x64(header):
    return header.startswith(b"\x7fELF\x02\x01") and header[18:20] == b"\x3e\x00"


def pe_x64(stream):
    header = stream.read(64)
    if len(header) != 64 or not header.startswith(b"MZ"):
        return False
    stream.seek(int.from_bytes(header[60:64], "little"))
    return stream.read(6) == b"PE\x00\x00\x64\x86"


def check_appimage(path):
    # Inspect the Type 2 runtime and appended SquashFS without executing downloaded code.
    with path.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as image:
        if not elf_x64(image[:64]) or image[8:11] != b"AI\x02":
            raise ValueError("Expected an x64 Type 2 AppImage")
        offset = image.find(b"hsqs")
        while offset >= 0:
            # The runtime itself can contain the magic constant.
            used = int.from_bytes(image[offset + 40:offset + 48], "little")
            if image[offset + 28:offset + 30] == b"\x04\x00" and 96 < used <= len(image) - offset:
                return
            offset = image.find(b"hsqs", offset + 4)
        raise ValueError("Missing or truncated AppImage filesystem")


def unsafe_path(name, parts):
    # BackupArchive.ValidateName counts UTF-16 code units on both desktop platforms.
    if len(name.encode("utf-16-le")) > 2 * 1024 or re.search(r'[\x00-\x1f\x7f-\x9f\\:*?"<>|]', name):
        return True
    for part in parts:
        if not part or len(part.encode("utf-16-le")) > 2 * 255 or part.endswith((".", " ")):
            return True
        stem = part.partition(".")[0].upper()
        if stem in {"CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"} or re.fullmatch(
                r"(?:COM|LPT)[0-9¹²³]", stem):
            return True
    return False


def check_entries(archive):
    # Keep within UpdatePayloadApplier extraction limits and reject profile data.
    entries = archive.infolist()
    if len(entries) > 20_000 or sum(item.file_size for item in entries) > 8 * 2**30:
        raise ValueError("Update extraction budget exceeded")
    seen = set()
    for item in entries:
        name = item.orig_filename.removesuffix("/")
        parts = name.split("/")
        kind = stat.S_IFMT(item.external_attr >> 16)
        if (kind not in (0, stat.S_IFDIR if item.is_dir() else stat.S_IFREG)
                or item.external_attr & stat.FILE_ATTRIBUTE_REPARSE_POINT
                or (item.is_dir() and item.file_size != 0)
                or name.casefold() in seen or unsafe_path(name, parts)):
            raise ValueError(f"Duplicate or unsafe entry: {name!r}")
        seen.add(name.casefold())
        leaf = parts[-1].casefold()
        if (parts[0].casefold() in {"data", "data-dev", "databases", ".tsundoku-package-update"}
                or leaf in PRIVATE or leaf.endswith((".db", ".db-wal", ".db-shm", ".sqlite", ".sqlite3",
                                                    ".key", ".pem", ".pfx", ".jks", ".log", ".tmp"))):
            raise ValueError(f"Local data in package: {name!r}")
    damaged = archive.testzip()
    if damaged:
        raise ValueError(f"Damaged ZIP entry: {damaged}")


def check_portable(path, schema, windows):
    binaries = WINDOWS if windows else LINUX
    extra = ("ui/data/app.so",) if windows else (*INSTALLERS, "icon.png", "Tsundoku.desktop")
    required = {*binaries, *extra, "ui/data/icudtl.dat", "ui/data/flutter_assets/AssetManifest.bin",
                "openapi.json"}
    with zipfile.ZipFile(path) as archive:
        check_entries(archive)
        names = set(archive.namelist())
        for name in required:
            if name not in names or not archive.getinfo(name).file_size:
                raise ValueError(f"{path.name} missing required file: {name}")
        # build.sh intentionally includes optional native symbols and plugin libraries.
        optional = {"Resources/genres-dictionary.json", "Tsundoku.pdb" if windows else "Tsundoku.dbg"}
        for name in names - required - optional:
            if name.endswith("/") or name.startswith("ui/data/flutter_assets/"):
                continue
            if windows and name.lower().endswith(".dll") and name.rpartition("/")[0] in ("", "ui"):
                continue
            if not windows and re.fullmatch(r"(?:ui/)?lib/[^/]+\.so(?:\.[0-9]+)*", name):
                continue
            raise ValueError(f"{path.name} unexpected file: {name!r}")
        for name in binaries:
            with archive.open(name) as stream:
                valid = pe_x64(stream) if windows else elf_x64(stream.read(64))
            if not valid:
                raise ValueError(f"{path.name} wrong platform or architecture: {name}")
        if not windows:
            for name in ("Tsundoku", "ui/tsundoku_flutter", *INSTALLERS):
                if not (archive.getinfo(name).external_attr >> 16) & stat.S_IXUSR:
                    raise ValueError(f"Missing execute permission: {name}")
        if json.loads(archive.read("openapi.json")) != schema:
            raise ValueError(f"{path.name} contains a different OpenAPI document")


def validate(directory, version):
    schema = json.loads((Path(__file__).resolve().parents[1] / "docs/openapi.json").read_bytes())
    schema["info"]["version"] = version
    if json.loads(asset(directory, "openapi.json").read_bytes()) != schema:
        raise ValueError("Release OpenAPI document or version does not match the build")
    check_portable(asset(directory, "Tsundoku-Windows-x64.zip"), schema, windows=True)
    check_portable(asset(directory, "Tsundoku-Linux-x64.zip"), schema, windows=False)
    check_appimage(asset(directory, "Tsundoku.AppImage"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("version")
    args = parser.parse_args()
    validate(args.directory, args.version)
