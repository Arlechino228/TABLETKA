import QtQuick
import QtTest
import QtCore
import "../qml"
import "../qml/smartbehavior.js" as S

TestCase {
    name: "SmartBehavior"

    readonly property rect area: Qt.rect(-1680, 28, 1680, 1022)
    readonly property var context: ({})
    readonly property var desktop: ({ ready: true })
    readonly property var browser: ({
        ready: true, output: "DP-1", app: "org.mozilla.firefox", maximized: true,
        geometry: area, work: area
    })

    function decide(settings, foreground, state, current, width) {
        return S.decide(Object.assign({}, S.defaults, settings), foreground ?? desktop,
                        "DP-1", area, width ?? 240, 32, current ?? -1, state ?? context)
    }

    function test_browserIDs_data() {
        return [
            { id: "org.mozilla.firefox.desktop" }, { id: "com.google.Chrome" },
            { id: "org.chromium.Chromium" }, { id: "com.brave.Browser" },
            { id: "microsoft-edge-stable" }, { id: "com.vivaldi.Vivaldi" }, { id: "com.opera.Opera" }
        ]
    }
    function test_browserIDs(row) {
        verify(S.browser(row.id))
        verify(!S.browser("org.kde.dolphin"))
    }

    function test_allModes() {
        for (let mode = 0; mode < S.modes.length; ++mode) {
            compare(decide({ mode }, browser).mode, mode)
            compare(decide({ mode }, browser).hidden, mode === 1 || mode === 4)
            compare(decide({ mode }, desktop).hidden, false)
        }
    }

    function test_autoHideIgnoresWindowsBelowTheIsland() {
        const outputArea = Qt.rect(-1680, 0, 1680, 1050)
        const clientArea = Qt.rect(-1680, 38, 1680, 1012)
        const window = Object.assign({}, browser, { geometry: clientArea, work: clientArea })
        verify(!decide({ mode: 1 }, window, { outputArea }).hidden)
        verify(decide({ mode: 1 }, window, { outputArea, classicGap: 16 }).hidden)
    }

    function test_windowsOverlapRecoveryAndDimming() {
        const window = Object.assign({}, browser, {
            maximized: false, geometry: Qt.rect(-1680, 28, 1400, 800)
        })
        const settings = { mode: 1 }
        verify(decide(settings, window, { windows: true }).hidden)
        const dimmed = decide(settings, window, { windows: true, dimOnOverlap: true })
        verify(dimmed.dimmed)
        verify(!dimmed.hidden)
        const fullscreen = Object.assign({}, browser, { fullscreen: true })
        verify(!decide(settings, fullscreen, { windows: true, reveal: true }).hidden)
        verify(!decide(settings, Object.assign({}, fullscreen, { output: "other" }), { windows: true }).hidden)
        verify(!decide(settings, desktop, { windows: true }).hidden)
    }

    function test_noBrowserOverlap() {
        const window = Object.assign({}, browser, {
            geometry: Qt.rect(-1520, 28, 1400, 828), maximized: false
        })
        const result = decide({}, window)
        verify(!result.hidden)
        const bounds = S.placement(area, result.position, result.width, result.height, S.defaults.margin)
        verify(!S.intersects(bounds, window.geometry, S.defaults.sensitivity + 6))
        compare(decide({}, browser).hidden, true)
        compare(decide({}, desktop, {}, result.position).position, 0)
        compare(decide({ restore: false }, desktop, {}, result.position).position, result.position)
    }

    function test_shrinkThenMove() {
        const window = Object.assign({}, browser, {
            geometry: Qt.rect(-725, 28, 725, 900),
            maximized: false
        })
        const result = decide({ shrinkFirst: true, minWidth: 120 }, window, {}, -1, 420)
        compare(result.position, 0)
        compare(result.width, 120)
    }

    function test_rulePriorityAndProtection() {
        const rule = { mode: 3, position: 5, mini: true }
        const settings = { mode: 1, rulesJson: JSON.stringify({ "org.mozilla.firefox": rule }) }
        const result = decide(settings, browser)
        compare(result.mode, 3)
        compare(result.position, 5)
        verify(result.mini)
        const fullscreen = Object.assign({}, browser, { fullscreen: true })
        verify(decide(settings, fullscreen, { settings: true }).protected)
        verify(decide(settings, browser, { locked: true }).protected)
        compare(decide(settings, Object.assign({}, browser, { output: "DP-2" })).mode, 1)
        rule.disabled = true
        settings.rulesJson = JSON.stringify({ "org.mozilla.firefox": rule })
        verify(decide(settings, browser).hidden)
        verify(!decide(settings, browser, { settings: true }).hidden)
    }

    Component {
        id: controller
        SmartBehavior {
            location: StandardPaths.writableLocation(StandardPaths.TempLocation)
                      + "/tabletka-smart-" + Date.now() + ".conf"
            foreground: ({ ready: true })
            output: "DP-1"
            area: Qt.rect(0, 0, 1680, 1050)
            naturalWidth: 240
            naturalHeight: 32
            interacting: false
            settingsOpen: false
            playing: false
            locked: false
            wayland: true
        }
    }

    function test_liveModesAndPersistence() {
        const first = createTemporaryObject(controller, this)
        compare(first.prefs.mode, 4)
        first.prefs.smooth = false
        first.prefs.repositionDelay = 0
        first.prefs.returnDelay = 0
        first.prefs.hideDelay = 0
        first.prefs.showDelay = 0
        first.foreground = browser
        for (const mode of [0, 1, 2, 3, 4]) {
            first.prefs.mode = mode
            tryVerify(() => first.current.mode === mode)
            compare(first.exclusiveZone, mode === 2 ? 38 : 0)
            compare(first.passthrough, mode === 3)
        }
        first.prefs.mode = 3
        tryCompare(first, "passthrough", true)
        first.command("interaction")
        verify(!first.passthrough)
        first.command("interaction")
        verify(first.passthrough)
        first.locked = true
        verify(first.hidden)
        first.locked = false
        first.ruleSet("org.mozilla.firefox.desktop", { mode: 2 })
        tryVerify(() => first.current.mode === 2)
        first.prefs.sync()
        verify(first.location.length > 10)
        wait(700)
        const second = createTemporaryObject(controller, this, { location: first.location })
        compare(second.prefs.mode, 3)
        compare(second.appRules["org.mozilla.firefox"].mode, 2)
        second.reset(false)
        compare(second.prefs.mode, 4)
        compare(Object.keys(second.appRules).length, 0)
    }

    function test_interactionDefersRepositioning() {
        const model = createTemporaryObject(controller, this)
        model.prefs.repositionDelay = 0
        model.prefs.returnDelay = 0
        model.prefs.hideDelay = 0
        model.prefs.showDelay = 0
        tryCompare(model, "hidden", false)
        model.interacting = true
        model.foreground = Object.assign({}, browser, {
            app: "org.kde.dolphin", geometry: Qt.rect(0, 0, 1680, 1050), work: Qt.rect(0, 0, 1680, 1050)
        })
        wait(40)
        verify(!model.hidden)
        model.interacting = false
        tryCompare(model, "hidden", true)
    }

    function test_searchTemporarilyRestoresInputAndVisibility() {
        const model = createTemporaryObject(controller, this)
        model.prefs.mode = 3
        tryCompare(model, "passthrough", true)
        model.searchOpen = true
        verify(!model.passthrough)
        model.prefs.mode = 4
        model.foreground = Object.assign({}, browser, {
            geometry: Qt.rect(0, 0, 1680, 1050), work: Qt.rect(0, 0, 1680, 1050)
        })
        verify(!model.hidden)
        compare(model.current.mode, 3)
        model.searchOpen = false
        tryVerify(() => model.current.mode === 4)
        verify(model.hidden)
    }

    function test_windowsRecoveryRestoresNativeInputIntent() {
        const model = createTemporaryObject(controller, this, { windows: true })
        model.selectMode(3)
        tryCompare(model, "passthrough", true)
        model.settingsOpen = true
        verify(!model.passthrough)
        model.settingsOpen = false
        verify(model.passthrough)
        model.recoveryAvailable = false
        verify(!model.passthrough)
        model.recoveryAvailable = true
        model.recover()
        verify(!model.passthrough)
        model.selectMode(3)
        verify(model.passthrough)
        model.command("toggle")
        verify(model.hidden)
        model.recover()
        verify(!model.hidden)
        verify(!model.passthrough)
    }

    function test_fallbackAndPlayback() {
        verify(decide({}, {}).hidden)
        verify(!decide({}, {}, { reveal: true }).hidden)
        verify(!decide({ mode: 1, media: true }, browser, { playing: true }).hidden)
        verify(decide({ mode: 1, media: false }, browser, { playing: true }).hidden)
    }
}
