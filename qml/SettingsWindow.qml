import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import "characters.js" as C
import QtCore
import org.kde.kirigami as Kirigami
import "logic.js" as L

FocusScope {
    id: win

    required property var prefs
    property bool lightTheme: prefs.style.theme === "light"
    readonly property bool windows: Qt.platform.os === "windows"
    readonly property bool lightControls: windows && lightTheme
    readonly property color surface: lightControls ? "#f5f6f9" : "#09090a"
    readonly property color cardSurface: lightControls ? "#ffffff" : "#18181b"
    readonly property color foregroundInk: lightControls ? "#202126" : "#f4f4f6"
    property var calendar: null
    // The AppConfig singleton; passed in so the window also loads without the C++ module (tests).
    property var appConfig: null
    property var updater: null
    property var smart: null
    property string shortcutStatus: ""
    property var searchBackend: null
    property string searchShortcut: ""
    // BlurSettings: KWin's blur strength. Passed in, like appConfig, so tests load without it.
    property var blur: null
    signal tourRequested()

    signal backRequested()
    signal closeRequested()
    property string weatherKind: ""
    property real weatherTemperature: NaN
    property var audioBands: []
    property bool audioPlaying: false
    readonly property bool effectsPreviewVisible: visible && effectsSample.visible && effectsSample.drawCharacter
    readonly property alias contentItem: shell
    focus: true
    Keys.onEscapePressed: win.closeRequested()

    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.backgroundColor: lightControls ? cardSurface : "#121214"
    Kirigami.Theme.textColor: win.foregroundInk
    Kirigami.Theme.highlightColor: prefs.style.accent
    palette.window: lightControls ? surface : "#080809"
    palette.windowText: win.foregroundInk
    palette.text: win.foregroundInk
    palette.base: lightControls ? "#eef0f4" : "#232326"
    palette.alternateBase: lightControls ? "#dfe5ef" : "#303034"
    palette.button: lightControls ? "#e5e9f1" : "#252528"
    palette.buttonText: win.foregroundInk
    palette.accent: prefs.style.accent
    palette.highlight: prefs.style.accent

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
    property int citySearchId: 0

    // Search: matches the text of every label, switch, check box and button on the pages.
    property string query: ""
    // Filled when the query changes, not as a binding: the labels' text isn't bindable from here.
    property var results: []
    onQueryChanged: results = query.trim().length >= 2 ? searchFor(query) : []
    function searchFor(q) {
        const words = q.toLowerCase().trim().split(/\s+/)
        const out = []
        const seen = {}
        for (let i = 0; i < stack.children.length; ++i) {
            const pg = stack.children[i]
            collectText(pg, i, pg.title, words, out, seen)
        }
        return out.slice(0, 40)
    }
    function collectText(item, pageIndex, pageTitle, words, out, seen) {
        // Text fields hold what the user typed, not a setting's name.
        const editable = item.cursorPosition !== undefined
        if (!editable && typeof item.text === "string" && item.text.length > 1 && item.objectName !== "searchSkip") {
            const label = item.text.replace(/:$/, "").replace(/&/g, "")
            const hay = (label + " " + pageTitle).toLowerCase()
            const key = pageIndex + "|" + label
            if (!seen[key] && label !== pageTitle && words.every(w => hay.includes(w))) {
                seen[key] = true
                out.push({ label: label, page: pageIndex, pageTitle: pageTitle, item: item })
            }
        }
        for (let c = 0; c < item.children.length; ++c)
            collectText(item.children[c], pageIndex, pageTitle, words, out, seen)
    }
    // Opens a result's page, scrolls it into view and flashes it.
    function reveal(r) {
        query = ""
        page = r.page
        const pg = stack.children[r.page]
        Qt.callLater(() => {
            const flick = pg.contentItem
            const p = r.item.mapToItem(flick.contentItem, 0, 0)
            flick.contentY = Math.max(0, Math.min(p.y - 40, flick.contentHeight - flick.height))
            const q = r.item.mapToItem(win.contentItem, 0, 0)
            flash.x = q.x - 6
            flash.y = q.y - 4
            flash.width = r.item.width + 12
            flash.height = r.item.height + 8
            flash.target = r.item
            flashAnim.restart()
        })
    }
    readonly property var pages: [
            { label: "Appearance", shortLabel: "Ap", icon: "preferences-desktop-theme-global" },
            { label: "Behaviour", shortLabel: "Be", icon: "preferences-system-windows-behavior" },
            { label: "Alerts", shortLabel: "Al", icon: "preferences-desktop-notification" },
            { label: "Idle", shortLabel: "Id", icon: "preferences-desktop-screensaver" },
            { label: "Calendar", shortLabel: "Ca", icon: "view-calendar" },
            { label: "Weather", shortLabel: "We", icon: "weather-few-clouds" },
            { label: "Character", shortLabel: "Ch", icon: "face-smile" },
            { label: "Effects", shortLabel: "Ef", icon: "preferences-desktop-effects" },
            { label: "General", shortLabel: "Ge", icon: "preferences-system" },
            { label: qsTr("Smart Behavior"), shortLabel: "Sm", icon: "preferences-system-windows-behavior" },
            { label: qsTr("Search"), shortLabel: "Se", icon: "system-search" },
            { label: qsTr("Updates"), shortLabel: "Up", icon: "system-software-update" }
    ]

    readonly property var windowsNavigation: [
        qsTr("Personalization"), 0, 6, 7,
        qsTr("Interaction"), 1, 9, 2, 3,
        qsTr("Services"), 4, 5, 10,
        qsTr("System"), 8, 11
    ]
    readonly property var windowsIcons: ["appearance", "behaviour", "alerts", "idle", "calendar",
        "weather", "character", "effects", "general", "smart", "search", "updates"]

    Rectangle {
        id: shell
        anchors.fill: parent
        color: win.surface
        radius: 16
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 9

            RowLayout {
                Layout.fillWidth: true
                PillButton {
                    objectName: "settingsBack"
                    text: qsTr("Back")
                    icon.name: win.windows ? "" : "go-previous"
                    icon.source: win.windows ? "qrc:/windows-icons/back.svg" : ""
                    onClicked: win.backRequested()
                }
                QQC.Label {
                    Layout.fillWidth: true
                    text: qsTr("Settings")
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Kirigami.SearchField {
                    id: search
                    objectName: "settingsSearch"
                    Layout.preferredWidth: Math.min(290, shell.width * 0.45)
                    placeholderText: qsTr("Search settings")
                    text: win.query
                    background: Rectangle {
                        radius: height / 2
                        color: win.lightControls ? win.palette.base : "#222225"
                        border.width: search.activeFocus ? 1 : 0
                        border.color: win.prefs.style.accent
                    }
                    onTextChanged: win.query = text
                    Keys.onReturnPressed: if (win.results.length) win.reveal(win.results[0])
                    Keys.onEscapePressed: win.closeRequested()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: shell.width < 530 ? 42 : win.windows ? 154 : 124
                    color: win.lightControls ? win.cardSurface : "#171719"
                    radius: 12
                    Column {
                        id: nav
                        visible: !win.windows
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 2
                        Repeater {
                            model: win.pages
                            PillButton {
                                required property var modelData
                                required property int index
                                width: nav.width
                                height: Math.max(20, Math.min(37, (nav.height - 16) / win.pages.length))
                                text: nav.width > 70 ? modelData.label : modelData.shortLabel
                                Accessible.name: modelData.label
                                QQC.ToolTip.visible: hovered && nav.width <= 70
                                QQC.ToolTip.text: modelData.label
                                icon.name: nav.width > 70 ? modelData.icon : ""
                                primary: win.page === index && win.query.trim().length < 2
                                quiet: true
                                onClicked: { win.query = ""; win.page = index }
                            }
                        }
                    }
                    QQC.ScrollView {
                        anchors.fill: parent
                        anchors.margins: 4
                        visible: win.windows
                        clip: true
                        contentWidth: availableWidth
                        Column {
                            width: parent.width
                            spacing: 2
                            Repeater {
                                model: win.windowsNavigation
                                delegate: Item {
                                    id: entry
                                    required property var modelData
                                    readonly property bool heading: typeof modelData === "string"
                                    readonly property var category: heading ? null : win.pages[modelData]
                                    width: parent.width
                                    height: heading ? (width > 70 ? 21 : 6) : 29
                                    QQC.Label {
                                        visible: entry.heading && entry.width > 70
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: entry.heading ? entry.modelData : ""
                                        color: win.palette.placeholderText
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    PillButton {
                                        visible: !entry.heading
                                        anchors.fill: parent
                                        text: width > 70 ? entry.category?.label ?? "" : ""
                                        Accessible.name: entry.category?.label ?? ""
                                        QQC.ToolTip.visible: hovered && width <= 70
                                        QQC.ToolTip.text: Accessible.name
                                        icon.source: entry.heading ? "" : "qrc:/windows-icons/" + win.windowsIcons[entry.modelData] + ".svg"
                                        icon.width: 20
                                        icon.height: 20
                                        alignContentLeft: width > 70
                                        checked: win.page === entry.modelData && win.query.trim().length < 2
                                        quiet: true
                                        onClicked: { win.query = ""; win.page = entry.modelData }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    color: win.cardSurface
                    radius: 12
                    clip: true

                    QQC.Label {
                        objectName: "searchEmpty"
                        anchors.centerIn: parent
                        visible: win.query.trim().length >= 2 && win.results.length === 0
                        text: qsTr("Nothing matches.")
                    }
                    ListView {
                        objectName: "searchResults"
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: win.query.trim().length >= 2 && win.results.length > 0
                        clip: true
                        model: win.results
                        QQC.ScrollBar.vertical: QQC.ScrollBar {}
                        delegate: QQC.ItemDelegate {
                            required property var modelData
                            required property int index
                            objectName: "searchResult" + index
                            width: ListView.view.width - 8
                            contentItem: Column {
                                QQC.Label {
                                    width: parent.width
                                    text: modelData.label
                                    wrapMode: Text.Wrap
                                }
                                QQC.Label {
                                    text: modelData.pageTitle
                                    opacity: 0.7
                                }
                            }
                            onClicked: win.reveal(modelData)
                        }
                    }

                    StackLayout {
                        id: stack
                        anchors.fill: parent
                        anchors.margins: 8
                        visible: win.query.trim().length < 2
                        currentIndex: win.page
            Page {
                id: appearancePage
                title: "Appearance"
                Rectangle {
                    id: appearancePreview
                    Layout.fillWidth: true
                    implicitHeight: Math.max(82, win.prefs.shape.height + (win.prefs.shape.musicHeight || win.prefs.shape.height) + 22)
                    radius: 11
                    color: "#222225"
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        width: parent.width
                        MiniPill {
                            anchors.horizontalCenter: parent.horizontalCenter
                            style: win.prefs.character.style
                            responsive: true
                            drawCharacter: appearancePage.inViewport(appearancePreview.y, appearancePreview.height)
                        }
                        MiniPill {
                            anchors.horizontalCenter: parent.horizontalCenter
                            style: win.prefs.character.style
                            responsive: true
                            drawCharacter: appearancePage.inViewport(appearancePreview.y, appearancePreview.height)
                            music: true
                        }
                    }
                }
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: lookGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Style:"
                        text: "Notch, joined to the top edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "notch"
                        onToggled: win.prefs.style.look = "notch"
                    }
                    QQC.RadioButton {
                        text: "Pill, floating below the edge"
                        QQC.ButtonGroup.group: lookGroup
                        checked: win.prefs.style.look === "pill"
                        onToggled: win.prefs.style.look = "pill"
                    }
                    SegmentedPills {
                        Kirigami.FormData.label: qsTr("Compact layout:")
                        namePrefix: "compactLayout-"
                        options: [
                            { key: "classic", label: qsTr("Classic") },
                            { key: "minimal", label: qsTr("Minimal") },
                            { key: "centered", label: qsTr("Centered character") }
                        ]
                        selectedKey: win.prefs.style.compactLayout
                        onSelected: key => win.prefs.style.compactLayout = key
                    }
                    Flow {
                        Layout.fillWidth: true
                        Kirigami.FormData.label: "Accent colour:"
                        spacing: 8
                        Repeater {
                            model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93"]
                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool current: win.prefs.style.accent.toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                color: modelData
                                border.width: current ? 3 : 0
                                border.color: Kirigami.Theme.textColor
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.accent = parent.modelData
                                }
                            }
                        }

                    }
                    ColourField {
                        Kirigami.FormData.label: qsTr("Custom accent")
                        value: win.prefs.style.accent
                        onEdited: color => win.prefs.style.accent = color
                    }
                    QQC.CheckBox {
                        objectName: "coverTint"
                        text: "Tint music controls with the cover's colour"
                        checked: win.prefs.style.coverTint
                        onToggled: win.prefs.style.coverTint = checked
                    }
                    QQC.ComboBox {
                        objectName: "themePicker"
                        Kirigami.FormData.label: "Colours:"
                        textRole: "label"
                        valueRole: "key"
                        model: [{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma" }]
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.style.theme))
                        onActivated: win.prefs.style.theme = currentValue
                    }
                    Flow {
                        Layout.fillWidth: true
                        Kirigami.FormData.label: "Island colour:"
                        spacing: 8
                        Repeater {
                            model: ["", "#000000", "#1c1c1e", "#0b1f33", "#1e1033", "#0f2a1d", "#2a1512", "#f2f2f7", "#fff4dc"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                objectName: "islandColor" + index
                                readonly property bool current: (win.prefs.style.color || "").toLowerCase() === modelData
                                width: 26
                                height: 26
                                radius: 13
                                // The first one is the theme's own colour, shown half dark, half light.
                                color: modelData || "#000000"
                                border.width: current ? 3 : 1
                                border.color: current ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                                Rectangle {
                                    visible: parent.modelData === ""
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: parent.border.width
                                    width: parent.width / 2 - parent.border.width
                                    height: parent.height - 2 * parent.border.width
                                    radius: height / 2
                                    color: "#f2f2f7"
                                }
                                QQC.ToolTip.visible: swatchArea.containsMouse
                                QQC.ToolTip.text: modelData === "" ? "The theme's colour" : modelData
                                MouseArea {
                                    id: swatchArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.prefs.style.color = parent.modelData
                                }
                            }
                        }

                    }
                    ColourField {
                        Kirigami.FormData.label: qsTr("Custom pill colour")
                        value: win.prefs.style.color
                        onEdited: color => win.prefs.style.color = color
                    }
                    SliderRow {
                        objectName: "islandOpacity"
                        Kirigami.FormData.label: "Opacity:"
                        from: 20; to: 100; suffix: "%"
                        value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
                        onMoved: v => win.prefs.style.opacity = v
                    }
                    QQC.CheckBox {
                        objectName: "translucent"
                        text: "Blur what shows through"
                        enabled: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) < 100
                        checked: win.prefs.style.translucent
                        onToggled: {
                            // Old configs have no opacity yet; keep the one they see instead of letting it follow this box.
                            if (win.prefs.style.opacity < 0)
                                win.prefs.style.opacity = L.islandOpacity(-1, win.prefs.style.translucent)
                            win.prefs.style.translucent = checked
                        }
                    }
                    SliderRow {
                        objectName: "blurStrength"
                        Kirigami.FormData.label: "Blur strength:"
                        visible: win.blur !== null
                        enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
                        from: 1; to: 15; suffix: ""
                        value: win.blur ? win.blur.strength : 12
                        onMoved: v => win.blur.strength = v
                    }
                    QQC.Label {
                        visible: win.blur !== null
                        Layout.maximumWidth: 380
                        wrapMode: Text.WordWrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                        text: win.blur && win.blur.effect === "" ? "No blur effect is running in KWin."
                            : "KWin has one blur strength for every window, so this changes the blur everywhere"
                              + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)." : ".")
                    }
                    QQC.CheckBox {
                        objectName: "liveBars"
                        text: "Level bars follow the sound"
                        checked: win.prefs.style.liveBars
                        onToggled: win.prefs.style.liveBars = checked
                    }
                    Item { Kirigami.FormData.isSection: true }
                    Presets {
                        Kirigami.FormData.label: qsTr("Size preset")
                        options: ["Compact", "Standard", "Large"]
                        selectedIndex: win.sizePreset
                        onChosen: index => win.applyPreset(win.prefs.shape, win.sizeProfiles[index])
                    }
                    SliderRow {
                        objectName: "musicWidth"
                        Kirigami.FormData.label: qsTr("Music pill width")
                        from: 0; to: 660; suffix: " px"
                        value: win.prefs.shape.musicWidth
                        onMoved: v => win.prefs.shape.musicWidth = v
                    }
                    SliderRow {
                        objectName: "musicHeight"
                        Kirigami.FormData.label: qsTr("Music pill height")
                        from: 24; to: 64; suffix: " px"
                        value: win.prefs.shape.musicHeight || win.prefs.shape.height
                        onMoved: v => win.prefs.shape.musicHeight = v
                    }
                    SliderRow {
                        objectName: "panelWidth"
                        Kirigami.FormData.label: qsTr("Expanded panel width")
                        from: 580; to: 860; suffix: " px"
                        value: win.prefs.shape.panelWidth
                        onMoved: v => win.prefs.shape.panelWidth = v
                    }
                    SliderRow {
                        objectName: "panelHeight"
                        Kirigami.FormData.label: qsTr("Expanded panel height")
                        from: 420; to: 720; suffix: " px"
                        value: win.prefs.shape.panelHeight || 580
                        onMoved: v => win.prefs.shape.panelHeight = v
                    }
                    SliderRow {
                        objectName: "topGap"
                        Kirigami.FormData.label: qsTr("Distance from top")
                        from: 0; to: 72; suffix: " px"
                        value: win.prefs.shape.topGap >= 0 ? win.prefs.shape.topGap : win.prefs.style.look === "pill" ? 6 : 0
                        onMoved: v => win.prefs.shape.topGap = v
                    }
                    SliderRow {
                        objectName: "spacing"
                        Kirigami.FormData.label: qsTr("Element spacing")
                        from: 3; to: 20; suffix: " px"
                        value: win.prefs.shape.spacing
                        onMoved: v => win.prefs.shape.spacing = v
                    }
                    SliderRow {
                        objectName: "iconSize"
                        Kirigami.FormData.label: qsTr("Icon size")
                        from: 10; to: 24; suffix: " px"
                        value: win.prefs.shape.iconSize
                        onMoved: v => win.prefs.shape.iconSize = v
                    }
                    SliderRow {
                        objectName: "textSize"
                        Kirigami.FormData.label: qsTr("Text size")
                        from: 9; to: 20; suffix: " px"
                        value: win.prefs.shape.textSize
                        onMoved: v => win.prefs.shape.textSize = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Height:"
                        from: 24; to: 64; suffix: " px"
                        value: win.prefs.shape.height
                        onMoved: v => win.prefs.shape.height = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Width when empty:"
                        from: 100; to: 320; suffix: " px"
                        value: win.prefs.shape.idleWidth
                        onMoved: v => win.prefs.shape.idleWidth = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Width with music or timer:"
                        from: 160; to: 560; suffix: " px"
                        value: win.prefs.shape.compactWidth
                        onMoved: v => win.prefs.shape.compactWidth = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Corner roundness:"
                        from: 0; to: 20; suffix: " px"
                        value: win.prefs.shape.radius
                        onMoved: v => win.prefs.shape.radius = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Curves at the top:"
                        enabled: win.prefs.style.look === "notch"
                        from: 0; to: 16; suffix: " px"
                        value: win.prefs.shape.ears
                        onMoved: v => win.prefs.shape.ears = v
                    }
                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        Kirigami.FormData.label: "Top of the open panel:"
                        text: "Time"
                        checked: win.prefs.panel.time
                        onToggled: win.prefs.panel.time = checked
                    }
                    QQC.CheckBox {
                        text: "Date"
                        checked: win.prefs.panel.date
                        onToggled: win.prefs.panel.date = checked
                    }
                }
            }
            Page {
                id: behaviourPage
                title: "Behaviour"
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 89
                    radius: 11
                    color: "#222225"
                    id: behaviourPreview
                    HoverHandler { id: motionHover }
                    property bool expanded: false
                    Timer {
                        running: motionHover.hovered && !parent.expanded && win.prefs.behaviour.openOnHover
                        interval: win.prefs.behaviour.openingDelay
                        onTriggered: parent.expanded = true
                    }
                    Timer {
                        running: !motionHover.hovered && parent.expanded
                        interval: win.prefs.behaviour.collapseDelay
                        onTriggered: parent.expanded = false
                    }
                    MiniPill {
                        id: motionSample
                        drawCharacter: behaviourPage.inViewport(behaviourPreview.y, behaviourPreview.height)
                        readonly property int duration: win.prefs.character.reducedMotion || win.prefs.behaviour.motionIntensity === 0
                            ? 0 : (parent.expanded ? win.prefs.behaviour.expandDuration : win.prefs.behaviour.shrinkDuration)
                        readonly property var motionCurve: [0.20, Math.min(1, win.prefs.behaviour.motionIntensity / 100), 0.30, 1, 1, 1]
                        anchors.centerIn: parent
                        style: win.prefs.character.style
                        width: parent.expanded ? Math.min(parent.width - 22, 234) : 70
                        height: parent.expanded ? 61 : 30
                        animated: motionHover.hovered && !win.prefs.character.reducedMotion
                        Behavior on width { NumberAnimation { duration: motionSample.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motionSample.motionCurve } }
                        Behavior on height { NumberAnimation { duration: motionSample.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motionSample.motionCurve } }
                    }
                    QQC.Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        visible: !motionHover.hovered
                        text: qsTr("Hover to preview")
                        color: "#b8b8bf"
                        font.pixelSize: 10
                    }
                }
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.CheckBox {
                        text: "Automatically open the panel on hover"
                        checked: win.prefs.behaviour.openOnHover
                        onToggled: win.prefs.behaviour.openOnHover = checked
                    }
                    Presets {
                        Kirigami.FormData.label: qsTr("Animation preset")
                        options: ["Slow", "Normal", "Fast"]
                        selectedIndex: win.animationPreset
                        onChosen: index => win.applyPreset(win.prefs.behaviour, win.animationProfiles[index])
                    }
                    SliderRow {
                        objectName: "openingDelay"
                        Kirigami.FormData.label: qsTr("Opening delay")
                        from: 0; to: 1500; suffix: " ms"
                        value: win.prefs.behaviour.openingDelay
                        onMoved: v => win.prefs.behaviour.openingDelay = v
                    }
                    SliderRow {
                        objectName: "expandDuration"
                        Kirigami.FormData.label: qsTr("Expansion duration")
                        from: 0; to: 800; suffix: " ms"
                        value: win.prefs.behaviour.expandDuration
                        onMoved: v => win.prefs.behaviour.expandDuration = v
                    }
                    SliderRow {
                        objectName: "shrinkDuration"
                        Kirigami.FormData.label: qsTr("Collapse duration")
                        from: 0; to: 800; suffix: " ms"
                        value: win.prefs.behaviour.shrinkDuration
                        onMoved: v => win.prefs.behaviour.shrinkDuration = v
                    }
                    SliderRow {
                        objectName: "hoverSensitivity"
                        Kirigami.FormData.label: qsTr("Hover sensitivity")
                        from: 10; to: 100; suffix: "%"
                        value: win.prefs.behaviour.hoverSensitivity
                        onMoved: v => win.prefs.behaviour.hoverSensitivity = v
                    }
                    SliderRow {
                        objectName: "motionIntensity"
                        Kirigami.FormData.label: qsTr("Motion intensity")
                        from: 0; to: 150; suffix: "%"
                        value: win.prefs.behaviour.motionIntensity
                        onMoved: v => win.prefs.behaviour.motionIntensity = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Collapse delay:"
                        from: 100; to: 1500; suffix: " ms"
                        value: win.prefs.behaviour.collapseDelay
                        onMoved: v => win.prefs.behaviour.collapseDelay = v
                    }
                    QQC.CheckBox {
                        text: "Keep the island expanded while interacting"
                        checked: win.prefs.behaviour.keepWhileInteracting
                        onToggled: win.prefs.behaviour.keepWhileInteracting = checked
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Switch music and timer every:"
                        from: 3; to: 30; suffix: " s"
                        value: win.prefs.behaviour.cycleSeconds
                        onMoved: v => win.prefs.behaviour.cycleSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "After a swipe, hold for:"
                        from: 5; to: 60; suffix: " s"
                        value: win.prefs.behaviour.swipeHoldSeconds
                        onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Keep paused music for:"
                        from: 1; to: 60; suffix: " min"
                        value: win.prefs.behaviour.pausedMinutes
                        onMoved: v => win.prefs.behaviour.pausedMinutes = v
                    }
                    SettingCheck {
                        Kirigami.FormData.label: "Missing song covers:"
                        text: "Look up on iTunes (sends the artist and title to Apple)"
                        checked: win.prefs.behaviour.coverLookup
                        onToggled: win.prefs.behaviour.coverLookup = checked
                    }
                    SettingCheck {
                        objectName: "lyricsSwitch"
                        Kirigami.FormData.label: "Lyrics:"
                        text: "Show lyrics in the Music tab (sends the song to the sources below when shown)"
                        checked: win.prefs.behaviour.lyrics
                        onToggled: win.prefs.behaviour.lyrics = checked
                    }
                    QQC.CheckBox {
                        objectName: "pillLyricsSwitch"
                        text: "Show the line being sung in place of the title on the pill"
                        enabled: win.prefs.behaviour.lyrics
                        checked: win.prefs.behaviour.pillLyrics
                        onToggled: win.prefs.behaviour.pillLyrics = checked
                    }
                    Repeater {
                        model: L.lyricSources
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "lyricSource_" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Lyrics sources:" : ""
                            text: modelData.label + " (" + modelData.note + ")"
                            enabled: win.prefs.behaviour.lyrics
                            checked: !win.lyricSourcesOff.includes(modelData.key)
                            onToggled: win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, modelData.key, !checked)
                        }
                    }
                }
            }
            Page {
                title: "Alerts"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness (hides Plasma's box)" },
                            { key: "notifications", label: "Notifications (hides Plasma's popups)" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "meetings", label: "Join button for meetings" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "jobs", label: "Downloads and file copies" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Show alerts:" : ""
                            text: modelData.label
                            checked: win.prefs.show[modelData.key]
                            onToggled: win.prefs.show[modelData.key] = checked
                        }
                    }

                    // What still comes in front of a full-screen game or film.
                    Item { Kirigami.FormData.isSection: true }
                    Repeater {
                        model: [
                            { key: "levels", label: "Volume and brightness" },
                            { key: "jobs", label: "Downloads and file copies" },
                            { key: "privacy", label: "Microphone and camera in use" },
                            { key: "devices", label: "Bluetooth devices connecting" },
                            { key: "power", label: "Charger plugged in or out" },
                            { key: "allNotifications", label: "Show all notifications" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            required property int index
                            objectName: "fullScreen-" + modelData.key
                            Kirigami.FormData.label: index === 0 ? "Over full-screen apps:" : ""
                            text: modelData.label
                            checked: win.prefs.fullScreen[modelData.key]
                            onToggled: win.prefs.fullScreen[modelData.key] = checked
                        }
                    }
                    ColumnLayout {
                        Kirigami.FormData.label: "Urgent apps:"
                        spacing: 0
                        QQC.Label {
                            visible: win.knownApps.length === 0
                            text: "Apps show up here once they send a notification."
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.knownApps
                            delegate: RowLayout {
                                id: urgent
                                required property var modelData
                                QQC.CheckBox {
                                    id: urgentBox
                                    objectName: "urgentApp-" + urgent.modelData.key
                                    enabled: !win.prefs.fullScreen.allNotifications
                                    checked: win.urgentApps.includes(urgent.modelData.key)
                                    onToggled: win.prefs.fullScreen.urgent = win.toggled(win.urgentApps, urgent.modelData.key, checked)
                                }
                                Kirigami.Icon {
                                    enabled: urgentBox.enabled
                                    implicitWidth: Kirigami.Units.iconSizes.small
                                    implicitHeight: Kirigami.Units.iconSizes.small
                                    source: urgent.modelData.icon || "preferences-desktop-notification"
                                    fallback: "preferences-desktop-notification"
                                }
                                QQC.Label {
                                    enabled: urgentBox.enabled
                                    text: urgent.modelData.name
                                }
                            }
                        }
                    }

                    Item { Kirigami.FormData.isSection: true }
                    QQC.CheckBox {
                        objectName: "historySave"
                        Kirigami.FormData.label: "History:"
                        text: "Save notifications"
                        checked: win.prefs.history.save
                        onToggled: win.prefs.history.save = checked
                    }
                    QQC.ComboBox {
                        objectName: "historyDays"
                        Kirigami.FormData.label: "Keep them for:"
                        enabled: win.prefs.history.save
                        textRole: "label"
                        valueRole: "days"
                        readonly property var choices: [
                            { days: 1, label: "1 day" },
                            { days: 7, label: "7 days" },
                            { days: 30, label: "30 days" }
                        ]
                        model: choices
                        // indexOfValue() gives -1 before the model loads, so the index is found by hand.
                        currentIndex: Math.max(0, choices.findIndex(c => c.days === win.prefs.history.days))
                        onActivated: win.prefs.history.days = currentValue
                    }
                    // Switching a kind or an app off only stops new ones; what is saved stays.
                    Repeater {
                        model: [
                            { key: "system", label: "System" },
                            { key: "apps", label: "Apps" },
                            { key: "others", label: "Others" }
                        ]
                        delegate: ColumnLayout {
                            id: kind
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Save from:" : ""
                            spacing: 0
                            QQC.CheckBox {
                                objectName: "historyKind-" + kind.modelData.key
                                text: kind.modelData.label
                                enabled: win.prefs.history.save
                                checked: win.prefs.history[kind.modelData.key]
                                onToggled: win.prefs.history[kind.modelData.key] = checked
                            }
                            Repeater {
                                model: win.knownApps.filter(a => a.kind === kind.modelData.key)
                                delegate: RowLayout {
                                    id: app
                                    required property var modelData
                                    Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                                    QQC.CheckBox {
                                        id: appBox
                                        objectName: "historyApp-" + app.modelData.key
                                        enabled: win.prefs.history.save && win.prefs.history[kind.modelData.key]
                                        checked: !win.offApps.includes(app.modelData.key)
                                        onToggled: win.prefs.history.off = win.toggled(win.offApps, app.modelData.key, !checked)
                                    }
                                    Kirigami.Icon {
                                        enabled: appBox.enabled
                                        implicitWidth: Kirigami.Units.iconSizes.small
                                        implicitHeight: Kirigami.Units.iconSizes.small
                                        source: app.modelData.icon || "preferences-desktop-notification"
                                        fallback: "preferences-desktop-notification"
                                    }
                                    QQC.Label {
                                        enabled: appBox.enabled
                                        text: app.modelData.name
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Page {
                title: "Idle"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: idleGroup }
                    Repeater {
                        model: [
                            { key: "glances", label: "Glances" },
                            { key: "animation", label: "My animation" },
                            { key: "nothing", label: "Nothing" }
                        ]
                        delegate: QQC.RadioButton {
                            required property var modelData
                            required property int index
                            Kirigami.FormData.label: index === 0 ? "Idle mode:" : ""
                            text: modelData.label
                            QQC.ButtonGroup.group: idleGroup
                            checked: win.prefs.idle.mode === modelData.key
                            onToggled: win.prefs.idle.mode = modelData.key
                        }
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        Kirigami.FormData.label: "Glances:"
                        text: "Events starting in 30 minutes or less"
                        checked: win.prefs.idle.events
                        onToggled: win.prefs.idle.events = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Battery (warns at 15% or less)"
                        checked: win.prefs.idle.battery
                        onToggled: win.prefs.idle.battery = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Time"
                        checked: win.prefs.idle.time
                        onToggled: win.prefs.idle.time = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Weather"
                        checked: win.prefs.idle.weather
                        onToggled: win.prefs.idle.weather = checked
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "glances"
                        text: "Pending system updates"
                        checked: win.prefs.idle.updates
                        onToggled: win.prefs.idle.updates = checked
                    }
                    QQC.ComboBox {
                        id: artPicker
                        visible: win.prefs.idle.mode === "animation"
                        Kirigami.FormData.label: "Animation:"
                        readonly property string current: win.prefs.idle.animation || "builtin:aurora"
                        textRole: "label"
                        valueRole: "key"
                        model: [
                            { key: "builtin:aurora", label: "Aurora" },
                            { key: "builtin:wave", label: "Wave" },
                            { key: "builtin:fireflies", label: "Fireflies" },
                            { key: "builtin:cat", label: "Cat" },
                            { key: "file", label: "My own GIF or WebP…" }
                        ]
                        currentIndex: current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 4
                        onActivated: {
                            if (currentValue === "file")
                                fileBrowser.visible = !fileBrowser.visible
                            else
                                win.prefs.idle.animation = currentValue
                        }
                    }
                    RowLayout {
                        visible: win.prefs.idle.mode === "animation" && !artPicker.current.startsWith("builtin:")
                        Kirigami.FormData.label: "File:"
                        QQC.Label {
                            Layout.maximumWidth: 200
                            elide: Text.ElideMiddle
                            text: decodeURIComponent(artPicker.current.split("/").pop())
                        }
                        PillButton {
                            text: "Change…"
                            icon.name: win.windows ? "" : "document-open"
                            icon.source: win.windows ? "qrc:/windows-icons/folder.svg" : ""
                            onClicked: fileBrowser.visible = !fileBrowser.visible
                        }
                    }
                    QQC.Label {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Point at the island to see it play."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    QQC.CheckBox {
                        visible: win.prefs.idle.mode === "animation"
                        text: "Only play when the pointer is on the island"
                        checked: win.prefs.idle.animateOnHoverOnly
                        onToggled: win.prefs.idle.animateOnHoverOnly = checked
                    }
                    ColumnLayout {
                        id: fileBrowser
                        visible: false
                        onVisibleChanged: {
                            if (visible && String(animationFiles.folder) === "")
                                animationFiles.folder = StandardPaths.writableLocation(StandardPaths.HomeLocation)
                        }
                        FolderListModel {
                            id: animationFiles
                            nameFilters: ["*.gif", "*.webp"]
                            showDirsFirst: true
                        }
                        RowLayout {
                            PillButton {
                                text: qsTr("Up")
                                icon.name: win.windows ? "" : "go-up"
                                icon.source: win.windows ? "qrc:/windows-icons/up.svg" : ""
                                enabled: String(animationFiles.parentFolder) !== ""
                                onClicked: animationFiles.folder = animationFiles.parentFolder
                            }
                            QQC.Label {
                                Layout.fillWidth: true
                                text: decodeURIComponent(String(animationFiles.folder))
                                wrapMode: Text.WrapAnywhere
                            }
                        }
                        ListView {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(contentHeight, 180)
                            clip: true
                            model: animationFiles
                            QQC.ScrollBar.vertical: QQC.ScrollBar {}
                            delegate: QQC.ItemDelegate {
                                required property string fileName
                                required property url fileUrl
                                required property bool fileIsDir
                                width: ListView.view.width - 8
                                text: fileName
                                icon.name: win.windows ? "" : fileIsDir ? "folder" : "image-x-generic"
                                icon.source: win.windows ? (fileIsDir ? "qrc:/windows-icons/folder.svg" : "qrc:/windows-icons/image.svg") : ""
                                onClicked: {
                                    if (fileIsDir)
                                        animationFiles.folder = fileUrl
                                    else {
                                        win.prefs.idle.animation = String(fileUrl)
                                        fileBrowser.visible = false
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Page {
                title: "Calendar"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ComboBox {
                        objectName: "holidayCountry"
                        Kirigami.FormData.label: "Holidays and festivals:"
                        textRole: "label"
                        valueRole: "key"
                        readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name)
                        model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                               .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                        currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                        onActivated: win.prefs.calendar.holidays = currentValue
                    }
                    SettingCheck {
                        objectName: "observances"
                        text: "Include festivals and religious days, not only public holidays"
                        enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name) !== ""
                        checked: win.prefs.calendar.observances
                        onToggled: win.prefs.calendar.observances = checked
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Check for changes every:"
                        from: 5; to: 120; suffix: " min"
                        value: win.prefs.calendar.refreshMinutes
                        onMoved: v => win.prefs.calendar.refreshMinutes = v
                    }
                    // One child for the whole list: rows added later would otherwise land at the end of the form.
                    ColumnLayout {
                        Kirigami.FormData.label: "Calendars:"
                        Kirigami.FormData.labelAlignment: Qt.AlignTop
                        QQC.Label {
                            visible: win.calendarUrls.length === 0
                            text: "None yet"
                            opacity: 0.7
                        }
                        Repeater {
                            model: win.calendarUrls
                            delegate: RowLayout {
                                required property string modelData
                                QQC.Switch {
                                    text: L.calendarLabel(modelData)
                                    checked: !win.disabledUrls.includes(modelData)
                                    onToggled: win.prefs.calendar.disabled = win.toggled(win.disabledUrls, modelData, !checked)
                                }
                                QQC.ToolButton {
                                    icon.name: win.windows ? "" : "edit-delete-remove"
                                    icon.source: win.windows ? "qrc:/windows-icons/trash.svg" : ""
                                    text: "Remove"
                                    display: QQC.AbstractButton.IconOnly
                                    QQC.ToolTip.text: text
                                    QQC.ToolTip.visible: hovered
                                    onClicked: {
                                        win.prefs.calendar.icsUrls = win.calendarUrls.filter(u => u !== modelData)
                                        win.prefs.calendar.disabled = win.disabledUrls.filter(u => u !== modelData)
                                    }
                                }
                            }
                        }
                    }
                    RowLayout {
                        Kirigami.FormData.label: "Add a calendar:"
                        QQC.TextField {
                            id: newUrl
                            Layout.preferredWidth: 240
                            // It's a secret link, so keep it off the screen.
                            echoMode: TextInput.Password
                            placeholderText: "Secret address in iCal format"
                            onAccepted: addButton.clicked()
                        }
                        PillButton {
                            id: addButton
                            text: "Add"
                            enabled: /^https?:\/\//.test(newUrl.text.trim()) && !win.calendarUrls.includes(newUrl.text.trim())
                            onClicked: {
                                win.prefs.calendar.icsUrls = win.calendarUrls.concat([newUrl.text.trim()])
                                newUrl.clear()
                            }
                        }
                    }
                    QQC.Label {
                        text: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format."
                        wrapMode: Text.Wrap
                        Layout.maximumWidth: 300
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                    RowLayout {
                        visible: win.calendar !== null && win.calendarUrls.length > 0
                        PillButton {
                            text: "Refresh now"
                            icon.name: win.windows ? "" : "view-refresh"
                            icon.source: win.windows ? "qrc:/windows-icons/updates.svg" : ""
                            onClicked: win.calendar.refresh()
                        }
                        QQC.Label {
                            opacity: 0.7
                            text: !win.calendar || !win.calendar.loaded ? ""
                                : win.calendar.ok ? "Updated " + Qt.formatTime(win.calendar.lastSuccess, "HH:mm")
                                : "Couldn't reach the calendar"
                        }
                    }
                }
            }
            Page {
                title: "Weather"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.ButtonGroup { id: placeGroup }
                    QQC.RadioButton {
                        id: autoPlace
                        Kirigami.FormData.label: "Location:"
                        text: "Find automatically"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city === ""
                        onToggled: if (checked) {
                            win.citySearchId++
                            win.prefs.weather.city = ""
                            cityStatus.text = ""
                        }
                    }
                    QQC.RadioButton {
                        id: manualPlace
                        text: win.prefs.weather.city !== "" ? "Use " + win.prefs.weather.city : "Use a city I choose"
                        QQC.ButtonGroup.group: placeGroup
                        checked: win.prefs.weather.city !== ""
                    }
                    RowLayout {
                        visible: manualPlace.checked
                        QQC.TextField {
                            id: cityField
                            Layout.preferredWidth: 200
                            placeholderText: "City name"
                            onAccepted: if (findButton.enabled) win.findCity(text.trim())
                        }
                        PillButton {
                            id: findButton
                            text: "Find"
                            enabled: cityField.text.trim() !== ""
                            onClicked: win.findCity(cityField.text.trim())
                        }
                    }
                    QQC.Label {
                        id: cityStatus
                        visible: manualPlace.checked && text !== ""
                        opacity: 0.7
                    }
                    QQC.ButtonGroup { id: unitGroup }
                    QQC.RadioButton {
                        Kirigami.FormData.label: "Temperature:"
                        text: "Celsius (°C)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: !win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = false
                    }
                    QQC.RadioButton {
                        text: "Fahrenheit (°F)"
                        QQC.ButtonGroup.group: unitGroup
                        checked: win.prefs.weather.fahrenheit
                        onToggled: win.prefs.weather.fahrenheit = true
                    }
                }
            }
            Page {
                id: characterPage
                title: "Character"
                GridLayout {
                    id: gallery
                    Layout.fillWidth: true
                    columns: Math.max(2, Math.min(5, Math.floor(width / 103)))
                    rowSpacing: 7
                    columnSpacing: 7
                    Repeater {
                        model: C.gallery
                        QQC.AbstractButton {
                            id: card
                            required property var modelData
                            objectName: "characterCard-" + modelData.key
                            Layout.fillWidth: true
                            Layout.preferredWidth: 92
                            implicitHeight: 73
                            text: modelData.name
                            hoverEnabled: true
                            property bool previewing: false
                            onHoveredChanged: {
                                previewing = hovered && !win.prefs.character.reducedMotion
                                if (previewing)
                                    endPreview.restart()
                                else
                                    endPreview.stop()
                            }
                            Timer {
                                id: endPreview
                                interval: 1250
                                onTriggered: card.previewing = false
                            }
                            checkable: true
                            checked: win.prefs.character.style === modelData.key
                            onClicked: win.prefs.character.style = modelData.key
                            background: Rectangle {
                                radius: 10
                                color: card.hovered ? "#333336" : "#232326"
                                border.width: card.checked || card.visualFocus ? 2 : 1
                                border.color: card.checked || card.visualFocus ? win.prefs.style.accent : "#38383d"
                                Behavior on color {
                                    enabled: !win.prefs.character.reducedMotion
                                    ColorAnimation { duration: 130 }
                                }
                            }
                            contentItem: Column {
                                spacing: 5
                                topPadding: 5
                                MiniPill {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    style: card.modelData.key
                                    drawCharacter: characterPage.inViewport(gallery.y + card.y + 3, height + 5)
                                    animated: card.previewing && card.visible && !win.prefs.character.reducedMotion
                                }
                                QQC.Label {
                                    width: parent.width
                                    text: card.text
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    font.pixelSize: 11
                                }
                            }
                            Rectangle {
                                visible: card.checked
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 6
                                width: 7
                                height: width
                                radius: width / 2
                                color: win.prefs.style.accent
                            }
                        }
                    }
                }
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.CheckBox {
                        text: "Show island character"
                        checked: win.prefs.character.enabled
                        onToggled: win.prefs.character.enabled = checked
                    }
                    SliderRow {
                        objectName: "size"
                        Kirigami.FormData.label: qsTr("Character width")
                        from: 20; to: 54; suffix: " px"
                        value: win.prefs.character.size
                        onMoved: v => win.prefs.character.size = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Animation intensity:"
                        from: 0; to: 150; suffix: "%"
                        value: win.prefs.character.intensity
                        onMoved: v => win.prefs.character.intensity = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Eye size:"
                        from: 6; to: 16; suffix: " px"
                        value: win.prefs.character.eyeSize
                        onMoved: v => win.prefs.character.eyeSize = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Eye spacing:"
                        from: 3; to: 14; suffix: " px"
                        value: win.prefs.character.spacing
                        onMoved: v => win.prefs.character.spacing = v
                    }
                    ColourField {
                        Kirigami.FormData.label: qsTr("Eyes character colour")
                        value: win.prefs.character.color
                        onEdited: color => win.prefs.character.color = color
                    }
                    ColourField {
                        Kirigami.FormData.label: qsTr("Character iris or lens colour")
                        value: win.prefs.character.alternateEyeColor
                        allowEmpty: true
                        onEdited: color => win.prefs.character.alternateEyeColor = color
                    }
                    ColourField {
                        Kirigami.FormData.label: qsTr("Body colour")
                        value: win.prefs.character.bodyColor
                        allowEmpty: true
                        onEdited: color => win.prefs.character.bodyColor = color
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Cursor-following sensitivity:"
                        from: 0; to: 100; suffix: "%"
                        value: win.prefs.character.sensitivity
                        onMoved: v => win.prefs.character.sensitivity = v
                    }
                    SliderRow {
                        Kirigami.FormData.label: "Animation speed:"
                        from: 50; to: 200; suffix: "%"
                        value: win.prefs.character.speed
                        onMoved: v => win.prefs.character.speed = v
                    }
                    Repeater {
                        model: [
                            { key: "music", label: "Eyes react to music" },
                            { key: "charging", label: "React to charging" },
                            { key: "weather", label: "React to weather" },
                            { key: "notifications", label: "React to notifications" },
                            { key: "sleep", label: "Sleep during inactivity" }
                        ]
                        delegate: QQC.CheckBox {
                            required property var modelData
                            text: modelData.label
                            checked: win.prefs.character[modelData.key]
                            onToggled: win.prefs.character[modelData.key] = checked
                        }
                    }
                }
            }
            Page {
                id: effectsPage
                title: "Effects"
                Rectangle {
                    id: effectsPreview
                    Layout.fillWidth: true
                    implicitHeight: 125
                    radius: 11
                    color: "#222225"
                    MiniPill {
                        id: effectsSample
                        drawCharacter: effectsPage.inViewport(effectsPreview.y, effectsPreview.height)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 20
                        style: win.prefs.character.style
                        responsive: true
                    liveWeather: true
                    }
                }
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.CheckBox {
                        text: "Weather effects on the pill"
                        checked: win.prefs.weather.effects
                        onToggled: win.prefs.weather.effects = checked
                    }
                    QQC.CheckBox {
                        text: "Rain droplets"
                        checked: win.prefs.weather.rainEffect
                        enabled: win.prefs.weather.effects
                        onToggled: win.prefs.weather.rainEffect = checked
                    }
                    QQC.CheckBox {
                        text: "Falling snow"
                        checked: win.prefs.weather.snowEffect
                        enabled: win.prefs.weather.effects
                        onToggled: win.prefs.weather.snowEffect = checked
                    }
                    SliderRow {
                        objectName: "snowSize"
                        Kirigami.FormData.label: qsTr("Snowflake size")
                        from: 4; to: 11; suffix: " px"
                        value: win.prefs.effects.snowSize
                        onMoved: v => win.prefs.effects.snowSize = v
                    }
                    SliderRow {
                        objectName: "snowDensity"
                        Kirigami.FormData.label: qsTr("Snow density")
                        from: 20; to: 150; suffix: "%"
                        value: win.prefs.effects.snowDensity
                        onMoved: v => win.prefs.effects.snowDensity = v
                    }
                    SliderRow {
                        objectName: "snowSpeed"
                        Kirigami.FormData.label: qsTr("Snowfall speed")
                        from: 30; to: 200; suffix: "%"
                        value: win.prefs.effects.snowSpeed
                        onMoved: v => win.prefs.effects.snowSpeed = v
                    }
                    SliderRow {
                        objectName: "rainSize"
                        Kirigami.FormData.label: qsTr("Raindrop size")
                        from: 4; to: 11; suffix: " px"
                        value: win.prefs.effects.rainSize
                        onMoved: v => win.prefs.effects.rainSize = v
                    }
                    SliderRow {
                        objectName: "rainFrequency"
                        Kirigami.FormData.label: qsTr("Raindrop frequency")
                        from: 20; to: 180; suffix: "%"
                        value: win.prefs.effects.rainFrequency
                        onMoved: v => win.prefs.effects.rainFrequency = v
                    }
                    SliderRow {
                        objectName: "spectrumIntensity"
                        Kirigami.FormData.label: qsTr("Spectrum intensity")
                        from: 0; to: 200; suffix: "%"
                        value: win.prefs.effects.spectrumIntensity
                        onMoved: v => win.prefs.effects.spectrumIntensity = v
                    }
                    SliderRow {
                        objectName: "spectrumHeight"
                        Kirigami.FormData.label: qsTr("Audio bar height")
                        from: 6; to: 35; suffix: " px"
                        value: win.prefs.effects.spectrumHeight
                        onMoved: v => win.prefs.effects.spectrumHeight = v
                    }
                    SliderRow {
                        objectName: "edgeThickness"
                        Kirigami.FormData.label: qsTr("Edge thickness")
                        from: 1; to: 7; suffix: " px"
                        value: win.prefs.effects.edgeThickness
                        onMoved: v => win.prefs.effects.edgeThickness = v
                    }
                    QQC.CheckBox {
                        text: "Animate in compact mode"
                        checked: win.prefs.character.compactMotion
                        onToggled: win.prefs.character.compactMotion = checked
                    }
                    QQC.CheckBox {
                        text: "Reduce motion"
                        checked: win.prefs.character.reducedMotion
                        onToggled: win.prefs.character.reducedMotion = checked
                    }
                }
            }
            Page {
                title: "General"
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    QQC.Switch {
                        Kirigami.FormData.label: "Start at login:"
                        enabled: win.appConfig !== null
                        checked: win.appConfig ? win.appConfig.autostart : false
                        onToggled: if (win.appConfig) win.appConfig.autostart = checked
                    }
                    PillButton {
                        objectName: "tourAgain"
                        Kirigami.FormData.label: "Getting started:"
                        text: "Show the tour again"
                        icon.name: win.windows ? "" : "help-hint"
                        icon.source: win.windows ? "qrc:/windows-icons/help.svg" : ""
                        onClicked: win.tourRequested()
                    }
                    PillButton {
                        text: "Reset to defaults"
                        icon.name: win.windows ? "" : "edit-reset"
                        icon.source: win.windows ? "qrc:/windows-icons/updates.svg" : ""
                        onClicked: win.prefs.reset()
                    }
                    QQC.Label {
                        text: "Your calendars and animation file are kept."
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }
            }
            Page {
                title: qsTr("Smart Behavior")
                SmartBehaviorSettings {
                    Layout.fillWidth: true
                    smart: win.smart
                    shortcutStatus: win.shortcutStatus
                }
            }
            Page {
                title: qsTr("Search")
                SearchSettings {
                    Layout.fillWidth: true
                    backend: win.searchBackend
                    shortcut: win.searchShortcut
                }
            }
            Page {
                title: qsTr("Updates")
                UpdateCenter {
                    Layout.fillWidth: true
                    updater: win.updater
                }
            }
                    }
                }
            }
        }
    }

    function findCity(name) {
        const search = ++citySearchId
        cityStatus.text = "Looking…"
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || search !== win.citySearchId)
                return
            let hit = null
            try {
                const results = JSON.parse(xhr.responseText).results
                hit = results && results.length ? results[0] : null
            } catch (e) {}
            if (xhr.status !== 200 || !hit || !isFinite(hit.latitude) || !isFinite(hit.longitude)) {
                cityStatus.text = xhr.status === 200 ? "No city found with that name" : "Couldn't search right now"
                return
            }
            win.prefs.weather.latitude = hit.latitude
            win.prefs.weather.longitude = hit.longitude
            win.prefs.weather.city = hit.name
            cityStatus.text = "Using " + hit.name + (hit.country ? ", " + hit.country : "")
            cityField.clear()
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name))
        xhr.send()
    }

    // The setting a search result led to, flashed for a moment.
    Rectangle {
        id: flash
        property var target: null
        parent: win.contentItem
        z: 100
        radius: 6
        color: "transparent"
        border.color: Kirigami.Theme.highlightColor
        border.width: 2
        opacity: 0
        SequentialAnimation {
            id: flashAnim
            NumberAnimation { target: flash; property: "opacity"; to: 1; duration: 120 }
            PauseAnimation { duration: 900 }
            NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 400 }
        }
    }

    component Page: QQC.ScrollView {
        id: pageView
        property string title

        // Avoid drawing vector miniatures that are outside the scroll viewport.
        function inViewport(top, extent) {
            const flick = pageView.contentItem
            return pageView.visible && !!flick && top >= flick.contentY - 1
                   && top + extent <= flick.contentY + flick.height + 1
        }

        default property alias content: column.data
        contentWidth: availableWidth
        QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
        QQC.ScrollBar.vertical.policy: QQC.ScrollBar.AsNeeded
        leftPadding: 12
        rightPadding: 16
        bottomPadding: Kirigami.Units.largeSpacing
        ColumnLayout {
            id: column
            width: pageView.availableWidth
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Heading {
                Layout.topMargin: 8
                Layout.leftMargin: 0
                text: pageView.title
                level: 2
            }
        }
    }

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

    component Presets: Flow {
        id: choices
        required property var options
        required property int selectedIndex
        signal chosen(int index)
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: choices.options
            PillButton {
                required property string modelData
                required property int index
                text: modelData
                primary: choices.selectedIndex === index
                onClicked: choices.chosen(index)
            }
        }
        QQC.Label {
            visible: choices.selectedIndex < 0
            text: qsTr("Custom")
            height: 30
            verticalAlignment: Text.AlignVCenter
            leftPadding: 8
        }
    }

    component MiniPill: Rectangle {
        id: mini
        required property string style
        property bool responsive: false
        property bool drawCharacter: true
        property bool music: false
        property bool animated: false
        property bool liveWeather: false
        readonly property string weather: liveWeather && win.prefs.character.weather ? win.weatherKind : ""
        readonly property real characterScale: responsive ? Math.min(win.prefs.character.size / 30, (height - 4) / 22) : 1
        width: responsive ? Math.min(parent.width - 22,
            Math.max(138, (music ? (win.prefs.shape.musicWidth || win.prefs.shape.compactWidth)
                                : win.prefs.shape.idleWidth) + win.prefs.character.size)) : 58
        height: responsive ? (music ? win.prefs.shape.musicHeight || win.prefs.shape.height : win.prefs.shape.height) : 32
        radius: win.prefs.style.look === "pill" ? height / 2 : Math.min(height / 2, win.prefs.shape.radius)
        topLeftRadius: responsive && win.prefs.style.look === "notch" ? 2 : radius
        topRightRadius: topLeftRadius
        color: {
            if (!responsive)
                return "#09090a"
            const background = Qt.color(L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).window)
            return Qt.rgba(background.r, background.g, background.b,
                           L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) / 100)
        }
        border.width: responsive ? 0 : 1
        border.color: "#414148"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: win.prefs.shape.spacing
            visible: mini.responsive
            QQC.Label {
                Layout.fillWidth: true
                text: mini.music ? qsTr("Music") : Qt.formatTime(new Date(), "HH:mm")
                font.pixelSize: win.prefs.shape.textSize
                color: L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).windowText
            }
            QQC.Label {
                text: Number.isFinite(win.weatherTemperature) ? win.weatherTemperature + "°" : ""
                font.pixelSize: win.prefs.shape.textSize
                color: L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).windowText
            }
        }

        CharacterEyes {
            id: miniatureEyes
            visible: mini.drawCharacter && mini.style === "eyes" && (!mini.responsive || win.prefs.character.enabled)
            anchors.centerIn: parent
            width: implicitWidth * mini.characterScale
            height: implicitHeight * mini.characterScale
            sizeScale: mini.characterScale
            settings: win.prefs.character
            curious: mini.animated
            motionEnabled: mini.animated
            gaze: mini.animated ? Qt.point(2.4, -1) : Qt.point(0, 0)
            weatherKind: mini.weather
            CharacterWeather {
                anchors.centerIn: parent
                scale: mini.characterScale
                kind: mini.weather
                visible: kind !== ""
                moving: mini.animated
            }
        }
        IslandCharacter {
            visible: mini.drawCharacter && mini.style !== "eyes" && (!mini.responsive || win.prefs.character.enabled)
            anchors.centerIn: parent
            width: implicitWidth * mini.characterScale
            height: implicitHeight * mini.characterScale
            style: mini.style
            moving: mini.animated
            preview: true
            gaze: mini.animated ? Qt.point(3, -1) : Qt.point(0, 0)
            eyeSize: win.prefs.character.eyeSize
            eyeSpacing: win.prefs.character.spacing
            eyeColor: win.prefs.character.alternateEyeColor || "transparent"
            bodyColor: win.prefs.character.bodyColor || "transparent"
            weatherKind: mini.weather
        }
        Loader {
            anchors.fill: parent
            active: mini.liveWeather && mini.visible && mini.drawCharacter
            sourceComponent: PillWeather {
                kind: win.weatherKind
                running: kind !== "" && !win.prefs.character.reducedMotion
                         && win.prefs.character.compactMotion
                edgeRadius: mini.radius
                musicActive: win.audioPlaying && win.prefs.style.liveBars
                             && win.prefs.character.compactMotion && !win.prefs.character.reducedMotion
                bands: win.audioBands
                musicTint: win.prefs.style.accent
                tuning: win.prefs.effects
            }
        }
    }

    component SettingCheck: QQC.CheckBox {
        id: control
        Layout.fillWidth: true
        contentItem: Text {
            text: control.text
            color: control.palette.windowText
            font: control.font
            wrapMode: Text.Wrap
            verticalAlignment: Text.AlignVCenter
            leftPadding: control.indicator.width + control.spacing
        }
    }

    component ColourField: QQC.TextField {
        id: field
        property string value
        property bool allowEmpty: false
        signal edited(string color)
        text: value
        placeholderText: "#RRGGBB"
        maximumLength: 7
        onTextEdited: {
            if (/^#[0-9a-f]{6}$/i.test(text) || (allowEmpty && text === ""))
                edited(text)
        }
        onEditingFinished: text = Qt.binding(() => field.value)
    }

    component SliderRow: RowLayout {
        id: row
        property int from
        property int to
        property int value
        property string suffix
        signal moved(int v)
        QQC.Slider {
            Layout.fillWidth: true
            Layout.minimumWidth: 75
            Layout.preferredWidth: 170
            from: row.from
            to: row.to
            stepSize: 1
            value: row.value
            onMoved: row.moved(Math.round(value))
        }
        QQC.TextField {
            id: number
            objectName: row.objectName ? row.objectName + "Input" : ""
            Layout.preferredWidth: 64
            inputMethodHints: Qt.ImhDigitsOnly
            horizontalAlignment: Text.AlignRight
            text: row.value.toString()
            selectByMouse: true
            validator: IntValidator { bottom: 0; top: 9999 }
            onTextEdited: {
                const entered = Number(text)
                if (text !== "" && acceptableInput && entered >= row.from && entered <= row.to)
                    row.moved(entered)
            }
            onEditingFinished: {
                if (text !== "" && acceptableInput)
                    row.moved(Math.max(row.from, Math.min(row.to, Number(text))))
                text = Qt.binding(() => row.value.toString())
            }
        }
        QQC.Label { text: row.suffix.trim() }
    }
}
