#!/usr/bin/env python3
"""Prepare unsigned schema 1 metadata for Windows or a common update."""

import argparse
import hashlib
import json
import os
import re
import tarfile
from pathlib import Path


WINDOWS_ASSETS = {
    "TABLETKA-Setup-x64.exe": "inno",
    "TABLETKA-Portable-x64.zip": "portable",
}
LINUX_ASSET = "TABLETKA-Linux-x86_64.tar.gz"
RELEASE_URL = "https://github.com/Arlechino228/TABLETKA/releases/download"
MANIFEST_LIMIT = 65536


def describe(path, version, platform, package_type):
    with path.open("rb") as package:
        size = os.fstat(package.fileno()).st_size
        digest = hashlib.file_digest(package, "sha256").hexdigest()
    if not 0 < size <= 1024**3:
        raise ValueError(f"{path.name} exceeds the supported package size or is empty")
    return {
        "platform": platform,
        "architecture": "x86_64",
        "type": package_type,
        "size": size,
        "sha256": digest,
        "url": f"{RELEASE_URL}/v{version}/{path.name}",
    }


def linux_entry(source, version, channel):
    with source.open("rb") as manifest:
        data = manifest.read(MANIFEST_LIMIT + 1)
    if len(data) > MANIFEST_LIMIT:
        raise ValueError("Linux manifest exceeds 64 KiB")
    document = json.loads(data)
    if (document.get("schema"), document.get("version"), document.get("channel")) != (1, version, channel):
        raise ValueError("Linux manifest must use schema 1 and match the requested version and channel")
    entry = document["packages"][LINUX_ASSET]
    archive_path = source.with_name(LINUX_ASSET)
    actual = describe(archive_path, version, "linux", "local-desktop")
    if any(entry.get(key) != value for key, value in actual.items()):
        raise ValueError("Linux manifest metadata or archive digest does not match")
    if entry.get("abi") != "manjaro-plasma6-v1" or entry.get("settingsEpoch") != 1:
        raise ValueError("Expected the Manjaro Plasma 6 local Desktop ABI and settings epoch 1")
    with tarfile.open(archive_path, "r:gz") as archive:
        version_file = archive.getmember("TABLETKA/VERSION")
        if not version_file.isfile() or version_file.size > 128:
            raise ValueError("Invalid Linux archive version file")
        with archive.extractfile(version_file) as member:
            if member.read().strip() != version.encode("ascii"):
                raise ValueError("Linux archive and manifest versions differ")
    return {**actual, "abi": entry["abi"], "settingsEpoch": entry["settingsEpoch"]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", required=True, help="Common build version without v")
    parser.add_argument("--windows-dir", type=Path, required=True)
    parser.add_argument("--linux-manifest", type=Path, help="Native Linux manifest beside its archive")
    parser.add_argument("--notes", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    number = r"(?:0|[1-9][0-9]*)"
    version = re.fullmatch(rf"{number}\.{number}\.{number}(?:-(beta|dev|rc)\.{number})?", args.version)
    if not version:
        parser.error("Expected MAJOR.MINOR.PATCH with an optional beta.N, dev.N or rc.N suffix")
    channel = {None: "stable", "beta": "beta", "rc": "beta", "dev": "development"}[version[1]]
    try:
        packages = {
            name: describe(args.windows_dir / name, args.version, "windows", package_type)
            for name, package_type in WINDOWS_ASSETS.items()
        }
        if args.linux_manifest:
            packages[LINUX_ASSET] = linux_entry(args.linux_manifest, args.version, channel)
        document = {"schema": 1, "version": args.version, "channel": channel, "notes": args.notes, "packages": packages}
        encoded = json.dumps(document, ensure_ascii=False, indent=2).encode("utf-8") + b"\n"
        if len(encoded) > MANIFEST_LIMIT:
            raise ValueError("Combined manifest exceeds 64 KiB")
        args.output.write_bytes(encoded)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, tarfile.TarError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
