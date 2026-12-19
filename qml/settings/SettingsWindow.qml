import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "settingsIndex.js" as Index
import "../logic.js" as L
import ".." as IslandUI
import "components"

FocusScope {
    id: win

    required property var prefs
    property var calendar: null
    // The AppConfig singleton; passed in so the window also loads without the C++ module (tests).
    property var appConfig: null
    // BlurSettings: KWin's blur strength. Passed in, like appConfig, so tests load without it.
    property var blur: null
    property var smart: null
    property string shortcutStatus: ""
    property var searchBackend: null
    property var updater: null
    property string searchShortcut: ""
    signal tourRequested()
    signal widgetRequested(string name)

    signal backRequested()
    signal closeRequested()
    property int weatherCode: -1
    property string weatherKind: ""
    property real weatherTemperature: NaN
    property var audioBands: []
    property bool audioPlaying: false
    readonly property bool effectsPreviewVisible: visible && (pageLoader.item?.effectsPreviewVisible ?? false)
    readonly property alias contentItem: shell
    focus: true
    Keys.onEscapePressed: win.closeRequested()

    property var islandTheme: null
    readonly property var themeModel: islandTheme ?? standaloneTheme
    IslandUI.IslandTheme {
        id: standaloneTheme
        store: win.prefs.islandStyle
        legacy: win.prefs.style
        motionAllowed: !win.prefs.character.reducedMotion
    }
    property string performanceState: ""
    readonly property SettingsTheme design: visualDesign
    SettingsTheme {
        id: visualDesign
        light: win.prefs.style.theme === "light"
            || (win.prefs.style.theme === "system" && win.islandTheme?.systemLight === true)
        accent: win.themeModel.overrides[win.themeModel.key]?.accent ?? win.prefs.style.accent
    }
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.backgroundColor: design.canvas
    Kirigami.Theme.textColor: design.ink
    Kirigami.Theme.highlightColor: design.accent
    palette.window: design.canvas
    palette.windowText: design.ink
    palette.text: design.ink
    palette.base: design.control
    palette.alternateBase: design.card
    palette.button: design.control
    palette.buttonText: design.ink
    palette.placeholderText: design.secondary
    palette.highlight: design.accent

    readonly property var calendarUrls: L.toList(prefs.calendar.icsUrls)
    readonly property var disabledUrls: L.toList(prefs.calendar.disabled)
    readonly property var lyricSourcesOff: L.toList(prefs.behaviour.lyricSourcesOff)
    readonly property var knownApps: L.parseKnownApps(prefs.history.known)
    readonly property var offApps: L.toList(prefs.history.off)
    readonly property var urgentApps: L.toList(prefs.fullScreen.urgent)

    function toggled(list, item, on) {
        const rest = list.filter(x => x !== item)
        return on ? rest.concat([item]) : rest
    }

    property int page: 0

    readonly property var sizeProfiles: [
        { idleWidth: 155, height: 28, compactWidth: 220, musicWidth: 250, musicHeight: 28,
          panelWidth: 680, panelHeight: 480, radius: 10, spacing: 4, iconSize: 13, textSize: 11 },
        { idleWidth: 180, height: 32, compactWidth: 260, musicWidth: 0, musicHeight: 0,
          panelWidth: 860, panelHeight: 0, radius: 12, spacing: 6, iconSize: 15, textSize: 12 },
        { idleWidth: 245, height: 44, compactWidth: 360, musicWidth: 420, musicHeight: 44,
          panelWidth: 860, panelHeight: 660, radius: 19, spacing: 10, iconSize: 19, textSize: 15 }
    ]
    readonly property var animationProfiles: [
        { openingDelay: 210, collapseDelay: 550, expandDuration: 400, shrinkDuration: 380, motionIntensity: 100 },
        { openingDelay: 110, collapseDelay: 350, expandDuration: 240, shrinkDuration: 240, motionIntensity: 100 },
        { openingDelay: 55, collapseDelay: 210, expandDuration: 150, shrinkDuration: 120, motionIntensity: 100 }
    ]
    readonly property int sizePreset: matchingPreset(prefs.shape, sizeProfiles)
    readonly property int animationPreset: matchingPreset(prefs.behaviour, animationProfiles)

    function matchingPreset(group, profiles) {
        return profiles.findIndex(profile => Object.keys(profile).every(key => group[key] === profile[key]))
    }

    function applyPreset(group, profile) {
        for (const key of Object.keys(profile))
            group[key] = profile[key]
    }

    property string query: ""
    readonly property var results: searchFor(query)
    readonly property var groups: [
        { label: qsTr("Appearance"), icon: "palette", sections: [0, 7] },
        { label: qsTr("Layout"), icon: "layers", sections: [12] },
        { label: qsTr("Behaviour"), icon: "cursor", sections: [9, 3, 1] },
        { label: qsTr("Widgets"), icon: "grid", sections: [5, 4, 14, 15, 2, 10, 6] },
        { label: qsTr("Performance"), icon: "gauge", sections: [13] },
        { label: qsTr("General"), icon: "general", sections: [8] },
        { label: qsTr("Updates"), icon: "updates", sections: [11] }
    ]
    readonly property var sections: [
        [qsTr("Visual styles"), "Appearance"], [qsTr("Interaction and animation"), "Interaction"],
        [qsTr("Alerts"), "Notifications"], [qsTr("Idle"), "Idle"], [qsTr("Calendar"), "Calendar"],
        [qsTr("Weather"), "WeatherSettings"], [qsTr("Character"), "Character"], [qsTr("Effects"), "Effects"],
        [qsTr("General"), "General"], [qsTr("Smart Behavior"), "Smart"], [qsTr("Search"), "Search"],
        [qsTr("Updates"), "Updates"], [qsTr("Island Shell"), "Layout"], [qsTr("Performance"), "Performance"],
        [qsTr("Music"), "Music"], [qsTr("Timer"), "Timer"]
    ]
    readonly property int groupIndex: Math.max(0, groups.findIndex(group => group.sections.includes(page)))
    readonly property var currentSections: groups[groupIndex].sections
    readonly property alias activePage: pageLoader.item
    property string revealLabel: ""
    property bool revealAdvanced: false
    property var markedItem: null

    function searchFor(input) {
        const words = input.toLowerCase().trim().split(/\s+/)
        if (input.trim().length < 2)
            return []
        const found = []
        for (const group of groups) {
            for (const index of group.sections) {
                const section = sections[index][0]
                const labels = index === group.sections[0] ? [group.label, section] : [section]
                for (const label of new Set(labels.concat(Index.labels[index] || []))) {
                    const value = label.toLowerCase()
                    const canonical = (value + " " + section.toLowerCase())
                    const terms = Object.keys(Index.synonyms).filter(key => canonical.includes(key))
                    const search = canonical + " " + terms.map(key => Index.synonyms[key]).join(" ")
                    if (words.every(word => search.includes(word)))
                        found.push({label, page: index, pageTitle: section,
                                    rank: value === words.join(" ") ? 0 : words.every(word => value.includes(word)) ? 1 : 2})
                }
            }
        }
        return found.sort((a, b) => a.rank - b.rank).slice(0, 40)
    }

    function reveal(result) {
        query = ""
        revealAdvanced = true
        revealLabel = result.label
        page = result.page
        Qt.callLater(highlightResult)
    }

    function locate(item, label) {
        if (!item || !item.visible)
            return null
        if (typeof item.text === "string" && item.text.replace(/:$/, "").replace(/&/g, "") === label)
            return item
        for (const child of item.children) {
            const found = locate(child, label)
            if (found)
                return found
        }
        return null
    }

    function highlightResult() {
        if (!activePage || !revealLabel)
            return
        const pane = activePage.contentItem
        const target = locate(pane.contentItem, revealLabel)
        if (target) {
            const point = target.mapToItem(pane.contentItem, 0, 0)
            pane.contentY = Math.max(0, Math.min(point.y - 28, pane.contentHeight - pane.height))
            markedItem = target
            flashTimer.restart()
        }
        revealLabel = ""
    }

    Rectangle {
        id: shell
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(win.design.canvas,Qt.alpha(win.design.accent,0.10)) }
            GradientStop { position: 1; color: win.design.canvas }
        }
        radius: 16
        clip: true
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.max(6, Math.min(16, shell.width / 45))
            spacing: 10
            SettingsHeader { win: shell.parent }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 14
                SettingsSidebar {
                    Layout.fillHeight: true
                    narrow: shell.width < 630 || shell.height < 330
                    Layout.preferredWidth: narrow ? 44 : 155
                    theme: win.design
                    groups: win.groups
                    current: win.groupIndex
                    version: win.updater?.currentVersion || Qt.application.version || "—"
                    platform: win.updater?.platform || "Linux"
                    onSelected: index => { win.query = ""; win.revealAdvanced = false; win.page = win.groups[index].sections[0] }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8
                    Flow {
                        id: sectionPicker
                        visible: win.query.trim().length < 2 && win.currentSections.length > 1
                        Layout.fillWidth: true
                        Layout.preferredHeight: childrenRect.height
                        spacing: 4
                        Repeater {
                            model: win.currentSections
                            QQC.AbstractButton {
                                id: section
                                required property int modelData
                                text: win.sections[modelData][0]
                                checked: win.page === modelData
                                hoverEnabled: true
                                implicitWidth: label.implicitWidth + 18
                                implicitHeight: 30
                                onClicked: win.page = modelData
                                contentItem: Text {
                                    id: label
                                    text: section.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    font.pixelSize: 12
                                    font.bold: section.checked
                                    color: section.checked ? win.design.selectedText : win.design.ink
                                }
                                background: Rectangle {
                                    radius: 15
                                    color: section.checked ? win.design.selection : section.hovered ? win.design.control : win.design.sidebar
                                    border.color: section.checked || section.visualFocus ? win.design.accent : win.design.line
                                    Behavior on color { enabled: !win.prefs.character.reducedMotion; ColorAnimation { duration: 160 } }
                                }
                            }
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Loader {
                            id: pageLoader
                            anchors.fill: parent
                            visible: win.query.trim().length < 2
                            onLoaded: {
                                if (!win.prefs.character.reducedMotion && win.islandTheme?.motionAllowed !== false)
                                    fade.restart()
                                Qt.callLater(win.highlightResult)
                            }
                            NumberAnimation on opacity {
                                id: fade
                                running: false
                                from: 0.35
                                to: 1
                                duration: 175
                                easing.type: Easing.OutCubic
                            }
                        }
                        QQC.Label {
                            objectName: "searchEmpty"
                            anchors.centerIn: parent
                            visible: !pageLoader.visible && win.results.length === 0
                            text: qsTr("Nothing matches.")
                        }
                        ListView {
                            objectName: "searchResults"
                            anchors.fill: parent
                            visible: !pageLoader.visible && win.results.length > 0
                            clip: true
                            spacing: 4
                            model: win.results
                            QQC.ScrollBar.vertical: QQC.ScrollBar {}
                            delegate: QQC.ItemDelegate {
                                required property var modelData
                                required property int index
                                objectName: "searchResult" + index
                                width: ListView.view.width - 8
                                contentItem: Column {
                                    QQC.Label { width: parent.width; text: modelData.label; wrapMode: Text.Wrap }
                                    QQC.Label { text: modelData.pageTitle; color: win.design.secondary }
                                }
                                onClicked: win.reveal(modelData)
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: !!win.markedItem && pageLoader.visible
            x: win.markedItem?.mapToItem(shell, 0, 0).x ?? 0
            y: win.markedItem?.mapToItem(shell, 0, 0).y ?? 0
            width: win.markedItem?.width ?? 0
            height: win.markedItem?.height ?? 0
            color: "transparent"
            radius: 5
            border.color: win.design.accent
            border.width: 2
            z: 2
        }
    }

    Timer { id: flashTimer; interval: 1300; onTriggered: win.markedItem = null }
    function loadPage() {
        markedItem = null
        const section = sections[page] ?? sections[0]
        pageLoader.setSource("pages/" + section[1] + "Page.qml", {win: win})
    }
    onPageChanged: if (prepared) loadPage()
    property bool prepared: false
    Component.onCompleted: {
        prepared = true
        loadPage()
    }
}
