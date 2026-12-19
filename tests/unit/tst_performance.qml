import QtQuick
import QtTest
import "../../qml/island"

TestCase {
    name: "PerformanceManager"

    QtObject {
        id: settings
        property int profile: PerformanceManager.Balanced
        property bool detectFullscreen: true
        property bool hideFullscreen: true
        property bool idleEnabled: true
        property bool suspendHidden: true
        property bool reduceHardware: true
        property string exceptions: ""
    }

    Component {
        id: factory
        PerformanceManager { prefs: settings; output: "DP-1" }
    }

    property var subject

    function init() {
        settings.profile = PerformanceManager.Balanced
        settings.detectFullscreen = true
        settings.hideFullscreen = true
        settings.idleEnabled = true
        settings.exceptions = ""
        subject = createTemporaryObject(factory, this)
    }

    function test_idleHiddenRecovery() {
        compare(subject.state, PerformanceManager.Active)
        subject.windowIdle = true
        compare(subject.state, PerformanceManager.Idle)
        verify(subject.animationsAllowed)
        verify(!subject.effectsAllowed)
        settings.profile = PerformanceManager.EnergySaver
        verify(!subject.animationsAllowed)
        subject.engaged = true
        compare(subject.state, PerformanceManager.Active)
        subject.engaged = false
        subject.hidden = true
        compare(subject.state, PerformanceManager.Hidden)
        verify(!subject.animationsAllowed)
        verify(subject.suspendHardware)
        subject.hidden = false
        compare(subject.state, PerformanceManager.Recovery)
        tryCompare(subject, "state", PerformanceManager.Idle)
    }

    function test_fullscreen_data() {
        return [{tag: "native", flags: {fullscreen: true}}, {tag: "borderless", flags: {borderlessFullscreen: true}}]
    }

    function test_fullscreen(row) {
        subject.foreground = Object.assign({app: "Game.desktop", output: "HDMI-1"}, row.flags)
        compare(subject.state, PerformanceManager.Active)
        subject.foreground = Object.assign({app: "Game.desktop", output: "DP-1"}, row.flags)
        compare(subject.state, PerformanceManager.Gaming)
        verify(subject.hideIsland)
        verify(subject.deferWeather)
        subject.reveal()
        verify(!subject.hideIsland)
        tryCompare(subject, "state", PerformanceManager.Active)
        subject.foreground = Object.assign({app: "Other", output: "DP-1"}, row.flags)
        compare(subject.state, PerformanceManager.Gaming)
        settings.exceptions = "other"
        verify(!subject.hideIsland)
        tryCompare(subject, "state", PerformanceManager.Active)
        settings.exceptions = ""
        compare(subject.state, PerformanceManager.Gaming)
        subject.foreground = {}
        compare(subject.state, PerformanceManager.Recovery)
        tryCompare(subject, "state", PerformanceManager.Active)
    }

    function test_optIn() {
        settings.hideFullscreen = false
        settings.profile = PerformanceManager.MaximumQuality
        subject.foreground = {app: "Game", output: "DP-1", fullscreen: true}
        compare(subject.state, PerformanceManager.Gaming)
        verify(!subject.hideIsland)
        verify(subject.animationsAllowed)
        settings.detectFullscreen = false
        tryCompare(subject, "state", PerformanceManager.Active)
    }
}
