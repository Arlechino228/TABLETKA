import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS = ROOT / "scripts/release"
VERSION = "1.2.0-dev.3"
LINUX_SOURCE = "a" * 40
WINDOWS_SOURCE = "b" * 40
LINUX = "TABLETKA-Linux-x86_64.tar.gz"
DESKTOP = f"TABLETKA-Linux-x86_64-Desktop-{VERSION}.tar.gz"
SETUP = "TABLETKA-Setup-x64.exe"
PORTABLE = "TABLETKA-Portable-x64.zip"
MANIFEST = "TABLETKA-update.json"


class ReleasePipeline(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        private = self.root / "test.pem"
        subprocess.run(["openssl", "genpkey", "-algorithm", "ED25519", "-aes-256-cbc",
                        "-pass", "pass:temporary-test-password", "-out", private], check=True)
        der = subprocess.check_output(["openssl", "pkey", "-in", private,
                                       "-passin", "pass:temporary-test-password", "-pubout", "-outform", "DER"])
        self.key = der[-32:].hex()
        self.environment = {**os.environ, "GITHUB_RUN_ID": "42", "PYTHONDONTWRITEBYTECODE": "1"}
        self.secrets = {
            "TABLETKA_UPDATE_PRIVATE_KEY": private.read_text(),
            "TABLETKA_UPDATE_KEY_PASSWORD": "temporary-test-password",
        }

    def run_pipeline(self, operation, platform, *extra, secrets=None, ok=True, key=None):
        cmd = [sys.executable, SCRIPTS / "pipeline.py", operation,
               "--version", VERSION, "--channel", "development", "--platform", platform,
               "--key", key or self.key, *extra]
        result = subprocess.run(cmd, env={**self.environment, **(secrets or {})},
                                capture_output=True, text=True)
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        return result

    def fixtures(self):
        linux = self.root / "linux"
        linux.mkdir()
        windows = self.root / "windows"
        windows.mkdir()
        with tarfile.open(linux / LINUX, "w:gz") as payload:
            version = VERSION.encode() + b"\n"
            member = tarfile.TarInfo("TABLETKA/VERSION")
            member.size = len(version)
            payload.addfile(member, io.BytesIO(version))
        sha256 = hashlib.sha256((linux / LINUX).read_bytes()).hexdigest()
        entry = {"platform": "linux", "architecture": "x86_64", "type": "local-desktop",
                 "size": (linux / LINUX).stat().st_size, "sha256": sha256, "abi": "manjaro-plasma6-v1",
                 "settingsEpoch": 1, "url": f"https://github.com/Arlechino228/TABLETKA/releases/download/v{VERSION}/{LINUX}"}
        (linux / MANIFEST).write_text(json.dumps({"schema": 1, "version": VERSION,
                "channel": "development", "packages": {LINUX: entry}}))
        (linux / DESKTOP).write_bytes(b"desktop fixture")
        pe = b"MZ" + bytes(58) + (64).to_bytes(4, "little") + b"PE\0\0"
        (windows / SETUP).write_bytes(pe + (0x14C).to_bytes(2, "little"))
        with zipfile.ZipFile(windows / PORTABLE, "w") as archive:
            archive.writestr("TABLETKA/TABLETKA.exe", pe + (0x8664).to_bytes(2, "little"))
        for platform, source in (("linux", LINUX_SOURCE), ("windows", WINDOWS_SOURCE)):
            self.run_pipeline("record", platform, "--source", source, "--folder", self.root / platform)

    def assemble(self, mode, platform, out, **kwargs):
        return self.run_pipeline(mode, platform, "--source", LINUX_SOURCE, "--windows-source", WINDOWS_SOURCE,
                                 "--artifacts", self.root, "--folder", out, **kwargs)

    def test_platforms_and_unsigned_prepare(self):
        self.fixtures()
        for platform, expected in (("linux", {LINUX}), ("windows", {SETUP, PORTABLE}),
                                   ("both", {LINUX, SETUP, PORTABLE})):
            with self.subTest(platform=platform):
                out = self.root / platform.upper()
                self.assemble("prepare", platform, out)
                self.assertEqual(set(json.loads((out / MANIFEST).read_bytes())["packages"]), expected)
                self.assertFalse((out / "TABLETKA-update.sig").exists())

    def test_signed_release_rejects_modified_signature_and_package(self):
        self.fixtures()
        out = self.root / "signed"
        self.assemble("sign", "both", out, secrets=self.secrets)
        self.run_pipeline("verify", "both", "--folder", out)
        self.run_pipeline("verify", "linux", "--folder", out, ok=False)
        self.run_pipeline("verify", "both", "--folder", out, key="12" * 32, ok=False)
        (out / DESKTOP).write_bytes(b"modified ancillary asset")
        self.run_pipeline("verify", "both", "--folder", out, ok=False)
        (out / DESKTOP).write_bytes(b"desktop fixture")
        (out / PORTABLE).write_bytes(b"modified asset")
        self.run_pipeline("verify", "both", "--folder", out, ok=False)
        (out / "TABLETKA-update.sig").write_bytes(b"\0" * 64)
        self.run_pipeline("verify", "both", "--folder", out, ok=False)

    def test_signing_requires_correct_password_and_public_key(self):
        self.fixtures()
        invalid = {**self.secrets, "TABLETKA_UPDATE_KEY_PASSWORD": "incorrect"}
        result = self.assemble("sign", "linux", self.root / "bad-password", secrets=invalid, ok=False)
        self.assertIn("Could not decrypt signing key", result.stderr)
        self.assertNotIn("incorrect", result.stdout + result.stderr)
        self.run_pipeline("record", "linux", "--source", LINUX_SOURCE,
                          "--folder", self.root / "linux", key="12" * 32)
        result = self.assemble("sign", "linux", self.root / "bad-key",
                               secrets=self.secrets, key="12" * 32, ok=False)
        self.assertIn("does not match the configured Ed25519 public key", result.stderr)

    def test_signing_accepts_pem_crlf_and_rejects_malformed_secrets(self):
        self.fixtures()
        pem = self.secrets["TABLETKA_UPDATE_PRIVATE_KEY"]
        portable_pem = {**self.secrets, "TABLETKA_UPDATE_PRIVATE_KEY": pem.rstrip().replace("\n", "\r\n")}
        out = self.root / "signed-crlf"
        self.assemble("sign", "windows", out, secrets=portable_pem)
        self.run_pipeline("verify", "windows", "--folder", out)
        for name, changes, diagnostic in (
            ("truncated", {"TABLETKA_UPDATE_PRIVATE_KEY": pem[:90]}, "complete encrypted PKCS#8 PEM"),
            ("extra-line", {"TABLETKA_UPDATE_KEY_PASSWORD": "temporary-test-password\r"}, "without CR, LF or NUL"),
        ):
            with self.subTest(name=name):
                result = self.assemble("sign", "windows", self.root / name,
                                       secrets={**self.secrets, **changes}, ok=False)
                self.assertIn(diagnostic, result.stderr)
                self.assertNotIn("temporary-test-password", result.stdout + result.stderr)

    def test_prepare_rejects_mismatched_metadata(self):
        self.fixtures()
        (self.root / "linux" / LINUX).write_bytes(b"modified before signing")
        self.assemble("prepare", "both", self.root / "bad-artifact", ok=False)
        self.run_pipeline("prepare", "windows", "--windows-source", LINUX_SOURCE,
                          "--artifacts", self.root, "--folder", self.root / "bad-source", ok=False)

    def test_reuse_preserves_original_provenance_and_checks_candidate(self):
        self.fixtures()
        original = self.root / "original"
        self.assemble("prepare", "both", original)
        self.environment["GITHUB_RUN_ID"] = "43"
        shared = ("--source", LINUX_SOURCE, "--windows-source", WINDOWS_SOURCE,
                  "--artifacts", self.root)
        options = ("--reuse-run-id", "42", "--original-candidate", original)
        self.run_pipeline("prepare", "both", *shared, *options, "--folder", self.root / "reused")
        self.run_pipeline("prepare", "both", *shared, "--folder", self.root / "wrong-run", ok=False)
        (original / "CHANGELOG.md").write_text("wrong notes")
        self.run_pipeline("prepare", "both", *shared, *options, "--folder", self.root / "changed", ok=False)

    def test_existing_version_is_refused_and_network_failure_is_fatal(self):
        git = self.root / "git"
        git.write_text('#!/bin/sh\n[ -z "$MOCK_GIT_FAILURE" ] || exit 1\nprintf "%s" "$MOCK_REFS"\n')
        gh = self.root / "gh"
        gh.write_text('#!/bin/sh\n[ -z "$MOCK_GH_FAILURE" ] || exit 1\nprintf "%s" "$MOCK_RELEASES"\n')
        for script in (git, gh):
            script.chmod(0o700)
        env = {**self.environment, "PATH": f"{self.root}:{os.environ['PATH']}",
               "GITHUB_REPOSITORY": "Arlechino228/TABLETKA"}
        for fixture, ok in (({}, True), ({"MOCK_REFS": "existing-ref"}, False),
                            ({"MOCK_RELEASES": f"v{VERSION}"}, False),
                            ({"MOCK_GIT_FAILURE": "1"}, False), ({"MOCK_GH_FAILURE": "1"}, False)):
            with self.subTest(fixture=fixture):
                result = subprocess.run(["bash", SCRIPTS / "check-version.sh", VERSION],
                                        env={**env, **fixture}, capture_output=True)
                self.assertEqual(result.returncode == 0, ok)


if __name__ == "__main__":
    unittest.main()
