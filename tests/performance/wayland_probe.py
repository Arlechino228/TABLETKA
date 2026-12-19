import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

if len(sys.argv) != 3:
    raise SystemExit("usage: wayland_probe.py TABLETKA_EXECUTABLE LOG_PREFIX")

app = os.path.abspath(sys.argv[1])
fullscreen_fixture = Path(__file__).with_name("fullscreen-probe.qml").resolve()
hz = os.sysconf("SC_CLK_TCK")
def sample(pid):
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    rss = next(line for line in Path(f"/proc/{pid}/status").read_text().splitlines() if line.startswith("VmRSS:"))
    return (int(fields[11]) + int(fields[12])) / hz, int(rss.split()[1]), int(fields[17])

with tempfile.TemporaryDirectory(prefix="tabletka-nested-") as directory:
    root = Path(directory)
    runtime = root / "runtime"
    config = root / "config"
    runtime.mkdir(mode=0o700)
    config.mkdir()
    (config / "dynamic-island.conf").write_text(
        "[smartBehavior]\nmode=0\nhideDelay=0\n[behaviour]\ntourSeen=true\n"
        "[performance]\nprofile=3\nidleEnabled=true\nidleSeconds=10\nhideFullscreen=true\n")
    env = dict(os.environ, XDG_RUNTIME_DIR=str(runtime), XDG_CONFIG_HOME=str(config),
               XDG_CACHE_HOME=str(root / "cache"), XDG_DATA_HOME=str(root / "data"),
               WAYLAND_DISPLAY="tabletka-test", QT_QPA_PLATFORM="wayland")
    env.pop("DISPLAY", None)
    logs = sys.argv[2]
    processes = []
    def launch(args, suffix, extra=None):
        with open(logs + suffix, "w") as log:
            p = subprocess.Popen(args, env=dict(env, **(extra or {})), stdout=log, stderr=log)
        processes.append(p)
        return p
    def wait_for(check, seconds=8):
        limit = time.monotonic() + seconds
        while time.monotonic() < limit:
            if check():
                return
            time.sleep(.025)
        raise RuntimeError("session unavailable; see probe logs")
    def edit_mode_queries():
        return Path(logs + ".events").read_text().count('string "editMode"')

    def measure(label, span=8):
        before_queries = edit_mode_queries()
        before = sample(island.pid)
        start = time.monotonic()
        time.sleep(span)
        after = sample(island.pid)
        print(f"{label}: {(after[0]-before[0])/(time.monotonic()-start)*100:.2f}%, {after[1]/1024:.1f} MiB, {after[2]} threads, "
              f"{edit_mode_queries()-before_queries} editMode requests", flush=True)
    try:
        launch(["kwin_wayland", "--virtual", "--socket", "tabletka-test"], ".kwin", {"QT_QPA_PLATFORM": "offscreen"})
        wait_for(lambda: (runtime / "tabletka-test").exists())
        launch(["dbus-monitor", "--session",
                "type='method_call',member='reportForeground'",
                "type='method_call',destination='org.kde.plasmashell',member='Get'"], ".events")
        start = time.monotonic()
        island = launch([app, "--trace"], ".app")
        wait_for(lambda: subprocess.run(["busctl", "--user", "status", "org.tabletka.Desktop"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0)
        print(f"D-Bus readiness: {(time.monotonic()-start)*1000:.0f} ms", flush=True)
        time.sleep(2)
        measure("compact")
        time.sleep(2)
        measure("idle")
        launch([app, "--settings"], ".settings").wait(timeout=5)
        time.sleep(1)
        measure("expanded")
        fullscreen = launch(["/usr/lib/qt6/bin/qml", str(fullscreen_fixture)], ".fullscreen")
        wait_for(lambda: '"fullscreen":true' in Path(logs + ".events").read_text())
        time.sleep(1)
        measure("fullscreen")
        fullscreen.terminate()
        fullscreen.wait(timeout=3)
        wait_for(lambda: '"fullscreen":false' in Path(logs + ".events").read_text().split('"fullscreen":true')[-1])
        time.sleep(.4)
        measure("after fullscreen")
        launch([app, "--toggle"], ".toggle").wait(timeout=5)
        time.sleep(2)
        measure("manual hidden")
    finally:
        for p in reversed(processes):
            if p.poll() is None:
                p.terminate()
                try:
                    p.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    p.kill()
                    p.wait()
