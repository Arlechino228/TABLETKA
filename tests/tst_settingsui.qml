import QtQuick
import QtTest
import QtCore
import "../qml"
import "../qml/settings"
import "../qml/settings/components"

Item {
    id: suite
    width: 900
    height: 600
    TestCase {
      name: "SettingsUI"
      when: windowShown
    Component { id: glyph; SettingsIcon {} }
    Component {
        id: host
        SettingsWindow {
            width: 835
            height: 570
            prefs: Prefs { location: "file:///tmp/tabletka-settings-ui-" + Date.now() + ".conf" }
        }
    }

    function test_icons() {
        for (const name of ["palette", "layers", "cursor", "grid", "gauge", "general", "updates", "logo", "back", "search"]) {
            const icon = createTemporaryObject(glyph, suite, {name: name})
            tryCompare(icon, "status", Image.Ready)
        }
    }

    function test_pages_are_loaded_on_demand() {
        const settings = createTemporaryObject(host, suite)
        compare(settings.groups.length, 7)
        verify(findChild(settings, "islandStyle-solid") !== null)
        verify(findChild(settings, "shellLayout-0") === null)
        settings.page = 12
        verify(findChild(settings, "islandStyle-solid") === null)
        verify(findChild(settings, "shellLayout-0") !== null)
        for (let index = 0; index < 5; ++index) {
            const card = findChild(settings, "shellLayout-" + index)
            verify(card !== null)
            card.clicked()
            compare(settings.prefs.shell.layout, index)
        }
        settings.query = "gaming priority"
        verify(settings.results.some(item => item.page === 13))
        settings.reveal(settings.results.find(item => item.page === 13))
        compare(settings.page, 13)
        verify(findChild(settings, "shellLayout-0") === null)
        settings.prefs.style.theme = "light"
        verify(settings.design.light)
        compare(settings.design.canvas, Qt.color("#f5f5f8"))
        settings.prefs.style.theme = "dark"
        compare(settings.design.canvas, Qt.color("#101726"))
        settings.width = 385
        settings.height = 270
        settings.page = 2
        tryVerify(() => settings.activePage.contentItem.contentHeight > settings.activePage.contentItem.height)
    }
}
}
