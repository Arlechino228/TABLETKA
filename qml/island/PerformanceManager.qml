import QtQuick

QtObject {
    id: manager

    enum State { Active, Idle, Hidden, Gaming, Recovery }
    enum Profile { MaximumQuality, Balanced, EnergySaver, GamingPriority }

    required property var prefs
    property bool windowIdle: false
    property bool hidden: false
    property bool engaged: false
    property var foreground: ({})
    property string output: ""
    property bool revealRequested: false
    readonly property string application: String(foreground.app || foreground.resourceClass || "")
    readonly property bool excepted: prefs.exceptions.split(/[,;\n]+/).some(
        entry => entry.trim().toLowerCase().replace(/\.desktop$/, "") === application.toLowerCase().replace(/\.desktop$/, "") && application !== "")
    readonly property bool gaming: prefs.detectFullscreen && output !== "" && foreground.output === output
        && (foreground.fullscreen === true || foreground.borderlessFullscreen === true) && !excepted
    readonly property bool revealing: revealRequested && gaming
    readonly property bool hideIsland: gaming && prefs.hideFullscreen && !revealing
    readonly property bool idle: prefs.idleEnabled && windowIdle && !engaged
    readonly property int requestedState: gaming && !revealing ? PerformanceManager.Gaming
        : hidden && !engaged ? PerformanceManager.Hidden : idle ? PerformanceManager.Idle : PerformanceManager.Active
    readonly property int state: recovery.running ? PerformanceManager.Recovery : requestedState
    readonly property bool prioritizeGaming: state === PerformanceManager.Gaming && prefs.profile === PerformanceManager.GamingPriority
    readonly property bool conserveIdle: state === PerformanceManager.Idle && prefs.profile >= PerformanceManager.EnergySaver
    readonly property bool animationsAllowed: !(state === PerformanceManager.Gaming && prefs.profile !== PerformanceManager.MaximumQuality)
        && !(state === PerformanceManager.Hidden && prefs.suspendHidden) && !conserveIdle
    readonly property bool effectsAllowed: animationsAllowed
        && !(state === PerformanceManager.Idle && prefs.profile === PerformanceManager.Balanced)
    readonly property bool deferWeather: state === PerformanceManager.Gaming
        || ((state === PerformanceManager.Hidden || state === PerformanceManager.Idle) && prefs.profile >= PerformanceManager.EnergySaver)
    readonly property bool suspendHardware: prefs.reduceHardware && (state === PerformanceManager.Gaming
        || state === PerformanceManager.Hidden || conserveIdle)
    property int previousRequest: PerformanceManager.Active

    onGamingChanged: if (!gaming) revealRequested = false
    onApplicationChanged: revealRequested = false
    onRequestedStateChanged: {
        const dormant = requestedState === PerformanceManager.Hidden || requestedState === PerformanceManager.Gaming
        if (dormant)
            recovery.stop()
        else if (previousRequest === PerformanceManager.Hidden || previousRequest === PerformanceManager.Gaming)
            recovery.restart()
        previousRequest = requestedState
    }

    function reveal() {
        if (gaming)
            revealRequested = true
    }

    property Timer recovery: Timer { interval: 250 }
}
