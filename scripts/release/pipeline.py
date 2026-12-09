#!/usr/bin/env python3
"""Validate build artifacts and assemble or verify a TABLETKA release."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import tempfile
import zipfile

from manifest import build_manifest, LINUX_ASSET, WINDOWS_ASSETS

MANIFEST = "TABLETKA-update.json"
SIGNATURE = "TABLETKA-update.sig"


def digest(path):
    if path.is_symlink() or not stat.S_ISREG(path.stat().st_mode) or not 0 < path.stat().st_size <= 1024**3:
        raise ValueError(f"Invalid release file: {path.name}")
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def names(platform, version):
    if platform == "linux":
        return [LINUX_ASSET, f"TABLETKA-Linux-x86_64-Desktop-{version}.tar.gz", MANIFEST]
    return list(WINDOWS_ASSETS)


def expected(platform, args, folder):
    if args.platform not in (platform, "both") or not re.fullmatch(r"[a-f0-9]{40}", args.source):
        raise ValueError("Invalid source or platform")
    return {
        "platform": platform, "version": args.version, "commit": args.source,
        "publicKey": args.key.lower(), "run": args.reuse_run_id or os.environ["GITHUB_RUN_ID"],
        "files": {name: digest(folder / name) for name in names(platform, args.version)},
    }


def openssl(*arguments, input_bytes=None):
    return subprocess.run(
        ["openssl", *arguments], input=input_bytes, stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL, check=True,
        env={key: value for key, value in os.environ.items() if not key.startswith("TABLETKA_UPDATE_")},
    ).stdout


def verify(folder, key):
    # SubjectPublicKeyInfo prefix for an RFC 8410 Ed25519 public key.
    public = bytes.fromhex("302a300506032b6570032100" + key)
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / "public.der"
        path.write_bytes(public)
        openssl("pkeyutl", "-verify", "-pubin", "-keyform", "DER", "-inkey", str(path),
                "-rawin", "-in", str(folder / MANIFEST), "-sigfile", str(folder / SIGNATURE))


def signing_openssl(key_file, password, operation, *arguments):
    key_file.seek(0)
    read_fd, write_fd = os.pipe()
    try:
        # The validated passphrase fits in a Linux pipe without a reader.
        with os.fdopen(write_fd, "wb") as writer:
            writer.write(password + b"\n")
        key_fd = key_file.fileno()
        result = subprocess.run(
            ["openssl", *arguments, "-inkey" if operation == "sign" else "-in",
             f"/proc/self/fd/{key_fd}", "-passin", f"fd:{read_fd}"],
            stdin=subprocess.DEVNULL, capture_output=True, pass_fds=(key_fd, read_fd),
        )
    finally:
        os.close(read_fd)
    if result.returncode:
        # Map known failures to fixed messages. Never log raw OpenSSL stderr.
        error = result.stderr.lower()
        if b"bad decrypt" in error or b"cipherfinal error" in error:
            raise ValueError("Could not decrypt signing key. Check that the environment passphrase matches the encrypted PEM.")
        if b"unsupported" in error or b"could not read" in error or b"no start line" in error:
            raise ValueError("OpenSSL could not load the signing key. Check that the secret contains a complete encrypted PKCS#8 PEM with a supported cipher.")
        raise ValueError(f"OpenSSL {operation} failed with status {result.returncode}.")
    return result.stdout


def sign(folder, key):
    password = os.environ.pop("TABLETKA_UPDATE_KEY_PASSWORD", "").encode()
    private = os.environ.pop("TABLETKA_UPDATE_PRIVATE_KEY", "").encode()
    private = private.replace(b"\r\n", b"\n").strip(b"\n")
    if not (private.startswith(b"-----BEGIN ENCRYPTED PRIVATE KEY-----\n")
            and private.endswith(b"\n-----END ENCRYPTED PRIVATE KEY-----")):
        raise ValueError("Signing key secret must contain a complete encrypted PKCS#8 PEM.")
    if not password or any(character in password for character in (b"\n", b"\r", b"\0")):
        raise ValueError("Signing passphrase secret must contain one nonempty line without CR, LF or NUL.")
    if len(password) > 1023:
        raise ValueError("Passphrase exceeds the supported size.")
    print(openssl("version").decode("ascii", errors="replace").strip(), flush=True)
    # A seekable anonymous Linux file keeps the PEM off disk and separates it
    # from the single-use password pipe. Pass only these descriptors to OpenSSL.
    with os.fdopen(os.memfd_create("tabletka-signing-key", os.MFD_CLOEXEC), "w+b") as key_file:
        key_file.write(private + b"\n")
        key_file.flush()
        public = signing_openssl(key_file, password, "key validation", "pkey", "-pubout", "-outform", "DER")
        expected_public = bytes.fromhex("302a300506032b6570032100" + key)
        if public != expected_public:
            raise ValueError("Signing key does not match the configured Ed25519 public key.")
        signature = signing_openssl(
            key_file, password, "sign", "pkeyutl", "-sign", "-rawin", "-in", str(folder / MANIFEST)
        )
    if len(signature) != 64:
        raise ValueError("Expected a raw Ed25519 signature.")
    (folder / SIGNATURE).write_bytes(signature)
    verify(folder, key)


def pe_machine(stream):
    header = stream.read(64)
    if len(header) != 64 or header[:2] != b"MZ":
        raise ValueError("Invalid DOS executable header")
    offset = int.from_bytes(header[60:64], "little")
    if not 64 <= offset <= 65536:
        raise ValueError("Invalid PE header offset")
    stream.seek(offset)
    pe = stream.read(6)
    if len(pe) != 6 or pe[:4] != b"PE\0\0":
        raise ValueError("Invalid Windows PE header")
    return int.from_bytes(pe[4:], "little")


def assemble(args):
    out = args.folder
    folders = {}
    origins = {}
    for platform, source in (("linux", args.source), ("windows", args.windows_source)):
        if args.platform not in (platform, "both"):
            continue
        folder = args.artifacts / platform
        options = argparse.Namespace(**vars(args))
        options.source = source
        record = expected(platform, options, folder)
        provenance = folder / "provenance.json"
        if provenance.is_symlink() or not provenance.is_file() or provenance.stat().st_size > 16384:
            raise ValueError("Invalid provenance file")
        if json.loads(provenance.read_bytes()) != record:
            raise ValueError(f"{platform} provenance does not match the selected source or package hashes")
        folders[platform] = folder
        origins[platform] = record
    if "windows" in folders:
        setup, portable = (folders["windows"] / name for name in WINDOWS_ASSETS)
        with setup.open("rb") as file:
            if pe_machine(file) not in (0x14C, 0x8664):
                raise ValueError("Expected an x86 or x64 Inno Setup bootstrapper")
        with zipfile.ZipFile(portable) as archive:
            executable = [file for file in archive.infolist()
                          if file.filename == "TABLETKA/TABLETKA.exe" and not file.is_dir()]
            if len(executable) != 1:
                raise ValueError("Portable archive must have exactly one TABLETKA executable")
            with archive.open(executable[0]) as file:
                if pe_machine(file) != 0x8664:
                    raise ValueError("Expected a Windows x64 Portable executable")
    changelog = os.environ.get("RELEASE_NOTES", "").strip()
    if len(changelog.encode("utf-8")) > 16 * 1024:
        raise ValueError("Changelog exceeds 16 KiB")
    notes = f"TABLETKA {args.version} ({args.channel})\n\n"
    if changelog:
        notes += changelog + "\n\n"
    notes += "\n".join(
        f"- {platform}: https://github.com/Arlechino228/TABLETKA/commit/{item['commit']}"
        for platform, item in origins.items()
    ) + "\n"
    data = build_manifest(args.version, args.channel, notes, folders.get("linux"), folders.get("windows"))
    out.mkdir()
    for platform, folder in folders.items():
        for name in names(platform, args.version):
            if name != MANIFEST:
                shutil.copyfile(folder / name, out / name)
    (out / "CHANGELOG.md").write_text(notes, encoding="utf-8")
    (out / "provenance.json").write_text(json.dumps(origins, indent=2) + "\n", encoding="utf-8")
    document = json.loads(data)
    document["artifacts"] = {
        path.name: digest(path) for path in sorted(out.iterdir()) if path.name not in document["packages"]
    }
    encoded = json.dumps(document, ensure_ascii=False, indent=2).encode("utf-8") + b"\n"
    if len(encoded) > 65536:
        raise ValueError("Manifest exceeds the updater's 64 KiB limit")
    (out / MANIFEST).write_bytes(encoded)
    if args.operation == "sign":
        sign(out, args.key)
    checksums = "".join(f"{digest(path)}  {path.name}\n" for path in sorted(out.iterdir()))
    (out / "SHA256SUMS").write_text(checksums, encoding="ascii")
    if args.original_candidate:
        original = args.original_candidate
        if {path.name for path in original.iterdir()} != {path.name for path in out.iterdir()}:
            raise ValueError("Original candidate file set does not match")
        for path in out.iterdir():
            if digest(original / path.name) != digest(path):
                raise ValueError(f"Original candidate differs: {path.name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("validate", "record", "prepare", "sign", "verify"))
    parser.add_argument("--version", required=True)
    parser.add_argument("--channel", choices=("stable", "beta", "development"), required=True)
    parser.add_argument("--platform", choices=("linux", "windows", "both"), required=True)
    parser.add_argument("--key", required=True)
    parser.add_argument("--source", default="")
    parser.add_argument("--windows-source", default="")
    parser.add_argument("--folder", type=Path)
    parser.add_argument("--artifacts", type=Path)
    parser.add_argument("--reuse-run-id", default="")
    parser.add_argument("--original-candidate", type=Path)
    args = parser.parse_args()
    if args.reuse_run_id and (args.operation not in ("prepare", "sign")
                              or not re.fullmatch(r"[1-9][0-9]{0,19}", args.reuse_run_id)):
        parser.error("Invalid source run ID or operation")
    if args.original_candidate and (args.operation != "prepare" or not args.reuse_run_id):
        parser.error("Original candidate is only valid when preparing a reused build")
    version = r"(?:0|[1-9][0-9]{0,8})"
    suffix = {"stable": "", "beta": rf"-beta\.{version}", "development": rf"-dev\.{version}"}[args.channel]
    if not re.fullmatch(rf"{version}\.{version}\.{version}{suffix}", args.version):
        parser.error("Version and release channel do not match")
    if not re.fullmatch(r"[0-9a-fA-F]{64}", args.key):
        parser.error("Expected the configured 32-byte Ed25519 public key")
    if args.operation == "record":
        metadata = expected(args.platform, args, args.folder)
        (args.folder / "provenance.json").write_text(json.dumps(metadata), encoding="utf-8")
    elif args.operation in ("prepare", "sign"):
        assemble(args)
    elif args.operation == "verify":
        verify(args.folder, args.key)
        manifest = json.loads((args.folder / MANIFEST).read_bytes())
        if manifest["version"] != args.version or manifest["channel"] != args.channel:
            raise ValueError("Signed version or channel mismatch")
        packages = manifest["packages"]
        allowed = set(WINDOWS_ASSETS) if args.platform in ("windows", "both") else set()
        if args.platform in ("linux", "both"):
            allowed.add(LINUX_ASSET)
        if set(packages) != allowed:
            raise ValueError("Signed package set does not match the requested platform")
        for name, entry in packages.items():
            path = args.folder / name
            if digest(path) != entry["sha256"] or path.stat().st_size != entry["size"]:
                raise ValueError(f"Package verification failed: {name}")
        expected_files = allowed | {MANIFEST, SIGNATURE, "CHANGELOG.md", "provenance.json", "SHA256SUMS"}
        if LINUX_ASSET in allowed:
            expected_files.add(f"TABLETKA-Linux-x86_64-Desktop-{args.version}.tar.gz")
        if {path.name for path in args.folder.iterdir()} != expected_files:
            raise ValueError("Unexpected release file set")
        ancillary = expected_files - allowed - {MANIFEST, SIGNATURE, "SHA256SUMS"}
        if manifest["artifacts"] != {name: digest(args.folder / name) for name in ancillary}:
            raise ValueError("Ancillary release files do not match the signed manifest")
        entries = "".join(f"{digest(args.folder / name)}  {name}\n" for name in sorted(expected_files - {"SHA256SUMS"}))
        if (args.folder / "SHA256SUMS").read_text(encoding="ascii") != entries:
            raise ValueError("Release checksums do not match")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        raise SystemExit(f"Release validation failed: {error}") from None
