import QtQuick
import QtCore
import QtTest
import "../qml"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Prefs"

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-prefs-test-" + Date.now() + ".conf"

    Component {
        id: prefsComp
        Prefs { location: tc.file }
    }

    function test_values_survive_restart() {
        const a = createTemporaryObject(prefsComp, tc)
        a.shape.height = 36
        a.style.compactLayout = "minimal"
        a.calendar.icsUrls = ["https://a.example/x.ics", "https://b.example/y.ics"]
        a.quickButtons.hidden = ["lock"]
        a.character.eyeSize = 15
        a.character.style = "camera"
        a.character.size = 37
        a.shape.panelWidth = 740
        a.behaviour.expandDuration = 350
        a.effects.snowDensity = 130
        a.weather.effects = false
        a.character.music = false
        a.behaviour.openOnHover = false
        // Settings writes changes to the file after a short delay.
        wait(700)
        const b = createTemporaryObject(prefsComp, tc)
        compare(b.shape.height, 36)
        compare(b.style.compactLayout, "minimal")
        compare(b.character.eyeSize, 15)
        compare(b.character.style, "camera")
        compare(b.character.size, 37)
        compare(b.shape.panelWidth, 740)
        compare(b.behaviour.expandDuration, 350)
        compare(b.effects.snowDensity, 130)
        verify(!b.weather.effects)
        verify(!b.character.music)
        verify(!b.behaviour.openOnHover)
        compare(L.toList(b.calendar.icsUrls), ["https://a.example/x.ics", "https://b.example/y.ics"])
        compare(L.toList(b.quickButtons.hidden), ["lock"])
    }

    function test_full_screen_defaults() {
        const p = createTemporaryObject(prefsComp, tc, { location: tc.file + "-fs" })
        verify(p.fullScreen.levels)
        verify(p.fullScreen.jobs)
        verify(p.fullScreen.privacy)
        verify(p.fullScreen.devices)
        verify(p.fullScreen.power)
        verify(!p.fullScreen.allNotifications)
        compare(L.toList(p.fullScreen.urgent), [])
    }

    function test_reset_keeps_calendars() {
        const p = createTemporaryObject(prefsComp, tc)
        p.calendar.icsUrls = ["https://a.example/x.ics"]
        p.shape.idleWidth = 220
        p.behaviour.openOnHover = false
        p.character.enabled = false
        p.effects.snowSize = 9
        p.reset()
        compare(p.shape.idleWidth, 180)
        compare(p.effects.snowSize, 7)
        verify(p.behaviour.openOnHover)
        verify(p.character.enabled)
        compare(L.toList(p.calendar.icsUrls), ["https://a.example/x.ics"])
    }
}
