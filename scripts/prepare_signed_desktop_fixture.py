"""Creates disposable signed update fixtures. Keep them out of source and package roots."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

REPOSITORY = "phase33-fixture/tsundoku"
NAMES = ("Tsundoku.AppImage", "Tsundoku-Windows-x64.zip", "Tsundoku-Linux-x64.zip")

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("artifact", type=Path)
parser.add_argument("destination", type=Path)
parser.add_argument("--asset-name", required=True, choices=NAMES)
parser.add_argument("--tag", required=True)
parser.add_argument("--openssl", default="openssl")
parser.add_argument("--variant", choices=("valid", "modified", "corrupt-signature", "wrong-tag", "wrong-asset"), default="valid")
args = parser.parse_args()
artifact = args.artifact.resolve(strict=True)
root = args.destination.resolve()
if any(part.casefold() == "databases" for path in (artifact, root) for part in path.parts):
    parser.error("Use disposable fixture paths outside Databases.")
if not re.fullmatch(r"v\d+\.\d+\.\d+", args.tag):
    parser.error("Supply a release tag in vX.Y.Z form.")
root.mkdir(parents=True, exist_ok=False)
asset = root / args.asset_name
shutil.copyfile(artifact, asset)
with asset.open("rb") as payload:
    digest = hashlib.file_digest(payload, "sha256").hexdigest()
sign_tag = "v999.999.999" if args.variant == "wrong-tag" else args.tag
sign_name = "Different-asset.zip" if args.variant == "wrong-asset" else args.asset_name
message = f"tsundoku-release-v1\n{REPOSITORY}\n{sign_tag}\n{sign_name}\n{digest}\n".encode()
signature = asset.with_name(asset.name + ".sig")
with tempfile.TemporaryDirectory(prefix="tsundoku-synthetic-signer-") as directory:
    private = Path(directory) / "key.pem"
    subprocess.run([args.openssl, "genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:3072",
                    "-out", str(private)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.run([args.openssl, "pkey", "-in", str(private), "-pubout", "-out", str(root / "trusted.pem")], check=True)
    subprocess.run([args.openssl, "dgst", "-sha256", "-sign", str(private), "-out", str(signature)],
                   check=True, input=message)
subprocess.run([args.openssl, "dgst", "-sha256", "-verify", str(root / "trusted.pem"),
                "-signature", str(signature)], check=True, input=message)
if args.variant == "modified":
    with asset.open("ab") as modified:
        modified.write(b"changed after fixture signing")
elif args.variant == "corrupt-signature":
    value = bytearray(signature.read_bytes())
    value[-1] ^= 1
    signature.write_bytes(value)
download = f"https://github.com/{REPOSITORY}/releases/download/{args.tag}"
(root / "release.json").write_text(json.dumps({
    "tag_name": args.tag, "name": args.tag,
    "html_url": f"https://github.com/{REPOSITORY}/releases/tag/{args.tag}",
    "assets": [{"name": file.name, "browser_download_url": f"{download}/{file.name}",
                "size": file.stat().st_size} for file in (asset, signature)],
}), encoding="utf-8")
(root / "fixture-signing.json").write_text(json.dumps({
    "tag": args.tag, "signedTag": sign_tag, "signedAsset": sign_name, "variant": args.variant,
    "assetSha256BeforeMutation": digest,
}), encoding="utf-8")
print("Set TSUNDOKU_PHASE33_FIXTURE_ROOT to", root)
print("Set TSUNDOKU_UPDATE_PUBLIC_KEY_FILE to", root / "trusted.pem")
print("Set TSUNDOKU_GITHUB_REPO to", REPOSITORY)