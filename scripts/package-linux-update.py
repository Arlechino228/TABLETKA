#!/usr/bin/env python3
"""Build a Linux updater archive and its unsigned manifest from a configured Release build."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
import tarfile
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--notes", default="")
    args = parser.parse_args()
    binary = args.build / "dynamic-island"
    with binary.open("rb") as executable:
        header = executable.read(20)
    if header[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", header, 18)[0] != 62:
        parser.error("Expected a Linux x86_64 executable")
    config = (args.build / "updateproduct.h").read_text()
    version = subprocess.check_output([binary.resolve(), "--version"], text=True).strip()
    if not re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-(beta|dev)\.(0|[1-9][0-9]*))?", version):
        parser.error("Invalid build version")
    abi = re.search(r'^#define TABLETKA_UPDATE_ABI "([A-Za-z0-9_-]+)"$', config, re.M).group(1)
    epoch = int(re.search(r'^#define TABLETKA_SETTINGS_EPOCH (\d+)$', config, re.M).group(1))
    args.output.mkdir(parents=True, exist_ok=True)
    name = "TABLETKA-Linux-x86_64.tar.gz"
    archive = args.output / name
    with tempfile.TemporaryDirectory() as tmp:
        version_file = Path(tmp) / "VERSION"
        version_file.write_text(version + "\n")
        with tarfile.open(archive, "w:gz") as payload:
            payload.add(binary, "TABLETKA/dynamic-island", recursive=False)
            payload.add(Path(__file__).resolve().parents[1] / "LICENSE", "TABLETKA/LICENSE", recursive=False)
            payload.add(version_file, "TABLETKA/VERSION", recursive=False)
    with archive.open("rb") as payload:
        digest = hashlib.file_digest(payload, "sha256").hexdigest()
    channel = "beta" if "-beta." in version else "development" if "-dev." in version else "stable"
    manifest = {
        "schema": 1, "version": version, "channel": channel, "notes": args.notes,
        "packages": {name: {
            "platform": "linux", "architecture": "x86_64", "type": "local-desktop",
            "abi": abi, "settingsEpoch": epoch,
            "size": archive.stat().st_size, "sha256": digest,
            "url": f"https://github.com/Arlechino228/TABLETKA/releases/download/v{version}/{name}",
        }},
    }
    encoded = json.dumps(manifest, ensure_ascii=False).encode()
    if len(encoded) > 65536:
        parser.error("The manifest exceeds the updater's 64 KiB limit")
    (args.output / "TABLETKA-update.json").write_bytes(encoded)


if __name__ == "__main__":
    main()
