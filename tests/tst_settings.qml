import QtQuick
import QtCore
import QtQuick.Controls as QQC
import "../qml/characters.js" as C
import QtTest
import "../qml"
import "../qml/settings"
import "../qml/logic.js" as L

TestCase {
    id: tc
    name: "Settings"
    when: windowShown

    property string file: StandardPaths.writableLocation(StandardPaths.TempLocation) + "/island-settings-test-" + Date.now() + ".conf"

    Component {
        id: winComp
        QQC.ApplicationWindow {
            id: host
            property alias panel: settings
            property alias prefs: preferences
            width: 860
            height: 1400
            visible: true
            Prefs { id: preferences; location: tc.file }
            SettingsWindow { id: settings; page: 2; prefs: preferences; anchors.fill: parent }
        }
    }

    function make() {
        const host = createTemporaryObject(winComp, tc)
        const prefs = host.prefs
        const win = host.panel
        prefs.history.known = JSON.stringify([{ key: "org.telegram.desktop", label: "Telegram", name: "Telegram", icon: "", kind: "apps" }])
        prefs.history.off = []
        prefs.history.apps = true
        prefs.history.save = true
        waitForRendering(win.contentItem)
        return { prefs, win }
    }

    function clickInPage(win, item) {
        waitForRendering(win.contentItem)
        wait(30)
        const flick = win.activePage.contentItem
        const point = item.mapToItem(flick.contentItem, 0, 0)
        flick.contentY = Math.max(0, Math.min(point.y - 20, flick.contentHeight - flick.height))
        waitForRendering(win.contentItem)
        mouseClick(item)
    }

    function test_numeric_entry_clamps_and_updates_live() {
        const { prefs, win } = make()
        win.page = 0
        win.query = "expanded panel width"
        verify(win.results.length > 0)
        win.reveal(win.results[0])
        const input = findChild(win, "panelWidthInput")
        verify(input)
        input.forceActiveFocus()
        input.selectAll()
        keyClick(Qt.Key_7); keyClick(Qt.Key_5); keyClick(Qt.Key_4)
        compare(prefs.shape.panelWidth, 754)
        input.selectAll()
        keyClick(Qt.Key_9); keyClick(Qt.Key_9); keyClick(Qt.Key_0)
        keyClick(Qt.Key_Return)
        compare(prefs.shape.panelWidth, 860)
        compare(input.text, "860")
    }

    function test_character_gallery_selects_roster() {
        const { prefs, win } = make()
        win.query = "camera"
        const characterResult = win.results.find(result => result.pageTitle === "Character")
        verify(characterResult)
        win.reveal(characterResult)
        tryVerify(() => findChild(win, "characterCard-camera").visible)
        compare(C.gallery.length, 25)
        for (const entry of C.gallery)
            verify(findChild(win, "characterCard-" + entry.key))
        mouseClick(findChild(win, "characterCard-camera"))
        compare(prefs.character.style, "camera")
        verify(findChild(win, "characterCard-camera").checked)
    }

    function test_app_switch_edits_off_list() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), ["org.telegram.desktop"])
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.history.off), [])
    }

    function test_kind_off_disables_its_apps() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyApp-org.telegram.desktop")
        verify(box.enabled)
        mouseClick(findChild(win.contentItem, "historyKind-apps"))
        compare(prefs.history.apps, false)
        verify(!box.enabled)
        prefs.history.apps = true
        mouseClick(findChild(win.contentItem, "historySave"))
        compare(prefs.history.save, false)
        verify(!box.enabled)
        verify(!findChild(win.contentItem, "historyKind-apps").enabled)
    }

    function test_urgent_app_switch() {
        const { prefs, win } = make()
        prefs.fullScreen.urgent = []
        prefs.fullScreen.allNotifications = false
        const box = findChild(win.contentItem, "urgentApp-org.telegram.desktop")
        verify(!box.checked)
        mouseClick(box)
        compare(L.toList(prefs.fullScreen.urgent), ["org.telegram.desktop"])
        prefs.fullScreen.allNotifications = true
        verify(!box.enabled)
    }

    function test_lyric_source_switch() {
        const { prefs, win } = make()
        prefs.behaviour.lyricSourcesOff = []
        win.page = 1
        waitForRendering(win.contentItem)
        const box = findChild(win.contentItem, "lyricSource_qq")
        verify(box.checked)
        mouseClick(box)
        compare(L.toList(prefs.behaviour.lyricSourcesOff), ["qq"])
        prefs.behaviour.lyrics = false
        verify(!box.enabled)
        prefs.behaviour.lyrics = true
        prefs.behaviour.lyricSourcesOff = []
    }

    function test_keep_for_days() {
        const { prefs, win } = make()
        const box = findChild(win.contentItem, "historyDays")
        compare(box.currentValue, 7)
        prefs.history.days = 30
        compare(box.currentText, "30 days")
    }

    function test_search_finds_and_reveals_a_setting() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        keyClick(Qt.Key_L); keyClick(Qt.Key_O); keyClick(Qt.Key_G); keyClick(Qt.Key_I); keyClick(Qt.Key_N)
        compare(win.query, "login")
        const hit = win.results.find(r => r.label === "Start at login")
        verify(hit !== undefined)
        compare(hit.pageTitle, "General")
        const row = findChild(win.contentItem, "searchResult" + win.results.indexOf(hit))
        verify(row)
        mouseClick(row)
        compare(win.page, hit.page)
        compare(win.query, "")
    }

    function test_search_matches_words_in_any_order_and_page_names() {
        const { win } = make()
        win.query = "brightness volume"
        verify(win.results.some(r => r.pageTitle === "Alerts" && r.label.indexOf("Volume and brightness") === 0))
        // A page's name counts as part of each of its settings.
        win.query = "weather fahrenheit"
        verify(win.results.length > 0)
        verify(win.results.every(r => r.pageTitle === "Weather"))
    }

    function test_search_nothing_matches() {
        const { win } = make()
        win.query = "zzqx"
        compare(win.results.length, 0)
        verify(findChild(win.contentItem, "searchEmpty").visible)
        // One letter isn't a search yet.
        win.query = "a"
        compare(win.results.length, 0)
        verify(!findChild(win.contentItem, "searchEmpty").visible)
    }

    function test_search_enter_opens_first_result() {
        const { win } = make()
        const field = findChild(win.contentItem, "settingsSearch")
        mouseClick(field)
        win.query = "tour"
        verify(win.results.length > 0)
        const first = win.results[0]
        keyClick(Qt.Key_Return)
        compare(win.page, first.page)
    }

    function test_cover_tint_switch() {
        const { prefs, win } = make()
        win.page = 0
        findChild(win, "advancedAppearance").expanded = true
        const box = findChild(win.contentItem, "coverTint")
        verify(box.checked)
        clickInPage(win, box)
        compare(prefs.style.coverTint, false)
    }

    function test_theme_settings() {
        const { prefs, win } = make()
        win.page = 0
        findChild(win, "advancedAppearance").expanded = true
        const picker = findChild(win.contentItem, "themePicker")
        compare(picker.currentValue, "dark")
        prefs.style.theme = "light"
        compare(picker.currentValue, "light")
        // The tests share one settings file; start from the defaults.
        prefs.style.translucent = false
        prefs.style.opacity = -1
        const box = findChild(win.contentItem, "translucent")
        verify(!box.checked)
        // Blur only matters once the island lets something show through.
        verify(!box.enabled)
        prefs.style.opacity = 70
        verify(box.enabled)
        clickInPage(win, box)
        compare(prefs.style.translucent, true)
    }

    function test_island_colour_and_opacity() {
        const { prefs, win } = make()
        win.page = 0
        findChild(win, "advancedAppearance").expanded = true
        prefs.style.color = ""
        verify(findChild(win.contentItem, "islandColor0").current)
        clickInPage(win, findChild(win.contentItem, "islandColor3"))
        compare(prefs.style.color, "#0b1f33")
        verify(findChild(win.contentItem, "islandColor3").current)
        clickInPage(win, findChild(win.contentItem, "islandColor0"))
        compare(prefs.style.color, "")
        // Opacity: unset shows 100%, or the old see-through 78%.
        prefs.style.opacity = -1
        prefs.style.translucent = false
        compare(findChild(win.contentItem, "islandOpacity").value, 100)
        prefs.style.translucent = true
        compare(findChild(win.contentItem, "islandOpacity").value, 78)
        // Without KWin's blur settings passed in, the strength row stays hidden.
        compare(findChild(win.contentItem, "blurStrength").visible, false)
    }

    function test_holiday_settings() {
        const { prefs, win } = make()
        win.page = 4
        const picker = findChild(win.contentItem, "holidayCountry")
        prefs.calendar.holidays = "auto"
        compare(picker.currentValue, "auto")
        prefs.calendar.holidays = "indian"
        compare(picker.currentText, "India")
        prefs.calendar.holidays = ""
        compare(picker.currentText, "None")
        compare(findChild(win.contentItem, "observances").enabled, false)
        prefs.calendar.holidays = "usa"
        compare(findChild(win.contentItem, "observances").enabled, true)
        prefs.calendar.holidays = "auto"
    }
}
