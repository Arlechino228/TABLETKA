import QtQuick
import QtCore
import "smartbehavior.js" as S

Item {
    id: smart
    visible: false

    required property string location
    required property var foreground
    required property string output
    required property rect area
    property rect outputArea: area
    property real classicGap: 0
    required property real naturalWidth
    required property real naturalHeight
    required property bool interacting
    property bool searchOpen: false
    required property bool settingsOpen
    required property bool playing
    required property bool locked
    required property bool wayland
    property bool reservationFailed: false
    property bool windows: false
    property bool recoveryAvailable: true

    signal openSettings(bool smartPage)
    signal dismissPanel()

    property alias prefs: preferences
    readonly property var defaults: S.defaults
    readonly property var modes: S.modes
    readonly property var positions: S.positions
    readonly property var descriptions: S.descriptions
    readonly property var appRules: S.rules(preferences.rulesJson)
    readonly property string activeApp: S.appId(foreground.app)
    property var seenApps: []
    onActiveAppChanged: {
        if (activeApp && !seenApps.includes(activeApp))
            seenApps = [activeApp].concat(seenApps).slice(0, 40)
    }
    readonly property bool available: !!foreground.ready
    property bool manualHide: false
    property bool miniOverride: false
    property bool interactionOverride: false
    property bool previewing: false
    property var current: ({ mode: 4, position: 0, hidden: true, width: 660, height: 28, mini: false })

    readonly property bool hidden: !!target.protected || (!searchOpen && (!!target.browserUnsafe || current.hidden))
    readonly property bool adaptive: current.mode === 4 || previewing
    readonly property bool mini: !settingsOpen && (miniOverride || !!current.mini)
    readonly property bool passthrough: current.mode === 3 && recoveryAvailable && !interactionOverride && !settingsOpen && !searchOpen
    readonly property bool dimmed: !!current.dimmed && !interacting && !reveal
    readonly property int exclusiveZone: current.mode === 2 && !hidden && wayland
                                         ? Math.max(20, Math.min(100, preferences.reservedHeight)) : 0
    readonly property bool reveal: revealTimer.running || settingsOpen
    readonly property var target: S.decide(snapshot(), foreground, output, area, naturalWidth, naturalHeight,
                                           current.position, {
        settings: settingsOpen, reveal: reveal && !previewing, locked: locked,
        manualHide: manualHide, playing: playing, outputArea: outputArea, classicGap: classicGap,
        windows: windows, dimOnOverlap: preferences.dimOnOverlap
    })

    Settings {
        id: preferences
        location: smart.location
        category: "smartBehavior"
        property int position: S.defaults.position
        property int minWidth: S.defaults.minWidth
        property int maxWidth: S.defaults.maxWidth
        property int minHeight: S.defaults.minHeight
        property int margin: S.defaults.margin
        property int duration: S.defaults.duration
        property int repositionDelay: S.defaults.repositionDelay
        property int returnDelay: S.defaults.returnDelay
        property int sensitivity: S.defaults.sensitivity
        property int mode: S.defaults.mode
        property int reservedHeight: S.defaults.reservedHeight
        property int clickOpacity: S.defaults.clickOpacity
        property int hideDelay: S.defaults.hideDelay
        property int showDelay: S.defaults.showDelay
        property bool dimOnOverlap: false
        property bool resize: S.defaults.resize
        property bool mini: S.defaults.mini
        property bool browsers: S.defaults.browsers
        property bool restore: S.defaults.restore
        property bool shrinkFirst: S.defaults.shrinkFirst
        property bool fullscreen: S.defaults.fullscreen
        property bool locked: S.defaults.locked
        property bool notifications: S.defaults.notifications
        property bool media: S.defaults.media
        property bool smooth: S.defaults.smooth
        property bool preventMove: S.defaults.preventMove
        property string rulesJson: S.defaults.rulesJson
    }

    function selectMode(mode) {
        if (!Number.isInteger(mode) || mode < 0 || mode >= modes.length)
            return
        manualHide = false
        interactionOverride = false
        previewing = false
        previewTimer.stop()
        revealTimer.stop()
        preferences.mode = mode
        schedule()
    }

    function recover() {
        manualHide = false
        interactionOverride = true
        revealTimer.interval = 6000
        revealTimer.restart()
        schedule()
    }

    function snapshot() {
        const state = {}
        for (const key of Object.keys(S.defaults))
            state[key] = preferences[key]
        if (previewing) {
            state.mode = 4
            state.rulesJson = "{}"
        }
        return state
    }

    function reset(adaptiveOnly) {
        const values = adaptiveOnly ? S.adaptiveDefaults : S.defaults
        for (const key of Object.keys(values))
            preferences[key] = values[key]
        if (!adaptiveOnly) {
            manualHide = false
            miniOverride = false
            interactionOverride = false
            revealTimer.stop()
            previewTimer.stop()
            previewing = false
        }
    }

    function ruleSet(id, value) {
        const key = S.appId(id)
        if (!key)
            return
        const update = S.rules(preferences.rulesJson)
        if (value === null)
            delete update[key]
        else
            Object.defineProperty(update, key, { value: value, enumerable: true, configurable: true })
        preferences.rulesJson = JSON.stringify(update)
    }

    function apply(force) {
        if (searchOpen)
            return
        const previous = current
        const next = target
        if (!force && !next.protected && previous.mode === next.mode && !next.hidden && !previous.hidden
                && preferences.preventMove && interacting) {
            if (previous.position !== next.position || next.width < previous.width || next.mini !== previous.mini)
                return
        }
        if (!force && !next.protected && next.hidden && !previous.hidden
                && (preferences.preventMove || (windows && next.mode === 1)) && interacting)
            return
        if (previous.mode !== next.mode || previous.position !== next.position ||
                previous.width !== next.width || previous.height !== next.height ||
                previous.hidden !== next.hidden || previous.mini !== next.mini || previous.dimmed !== next.dimmed)
            current = next
    }

    function schedule() {
        if (target.protected || settingsOpen || target.mode !== current.mode || reveal || manualHide) {
            settle.stop()
            apply(true)
            return
        }
        let delay = target.mode === 4
                  ? (target.position === preferences.position && !target.hidden ? preferences.returnDelay : preferences.repositionDelay)
                  : 0
        if (target.hidden !== current.hidden)
            delay = Math.max(delay, target.hidden ? preferences.hideDelay : preferences.showDelay)
        if (target.hidden === current.hidden && target.position === current.position && target.mini === current.mini) {
            settle.stop()
            apply(false)
            return
        }
        settle.interval = Math.max(0, delay)
        settle.restart()
    }

    onTargetChanged: Qt.callLater(schedule)
    onSearchOpenChanged: if (!searchOpen) Qt.callLater(schedule)
    onInteractingChanged: if (!interacting) schedule()
    Component.onCompleted: Qt.callLater(schedule)

    Timer { id: settle; onTriggered: smart.apply(false) }
    Timer { id: revealTimer; interval: 6000 }
    Timer {
        id: previewTimer
        interval: 4500
        onTriggered: {
            smart.previewing = false
            if (!smart.target.protected)
                smart.openSettings(true)
        }
    }

    function peekNotification(duration) {
        if (preferences.notifications && current.mode !== 4 && current.hidden && !target.protected && !manualHide
                && !appRules[activeApp]?.disabled) {
            revealTimer.interval = duration
            revealTimer.restart()
        }
    }

    function preview() {
        dismissPanel()
        revealTimer.stop()
        previewing = true
        previewTimer.restart()
    }

    function command(action) {
        if (target.protected)
            return
        switch (action) {
        case "settings":
            manualHide = false
            openSettings(false)
            break
        case "launch":
        case "toggle":
            if (action === "toggle" && !hidden) {
                revealTimer.stop()
                dismissPanel()
                manualHide = true
                apply(true)
                break
            }
            manualHide = false
            revealTimer.interval = 6000
            revealTimer.restart()
            break
        case "interaction":
            interactionOverride = !interactionOverride
            break
        case "mini":
            miniOverride = !miniOverride
            break
        case "restore":
            current = Object.assign({}, current, { position: preferences.position })
            manualHide = false
            revealTimer.interval = 3000
            revealTimer.restart()
            break
        }
    }
}
