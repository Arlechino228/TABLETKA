import os
import shutil
import pathlib
import tempfile
import subprocess
import time
import sys
import json
import tarfile
import hashlib

fixture = pathlib.Path(sys.argv[1])
root = pathlib.Path(tempfile.mkdtemp(prefix="isolated-", dir=fixture))
print(f"Fixture: {root}", flush=True)
home = root / "home"
prefix = home / ".local/bin"
prefix.mkdir(parents=True)
for path in ("config", "cache", "data", "runtime"):
    (root / path).mkdir(mode=0o700)
env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(root / "config"),
           XDG_DATA_HOME=str(root / "data"), XDG_CACHE_HOME=str(root / "cache"),
           XDG_RUNTIME_DIR=str(root / "runtime"), QT_QPA_PLATFORM="offscreen")
app = prefix / "dynamic-island"
helper = prefix / "tabletka-update-helper"
state = prefix / ".tabletka-update"
log = (root / "processes.log").open("w")
shutil.copy2(fixture / "old/dynamic-island", app)
shutil.copy2(fixture / "old/tabletka-update-helper", helper)
config = root / "config/dynamic-island.conf"
config.write_text("[smartBehavior]\nmode=0\n[behaviour]\ntourSeen=true\n[search]\nfavoriteIds=fixture.desktop\n")
marker = root / "data/user-content"
marker.write_text("unchanged")
desktop = root / "data/applications"
desktop.mkdir()
launcher = desktop / "dynamic-island.desktop"
launcher.write_text(f'[Desktop Entry]\nType=Application\nName=TABLETKA\nExec="{app}"\n')
launcher_data = launcher.read_bytes()

def version():
    return subprocess.check_output([app, "--version"], env=env, text=True).strip()

def wait_until(fn, timeout=18):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if fn():
            return
        time.sleep(.15)
    raise RuntimeError("Timed out")

def live():
    if not pathlib.Path("/usr/bin/qdbus6").exists():
        raise RuntimeError("qdbus6 required")
    check = subprocess.run(["qdbus6", "org.tabletka.Desktop", "/Desktop"], env=env,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return check.returncode == 0

def launch():
    gio = shutil.which("gio")
    command = [gio, "launch", launcher] if gio else [app]
    subprocess.Popen(command, env=env, stdout=log, stderr=log)
    wait_until(live)

def stop():
    subprocess.run([app, "--quit"], env=env, stdout=log, stderr=log, timeout=8)
    wait_until(lambda: not live())

def stage(source):
    path = pathlib.Path(tempfile.mkdtemp(prefix="tabletka-download-"))
    for f in source.iterdir():
        shutil.copy2(f, path / f.name)
    return path

def transact(action, expected, code=0, offered=None, candidate="0.0.0-dev.11", caller=None):
    if not live():
        launch()
    if caller is None:
        caller = subprocess.check_output(["qdbus6", "org.freedesktop.DBus", "/org/freedesktop/DBus",
                                          "org.freedesktop.DBus.GetConnectionUnixProcessID", "org.tabletka.Desktop"],
                                         env=env, text=True).strip()
    run = subprocess.Popen([helper, action, str(caller), str(offered or ""), candidate, "v" + candidate, "2"],
                           env=env, stdout=log, stderr=log)
    stop()
    observed = run.wait(timeout=45)
    assert observed == code, (action, observed, code, (state / "history.json").read_text())
    wait_until(live)
    assert version() == expected, version()
    assert marker.read_text() == "unchanged"
    assert "fixture.desktop" in config.read_text()
    assert launcher.read_bytes() == launcher_data
    print(action, "->", expected, "code", observed, flush=True)

try:
    transact("install", "0.0.0-dev.11", offered=stage(fixture / "offer"))
    transact("install", "0.0.0-dev.11", code=1, offered=stage(fixture / "offer"))
    transact("rollback", "0.0.0-dev.10")
    bad = stage(fixture / "offer")
    (bad / "TABLETKA-update.sig").write_bytes(b"\x00" * 64)
    transact("install", "0.0.0-dev.10", code=1, offered=bad)
    bad = stage(fixture / "offer")
    archive = bad / "TABLETKA-Linux-x86_64.tar.gz"
    with archive.open("r+b") as candidate_file:
        candidate_file.truncate(archive.stat().st_size - 10)
    transact("install", "0.0.0-dev.10", code=1, offered=bad)
    for payload_entry, label in (("TABLETKA/dynamic-island", "startup failure"),
                                 ("TABLETKA/../outside", "traversal"),
                                 ("TABLETKA/dynamic-island", "symlink")):
        bad = stage(fixture / "offer")
        archive = bad / "TABLETKA-Linux-x86_64.tar.gz"
        with tarfile.open(archive, "w:gz") as payload:
            if label == "symlink":
                entry = tarfile.TarInfo(payload_entry)
                entry.type = tarfile.SYMTYPE
                entry.linkname = "/usr/bin/false"
                payload.addfile(entry)
            else:
                payload.add("/usr/bin/false", payload_entry, recursive=False)
        manifest_path = bad / "TABLETKA-update.json"
        manifest = json.loads(manifest_path.read_bytes())
        pkg = manifest["packages"][archive.name]
        pkg["size"] = archive.stat().st_size
        pkg["sha256"] = hashlib.sha256(archive.read_bytes()).hexdigest()
        manifest_path.write_text(json.dumps(manifest))
        subprocess.run(["openssl", "pkeyutl", "-sign", "-rawin", "-inkey", fixture / "signing-test.pem",
                        "-in", manifest_path, "-out", bad / "TABLETKA-update.sig"], check=True)
        transact("install", "0.0.0-dev.10", code=1, offered=bad)
        assert not (prefix / "outside").exists()
        print(label, "verified", flush=True)

    stop()
    os.link(app, state / "backup")
    shutil.copy2(fixture / "new/dynamic-island", state / "candidate")
    (state / "pending.json").write_text(json.dumps({"version": "0.0.0-dev.11", "action": "installed"}))
    os.replace(state / "candidate", app)
    launch()
    assert version() == "0.0.0-dev.10"
    assert not (state / "pending.json").exists()
    assert "fixture.desktop" in config.read_text()
    assert launcher.read_bytes() == launcher_data
    print("Interrupted activation recovered, launcher and user data intact", flush=True)
finally:
    if live():
        stop()
