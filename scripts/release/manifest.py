#!/usr/bin/env python3
"""Prepare unsigned schema 1 metadata for Windows or a common update."""

import hashlib
import json
import os
import tarfile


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


def build_manifest(version, channel, notes, linux_dir, windows_dir):
    packages = {}
    if linux_dir:
        packages[LINUX_ASSET] = linux_entry(linux_dir / "TABLETKA-update.json", version, channel)
    if windows_dir:
        for name, kind in WINDOWS_ASSETS.items():
            packages[name] = describe(windows_dir / name, version, "windows", kind)
    document = {"schema": 1, "version": version, "channel": channel, "notes": notes, "packages": packages}
    encoded = json.dumps(document, ensure_ascii=False, indent=2).encode("utf-8") + b"\n"
    if not packages or len(encoded) > MANIFEST_LIMIT:
        raise ValueError("Missing packages or manifest exceeds 64 KiB")
    return encoded
