// Loaded into KWin by the island (src/platform/linux/fullscreenwatcher.cpp). Reports the active window's
// screen and full-screen state, so the island knows when a game or film covers it, and keeps the
// island above Plasma's panels.
const SERVICE = "io.github.alnyz.DynamicIsland";
const PATH = "/FullScreen";
const IFACE = "io.github.alnyz.DynamicIsland.FullScreen";

let watched = null;

function outputOf(w) {
    return w && w.output ? w.output.name : "";
}

let maximized = false;
const signals = ["fullScreenChanged", "outputChanged", "frameGeometryChanged",
                 "minimizedChanged", "desktopFileNameChanged", "noBorderChanged"];

function rect(r) {
    return r ? { x: r.x, y: r.y, width: r.width, height: r.height } : null;
}

function workAreas() {
    const areas = {};
    for (const screen of workspace.screens) {
        const desktop = workspace.currentDesktopForScreen
                        ? workspace.currentDesktopForScreen(screen) : workspace.currentDesktop;
        if (desktop)
            areas[screen.name] = rect(workspace.clientArea(KWin.MaximizeArea, screen, desktop));
    }
    return areas;
}

function coversOutput(window) {
    if (!window || window.minimized || !window.normalWindow || !window.noBorder || !window.output)
        return false;
    const frame = window.frameGeometry;
    const output = workspace.clientArea(KWin.FullScreenArea, window);
    return output.width > 0 && output.height > 0 && Math.abs(frame.x - output.x) <= 2
        && Math.abs(frame.y - output.y) <= 2 && Math.abs(frame.width - output.width) <= 2
        && Math.abs(frame.height - output.height) <= 2;
}

let lastForeground = "";
function reportForeground() {
    const w = watched;
    const full = !!(w && w.fullScreen && !w.minimized);
    const state = JSON.stringify({
        ready: true, output: outputOf(w), fullscreen: full, borderlessFullscreen: !full && coversOutput(w),
        app: w ? String(w.desktopFileName || w.resourceClass) : "",
        resourceClass: w ? String(w.resourceClass) : "",
        geometry: w && !w.minimized ? rect(w.frameGeometry) : null,
        work: w && w.output ? rect(workspace.clientArea(KWin.MaximizeArea, w)) : null,
        areas: workAreas(),
        maximized: !!(w && !w.minimized && maximized)
    });
    if (state === lastForeground)
        return;
    lastForeground = state;
    callDBus(SERVICE, PATH, IFACE, "reportFullScreen", outputOf(w), full);
    callDBus(SERVICE, PATH, IFACE, "reportForeground", state);
}

function reportMaximized(mode) {
    maximized = Number(mode) === 3;
    reportForeground();
}

function onClosed() {
    onActivated(null);
}

function onActivated(w) {
    if (w && (String(w.resourceClass) === "dynamic-island" || String(w.desktopFileName) === "dynamic-island"))
        return;
    if (w && w.specialWindow)
        w = null;
    if (watched) {
        for (const name of signals)
            if (watched[name])
                watched[name].disconnect(reportForeground);
        if (watched.maximizedAboutToChange)
            watched.maximizedAboutToChange.disconnect(reportMaximized);
        watched.closed.disconnect(onClosed);
    }
    watched = w;
    maximized = !!(w && w.maximized);
    if (w) {
        for (const name of signals)
            if (w[name])
                w[name].connect(reportForeground);
        if (w.maximizedAboutToChange)
            w.maximizedAboutToChange.connect(reportMaximized);
        w.closed.connect(onClosed);
        callDBus(SERVICE, PATH, IFACE, "reportActivated", outputOf(w), !!w.fullScreen, String(w.resourceClass));
    }
    reportForeground();
}

workspace.windowActivated.connect(onActivated);
if (workspace.screensChanged)
    workspace.screensChanged.connect(reportForeground);
if (workspace.currentDesktopChanged)
    workspace.currentDesktopChanged.connect(reportForeground);
onActivated(workspace.activeWindow);

// The island and Plasma's panels share KWin's dock layer, where the last one shown sits on top.
// Panels created or shown after the island (at login, after unlocking, when Plasma restarts or a
// panel add-on reloads) would cover it until it's activated. Whenever a panel or the island
// restacks, a panel above the island in the same layer puts the island back on top. Raising the
// island restacks it again, but then nothing is above it, so this settles at once.
function keepIslandOnTop() {
    const order = workspace.stackingOrder;
    let at = -1;
    for (let i = 0; i < order.length; ++i) {
        if (order[i].resourceClass === "dynamic-island")
            at = i;
    }
    if (at < 0)
        return;
    const island = order[at];
    for (let i = at + 1; i < order.length; ++i) {
        if (order[i].dock && order[i].resourceClass !== "dynamic-island" && order[i].layer === island.layer) {
            workspace.raiseWindow(island);
            return;
        }
    }
}

function watchStacking(w) {
    if (!w || !(w.dock || w.resourceClass === "dynamic-island"))
        return;
    w.stackingOrderChanged.connect(keepIslandOnTop);
    w.hiddenChanged.connect(keepIslandOnTop);
    if (w.dock && w.resourceClass !== "dynamic-island") {
        w.hiddenChanged.connect(reportForeground);
        w.frameGeometryChanged.connect(reportForeground);
        w.closed.connect(reportForeground);
        reportForeground();
    }
    keepIslandOnTop();
}

workspace.windowAdded.connect(watchStacking);
workspace.windowList().forEach(watchStacking);

// Plasma versions exposing cursorPosChanged can report motion beyond the layer surface.
// Limit the rate of asynchronous D-Bus calls. When the character is hidden or asleep,
// probe only on movement and back off until the island accepts updates again.
if (workspace.cursorPosChanged) {
    let nextCursorReport = 0;
    function reportCursor() {
        const now = Date.now();
        if (now < nextCursorReport)
            return;
        const pos = workspace.cursorPos;
        nextCursorReport = now + 24;
        callDBus(SERVICE, PATH, IFACE, "reportCursor", String(pos.x), String(pos.y), accepted => {
            if (!accepted)
                nextCursorReport = Date.now() + 400;
        });
    }
    workspace.cursorPosChanged.connect(reportCursor);
    reportCursor();
}

// Report the desktop entries of open applications, including minimized windows.
let lastRunning = "";
function reportRunningApps(removed) {
    const ids = [];
    for (const w of workspace.windowList()) {
        if (w === removed || w.specialWindow || w.skipTaskbar)
            continue;
        const windowClass = String(w.resourceClass || "");
        const id = String(w.desktopFileName || windowClass);
        const metadata = windowClass && windowClass !== id ? id + "\t" + windowClass : id;
        if (id && id !== "dynamic-island" && !ids.includes(metadata))
            ids.push(metadata);
    }
    const next = JSON.stringify(ids.sort());
    if (next !== lastRunning) {
        lastRunning = next;
        callDBus(SERVICE, PATH, IFACE, "reportRunningApps", next);
    }
}

function trackRunningApp(w) {
    if (w.desktopFileNameChanged)
        w.desktopFileNameChanged.connect(() => reportRunningApps());
    if (w.skipTaskbarChanged)
        w.skipTaskbarChanged.connect(() => reportRunningApps());
    w.closed.connect(() => reportRunningApps(w));
    reportRunningApps();
}

workspace.windowAdded.connect(trackRunningApp);
workspace.windowList().forEach(trackRunningApp);
reportRunningApps();
