import QtQuick
import "logic.js" as L
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

Item {
    id: panel
    objectName: "homePanel"

    property var player: null
    property var playerChoices: []
    signal playerPicked(var p)
    property string artUrl: ""
    // Fill for music progress and volume, and the colour of active music toggles.
    property color musicTint: palette.brightText
    property color accentTint: palette.accent
    // The island's song clock, for the Music tab.
    property var songClock: null
    // While the pill's cover flies into the panel, the panel's own cover stays hidden.
    property bool coverHidden: false
    property var lyrics: null
    property var holidays: null
    property bool observances: true
    // The cover the pill's cover lands on: the Home card's or the Music tab's, or null.
    function coverTarget() {
        if (tab === "home")
            return findCover(homeTab, "cardCover")
        if (tab === "music")
            return findCover(musicTab, "musicCover")
        return null
    }
    function findCover(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        for (let i = 0; i < item.children.length; ++i) {
            const found = findCover(item.children[i], name)
            if (found)
                return found
        }
        return null
    }
    property var timer: null
    property var weather: null
    property real availablePanelHeight: height
    property bool reducedMotion: false
    property bool weatherMotion: false
    property var wifiBackend: null
    signal cityPicked(var place)
    property var calendar: null
    property string tab: "home"
    // Esc closes the panel. A focused search box handles its own Esc first.
    signal closeRequested()
    focus: true
    readonly property bool pointerHeld: panelPress.active
    PointHandler { id: panelPress; acceptedButtons: Qt.LeftButton }
    Keys.onEscapePressed: {
        if (hardwareActive)
            hardwareActive = false
        else if (powerActive)
            powerActive = false
        else
            closeRequested()
    }
    // 1-9 and Tab switch tabs; Space plays or pauses; arrows seek. A focused text box keeps its own keys.
    Keys.onPressed: event => {
        if (panel.powerActive || panel.hardwareActive || panel.editingDate)
            return
        const keys = panel.tabKeys
        const at = keys.indexOf(panel.tab)
        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            const n = event.key - Qt.Key_1
            if (n < keys.length)
                panel.tab = keys[n]
            event.accepted = true
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            const back = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier)
            panel.tab = keys[(Math.max(0, at) + (back ? keys.length - 1 : 1)) % keys.length]
            event.accepted = true
        } else if (event.key === Qt.Key_Space && panel.player) {
            panel.player.PlayPause()
            event.accepted = true
        } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Right) && panel.player && panel.player.canSeek !== false && panel.player.length > 0) {
            const step = (event.key === Qt.Key_Right ? 1 : -1) * 5000000
            // From the counted time: Plasma's copy of the position can be minutes behind.
            const from = panel.songClock ? panel.songClock.value : panel.player.position
            const to = Math.max(0, Math.min(panel.player.length - 1000000, from + step))
            panel.player.position = to
            if (panel.songClock)
                panel.songClock.moveTo(to)
            event.accepted = true
        }
    }
    // Off in unit tests: the buttons talk to the real system.
    property bool showQuickButtons: true
    property var hardwareBackend: null
    property bool hardwareActive: false
    onHardwareActiveChanged: {
        if (hardwareBackend)
            hardwareBackend.setActive(hardwareActive)
    }
    function toggleHardware() {
        if (!hardwareBackend)
            return
        menuOpen = false
        powerActive = false
        hardwareActive = !hardwareActive
        if (hardwareActive)
            forceActiveFocus()
        else
            focusTab()
    }
    property var powerBackend: null
    property var batteryBackend: null
    property bool powerActive: false
    onPowerActiveChanged: {
        if (!powerActive && powerSlot.item)
            powerSlot.item.reset()
    }
    function togglePower() {
        if (!powerBackend || !batteryBackend)
            return
        menuOpen = false
        hardwareActive = false
        powerActive = !powerActive
        if (powerActive) {
            forceActiveFocus()
            batteryBackend.refreshBattery()
            powerBackend.refresh()
        } else {
            focusTab()
        }
    }
    property bool showTime: true
    property bool showDate: true
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var updatePackages: []
    property var btDevices: []
    signal upgradeRequested()
    property var shelf: []
    property bool showJoin: true
    property var colors: []
    // NotificationHistory; its tab is shown only while saving is on.
    property var history: null
    property int newNotifications: 0
    signal notificationClicked(string desktopEntry, string origin)
    // Leaving the Notifications tab marks everything in it seen. The panel is destroyed on close, so that counts too.
    signal notificationsLeft()
    property string shownTab
    Component.onCompleted: shownTab = tab
    onTabChanged: {
        hardwareActive = false
        powerActive = false
        if (shownTab === "notifications")
            notificationsLeft()
        shownTab = tab
    }
    Component.onDestruction: {
        if (hardwareActive && hardwareBackend)
            hardwareBackend.setActive(false)
        if (tab === "notifications")
            notificationsLeft()
        // Closing the panel ends any undo offer; its image file (if any) can go.
        finishUndo()
    }
    signal colorPickRequested()
    signal copyRequested(string text)
    signal linkRequested(string url)
    // The tool picked from the ⋯ menu; it gets the tab slot after the divider.
    property string extraTool: "clipboard"
    readonly property var tools: [
        { key: "clipboard", label: "Clipboard", icon: "edit-paste-symbolic" },
        { key: "notes", label: "Notes", icon: "document-edit-symbolic" },
        { key: "shelf", label: "Shelf", icon: "folder-download-symbolic" },
        { key: "color", label: "Colour picker", icon: "color-picker-symbolic" }
    ]
    readonly property var extra: tools.find(t => t.key === extraTool) || tools[0]
    property bool menuOpen: false
    readonly property var tabList: [
        { key: "home", label: "Home", icon: "go-home" },
        { key: "music", label: "Music", icon: "media-playback-start" },
        { key: "timer", label: "Timer", icon: "chronometer" },
        ...(history && history.settings.save ? [{ key: "notifications", label: "Notifications", icon: "notifications" }] : []),
        { divider: true },
        { key: extra.key, label: extra.label, icon: extra.icon, name: "extra" },
        { key: "weather", label: "Weather", icon: "weather-few-clouds" },
        { key: "more", label: "More", icon: "overflow-menu" }
    ]
    // The tabs the keyboard steps through, in order (the ⋯ menu isn't one).
    readonly property var tabKeys: tabList.filter(t => !t.divider && t.key !== "more").map(t => t.key)
    readonly property bool editingDate: tab === "home" && !!upNext.day && !!timer?.plannerStore && !hardwareActive && !powerActive
    readonly property bool wantsKeyboard: editingDate || powerActive || hardwareActive || tab === "wifi" || tab === "weather" || tab === "clipboard" || tab === "notes"
    // Home is shorter than the other tabs; the island shrinks to it. 0 means use the full height.
    readonly property real fitHeight: hardwareActive && hardwareSlot.item ? tabContent.y + hardwareSlot.item.implicitHeight
                                                 : powerActive && powerSlot.item ? tabContent.y + powerSlot.item.implicitHeight
                                                 : tab === "wifi" && wifiSlot.item ? tabContent.y + wifiSlot.item.implicitHeight
                                                 : tab === "weather" && weatherSlot.item ? tabContent.y + weatherSlot.item.implicitHeight
                                                 : tab === "home" ? tabContent.y + homeTab.implicitHeight : 0
    readonly property bool hardwareInteracting: hardwareActive && !!hardwareSlot.item?.interacting
    readonly property bool systemInteracting: powerActive && !!powerSlot.item?.interacting
    readonly property bool typing: editingDate || (!hardwareActive && !powerActive && (!!wifiSlot.item?.interacting || !!weatherSlot.item?.interacting)) || (hardwareActive && hardwareSlot.item && hardwareSlot.item.interacting) || !hardwareActive && !powerActive && ((clipboardTab.item && clipboardTab.item.typing) || (notesTab.item && notesTab.item.typing) || false)

    // "Deleted · Undo" for a few seconds after removing a note, clipboard item.
    // undo() puts it back; expire(), if given, runs once undo is no longer offered.
    property var pendingUndo: null
    function offerUndo(text, undo, expire) {
        finishUndo()
        pendingUndo = { text: text, undo: undo, expire: expire || null }
        undoTimer.restart()
    }
    function finishUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p && p.expire)
            p.expire()
    }
    function runUndo() {
        const p = pendingUndo
        pendingUndo = null
        undoTimer.stop()
        if (p)
            p.undo()
    }
    property int undoMs: 6000
    Timer {
        id: undoTimer
        interval: panel.undoMs
        onTriggered: panel.finishUndo()
    }

    // Puts the keyboard where the current tab wants it: the clipboard's search box.
    function focusTab() {
        if (tab === "clipboard" && clipboardTab.item)
            clipboardTab.item.focusSearch()
    }

    function selectTab(key) {
        hardwareActive = false
        powerActive = false
        tab = key
    }

    function pickTool(key) {
        extraTool = key
        tab = key
        menuOpen = false
    }
    signal settingsRequested()
    signal searchRequested()
    property bool searchEnabled: false
    property var now: () => new Date()
    property date clock: now()
    function refreshClock() { clock = now() }

    Timer {
        interval: 10000
        repeat: true
        running: panel.visible
        onTriggered: panel.refreshClock()
    }

    // Centred in the gap between the tabs and the buttons, since the panel may hold no clock.
    Row {
        id: clockRow
        readonly property real gap: (quickSlot.item ? quickSlot.x : searchButton.visible ? searchButton.x : settingsButton.x) - tabs.width
        x: (tabs.width + (quickSlot.item ? quickSlot.x : searchButton.visible ? searchButton.x : settingsButton.x) - width) / 2
        anchors.verticalCenter: tabs.verticalCenter
        spacing: 8
        Text {
            objectName: "panelTime"
            visible: panel.showTime
            anchors.baseline: parent.children[1].baseline
            text: Qt.formatTime(panel.clock, "HH:mm")
            color: palette.windowText
            font.pixelSize: 15
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            objectName: "panelDate"
            // Dropped when a wide open tab leaves no room beside the time.
            visible: panel.showDate && clockRow.gap >= (panel.showTime ? parent.children[0].implicitWidth + 8 : 0) + implicitWidth + 24
            text: Qt.formatDate(panel.clock, "ddd d MMM")
            color: palette.placeholderText
            font.pixelSize: 13
        }
    }

    Rectangle {
        id: tabs
        width: tabsRow.implicitWidth + 8
        height: tabsRow.implicitHeight + 8
        radius: height / 2
        color: Qt.tint(Qt.alpha(palette.base,.84),Qt.alpha(palette.accent,.08))
        border.color: Qt.alpha(palette.accent,.24)

        Row {
            id: tabsRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: panel.tabList
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: panel.tab === modelData.key
                    // One animated value drives the name, spacing, padding and background together,
                    // so the pill never lags behind the name sliding out.
                    property real grow: selected ? 1 : 0
                    Behavior on grow {
                        enabled: !panel.reducedMotion
                        NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                    }
                    readonly property bool lit: modelData.key === "more" && panel.menuOpen
                    objectName: modelData.divider ? "" : "tab-" + (modelData.name || modelData.key)
                    // Icons only; the open tab slides out to show its name.
                    width: modelData.divider ? 1 : tabRow.width + 13 + 7 * grow
                    height: modelData.divider ? 16 : 30
                    anchors.verticalCenter: parent.verticalCenter
                    radius: modelData.divider ? 0 : 15
                    color: modelData.divider ? palette.button : "transparent"

                    PillButton {
                        id: tabArea
                        toolbar: true
                        accentTone: modelData.key === "music" ? "#ff96c4" : modelData.key === "notifications" ? "#ffc975" : palette.accent
                        anchors.fill: parent
                        visible: !modelData.divider
                        quiet: true
                        checked: selected || lit
                        reducedMotion: panel.reducedMotion
                        Accessible.name: modelData.label || ""
                        onClicked: {
                            if (modelData.key === "more") {
                                panel.menuOpen = !panel.menuOpen
                            } else {
                                panel.selectTab(modelData.key)
                                panel.menuOpen = false
                            }
                        }
                        QQC.ToolTip.visible: hovered && !selected && !lit
                        QQC.ToolTip.text: modelData.label || ""
                        QQC.ToolTip.delay: 400
                    }

                    Row {
                        id: tabRow
                        scale: panel.reducedMotion ? 1 : tabArea.down ? .90 : tabArea.hovered ? 1.10 : 1
                        Behavior on scale { enabled: !panel.reducedMotion; NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
                        visible: !modelData.divider
                        anchors.centerIn: parent
                        spacing: 7 * grow
                        Kirigami.Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15
                            height: 15
                            source: modelData.icon || ""
                            scale: panel.reducedMotion || !tabArea.hovered ? 1 : 1.12
                            Behavior on scale { enabled: !panel.reducedMotion; NumberAnimation { duration: 190; easing.type: Easing.OutBack } }
                            color: tabArea.hovered && palette.windowText.hslLightness > .5 ? tabArea.accentTone : selected || (modelData.key === "more" && panel.menuOpen) ? palette.windowText : palette.placeholderText
                            isMask: true
                        }
                        Text {
                            objectName: "tabLabel-" + (modelData.name || modelData.key)
                            anchors.verticalCenter: parent.verticalCenter
                            width: implicitWidth * grow
                            clip: true
                            opacity: grow
                            text: modelData.label || ""
                            color: palette.windowText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Rectangle {
                            objectName: modelData.key === "notifications" ? "notificationsBadge" : ""
                            visible: modelData.key === "notifications" && panel.newNotifications > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(16, badgeText.implicitWidth + 10)
                            height: 16
                            radius: 8
                            color: "#ffb340"
                            Text {
                                id: badgeText
                                objectName: modelData.key === "notifications" ? "notificationsBadgeText" : ""
                                anchors.centerIn: parent
                                text: panel.newNotifications
                                color: "#1a1205"
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                        }
                    }

                }
            }
        }
    }

    Loader {
        id: quickSlot
        objectName: "quickSlot"
        anchors.right: searchButton.visible ? searchButton.left : settingsButton.left
        anchors.rightMargin: 6
        anchors.verticalCenter: tabs.verticalCenter
        active: panel.showQuickButtons
        source: "QuickButtons.qml"
    }
    Binding {
        target: quickSlot.item
        property: "hardware"
        value: panel.hardwareBackend
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "reducedMotion"
        value: panel.reducedMotion
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "battery"
        value: panel.batteryBackend
        when: quickSlot.item !== null
    }
    Connections {
        target: quickSlot.item
        ignoreUnknownSignals: true
        function onPowerRequested() { panel.togglePower() }
        function onHardwareRequested() { panel.toggleHardware() }
    }
    Binding {
        target: quickSlot.item
        property: "hardwareActive"
        value: panel.hardwareActive
        when: quickSlot.item !== null
    }
    Binding {
        target: quickSlot.item
        property: "powerActive"
        value: panel.powerActive
        when: quickSlot.item !== null
    }

    PillButton {
        id: searchButton
        toolbar: true
        accentTone: "#7acfff"
        objectName: "searchButton"
        visible: panel.searchEnabled
        anchors.right: settingsButton.left
        anchors.rightMargin: 4
        anchors.verticalCenter: settingsButton.verticalCenter
        width: 30
        height: 30
        padding: 0
        icon.name: "system-search"
        icon.width: 15
        icon.height: 15
        Accessible.name: qsTr("TABLETKA Search")
        reducedMotion: panel.reducedMotion
        onClicked: panel.searchRequested()
    }

    PillButton {
        id: settingsButton
        toolbar: true
        accentTone: "#c7acff"
        objectName: "settingsButton"
        anchors.right: parent.right
        anchors.verticalCenter: tabs.verticalCenter
        width: 30
        height: 30
        padding: 0
        icon.name: "configure"
        icon.width: 15
        icon.height: 15
        Accessible.name: qsTr("App Settings")
        reducedMotion: panel.reducedMotion
        onClicked: panel.settingsRequested()
    }

    Item {
        id: tabContent
        objectName: "tabContent"
        anchors.top: tabs.bottom
        anchors.topMargin: 16
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        enabled: !panel.powerActive && !panel.hardwareActive
        visible: opacity > 0
        opacity: panel.powerActive || panel.hardwareActive ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

        Row {
            id: homeTab
            objectName: "homeTab"
            anchors.fill: parent
            visible: panel.tab === "home"
            spacing: 26

            Column {
                width: 300
                spacing: 16
                Row {
                    id: health
                    objectName: "pcSummary"
                    visible: !panel.player || panel.player.playbackStatus === L.Status.Stopped
                    width: parent.width; height: 56; spacing: 6
                    property var sample: ({})
                    Timer {
                        interval: 3000
                        triggeredOnStart: true
                        running: health.visible && !!panel.timer?.statsReader
                        repeat: true
                        onTriggered: health.sample = panel.timer.statsReader()
                    }
                    Repeater {
                        model: ["Uptime", "CPU", "RAM"]
                        Rectangle {
                            required property string modelData
                            required property int index
                            width: index ? 87 : 114
                            height: 56; radius: 12
                            readonly property color tone: index === 0 ? "#c1a3ff" : index === 1 ? "#82caff" : "#74dcb9"
                            color: Qt.alpha(tone,0.11)
                            border.color: Qt.alpha(tone,0.20)
                            scale: tileHover.hovered ? 1.035 : 1
                            HoverHandler { id: tileHover; blocking: false }
                            Behavior on scale { enabled: !panel.reducedMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            Rectangle {
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - 22; height: 2; radius: 1
                                color: Qt.alpha(parent.tone,0.12)
                                Rectangle {
                                    readonly property real sample: health.sample[["minutes","cpu","ram"][index]] || 0
                                    width: parent.width * (index ? Math.min(100,sample)/100 : sample % 60 / 60)
                                    height: 2; radius: 1
                                    color: parent.parent.tone
                                    Behavior on width { enabled: !panel.reducedMotion; NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                                }
                            }
                            Column {
                                anchors.centerIn: parent; spacing: 3
                                Text { text: modelData; color: palette.placeholderText; font.pixelSize: 11 }
                                Text {
                                    readonly property var value: health.sample[["minutes","cpu","ram"][index]]
                                    text: value === undefined ? "—" : index ? value + "%" : Math.floor(value / 60) + "h " + value % 60 + "m"
                                    font.pixelSize: 16; font.weight: Font.DemiBold
                                    color: index === 1 ? "#82caff" : index === 2 ? "#74dcb9" : palette.windowText
                                }
                            }
                        }
                    }
                }
                MusicCard {
                    visible: !!panel.player && panel.player.playbackStatus !== L.Status.Stopped
                    width: parent.width
                    player: panel.player
                    clock: panel.songClock
                    artUrl: panel.artUrl
                    tint: panel.musicTint
                    coverHidden: panel.coverHidden
                }
                Rectangle {
                    width: parent.width
                    height: monthCalendar.implicitHeight + 16
                    radius: 14
                    color: Qt.alpha(palette.windowText, 0.045)
                    MonthCalendar {
                        id: monthCalendar
                        entries: panel.timer?.entries || ({})
                        anchors.centerIn: parent
                        width: parent.width - 20
                        calendar: panel.calendar
                        holidays: panel.holidays
                        observances: panel.observances
                        onDayPicked: day => upNext.day = day
                    }
                }
            }

            Column {
                width: parent.width - 300 - 200 - 2 * parent.spacing
                spacing: 22
                WeatherCard {
                    objectName: "weatherCard"
                    width: parent.width
                    weather: panel.weather
                    motion: panel.weatherMotion && !panel.reducedMotion
                    detailsEnabled: true
                    onForecastRequested: panel.selectTab("weather")
                }
                UpNext {
                    id: upNext
                    objectName: "upNext"
                    width: parent.width
                    calendar: panel.calendar
                    holidays: panel.holidays
                    observances: panel.observances
                    onDayCleared: {
                        day = null
                        monthCalendar.selected = null
                    }
                    showJoin: panel.showJoin
                    onLinkRequested: url => panel.linkRequested(url)
                }
            }

            Column {
                id: diary
                objectName: "dayEditor"
                width: 200; spacing: 7
                visible: panel.editingDate
                readonly property string key: upNext.day ? Qt.formatDate(upNext.day,"yyyy-MM-dd") : ""
                readonly property var entry: panel.timer?.entries?.[key]
                property string warning: ""
                function reload() {
                    warning = ""
                    memo.text = entry?.note || ""
                    timeField.text = entry?.alarm ? Qt.formatTime(new Date(entry.alarm),"HH:mm") : ""
                }
                onKeyChanged: Qt.callLater(reload)
                onVisibleChanged: if (visible) reload()
                Row {
                    width: parent.width
                    Text {
                        width: 166; text: upNext.day ? Qt.formatDate(upNext.day,"ddd, d MMM yyyy") : ""
                        color: palette.windowText; font.bold: true; font.pixelSize: 14
                    }
                    ControlButton { iconName:"window-close"; onClicked: upNext.dayCleared() }
                }
                QQC.ScrollView {
                    width: parent.width; height: 88
                    QQC.TextArea {
                        id: memo
                        objectName: "calendarNote"
                        focusPolicy: Qt.StrongFocus
                        onPressed: forceActiveFocus()
                        placeholderText: qsTr("Write a note…")
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        onTextChanged: if (activeFocus && diary.key && text !== (diary.entry?.note || ""))
                            panel.timer.saveDay(diary.key,text,diary.entry?.alarm || 0)
                    }
                }
                Text { text: diary.entry?.alarm ? qsTr("Alarm · %1").arg(Qt.formatTime(new Date(diary.entry.alarm),"HH:mm")) : qsTr("Alarm · local time"); color: palette.windowText; font.bold: true }
                Row {
                    spacing: 5
                    QQC.TextField { id: timeField; objectName: "alarmTime"; width: 84; height: 32; placeholderText: "07:30"; maximumLength: 5; onTextEdited: diary.warning = "" }
                    PillButton {
                        width: 110; height: 32
                        text: diary.entry?.alarm ? qsTr("Change") : qsTr("Set alarm")
                        onClicked: diary.warning = panel.timer.setAlarm(upNext.day,timeField.text) ? "" : qsTr("Use a future time, HH:mm")
                    }
                }
                Text { visible: !!text; width: parent.width; wrapMode: Text.Wrap; text: diary.warning; color: "#ffab80"; font.pixelSize: 11 }
                PillButton {
                    visible: !!diary.entry?.alarm
                    text: qsTr("Remove alarm")
                    onClicked: { panel.timer.saveDay(diary.key,diary.entry.note,0); timeField.clear(); diary.warning = "" }
                }
            }
            Loader {
                width: 200
                active: panel.timer !== null && !panel.editingDate
                sourceComponent: Column {
                    width: 200
                    spacing: 12
                    TimerCard { width: parent.width; timer: panel.timer }
                    HoldAction {
                        id: quickOff
                        objectName: "quickShutdown"
                        width: parent.width
                        visible: !!panel.powerBackend
                        enabled: !!panel.powerBackend?.actions?.includes("shutdown") && !panel.powerBackend?.busy
                        icon.name: "system-shutdown"
                        text: qsTr("Hold to shut down")
                        reducedMotion: panel.reducedMotion
                        onCompletedHold: if (panel.tab === "home" && !panel.powerActive && !panel.hardwareActive)
                            panel.powerBackend.perform("shutdown", true)
                    }
                }
            }
        }
        MusicPlayer {
            id: musicTab
            objectName: "musicPlayer"
            choices: panel.playerChoices
            onPicked: p => panel.playerPicked(p)
            coverHidden: panel.coverHidden
            lyrics: panel.lyrics
            anchors.fill: parent
            visible: panel.tab === "music"
            player: panel.player
            clock: panel.songClock
            artUrl: panel.artUrl
            tint: panel.musicTint
            accentTint: panel.accentTint
        }
        Loader {
            objectName: "mixerTab"
            anchors.fill: parent
            active: panel.tab === "mixer" && panel.sound !== null
            sourceComponent: Mixer {
                Component.onCompleted: panel.sound.monitorMic = true
                Component.onDestruction: panel.sound.monitorMic = false
                outputs: panel.sound.outputs
                inputs: panel.sound.inputs
                apps: panel.sound.apps
                micLevel: panel.sound.micLevel
            }
        }
        Loader {
            id: clipboardTab
            objectName: "clipboardTab"
            anchors.fill: parent
            active: panel.tab === "clipboard" && panel.clipboard !== null
            sourceComponent: ClipboardTab {
                items: panel.clipboard.items
                onCopyRequested: id => panel.clipboard.copy(id)
                onPinRequested: (id, on) => panel.clipboard.pin(id, on)
                onRemoveRequested: id => {
                    const taken = panel.clipboard.take(id)
                    if (taken.item)
                        panel.offerUndo("Clipboard item deleted", () => panel.clipboard.restore(taken), () => panel.clipboard.discard(taken))
                }
                onClearRequested: panel.clipboard.clear()
            }
        }
        Loader {
            objectName: "shelfTab"
            anchors.fill: parent
            active: panel.tab === "shelf"
            sourceComponent: ShelfTab {
                files: panel.shelf
                onEdited: list => panel.shelf = list
            }
        }
        Loader {
            objectName: "colorTab"
            anchors.fill: parent
            active: panel.tab === "color"
            sourceComponent: ColorTab {
                colors: panel.colors
                onPickRequested: panel.colorPickRequested()
                onCopyRequested: text => panel.copyRequested(text)
            }
        }
        Loader {
            id: notesTab
            objectName: "notesTab"
            anchors.fill: parent
            active: panel.tab === "notes" && panel.notes !== null
            sourceComponent: NotesTab {
                notes: panel.notes.notes
                readNote: id => panel.notes.read(id)
                writeNote: (id, text) => panel.notes.write(id, text)
                newId: () => panel.notes.newId()
                onDeleteRequested: (id, text) => {
                    panel.notes.write(id, "")
                    panel.offerUndo("Note deleted", () => {
                        panel.notes.write(id, text)
                        if (notesTab.item)
                            notesTab.item.open(id)
                    })
                }
            }
        }
        Loader {
            objectName: "notificationsTab"
            anchors.fill: parent
            active: panel.tab === "notifications" && panel.history !== null
            sourceComponent: NotificationsTab {
                reducedMotion: panel.reducedMotion
                groups: panel.history.groups
                lastSeen: panel.history.lastSeen
                onOpenRequested: (id, entry, origin) => {
                    panel.history.markSeen(id)
                    if (entry)
                        panel.notificationClicked(entry, origin)
                }
                onRemoveRequested: id => panel.history.remove(id)
                onClearRequested: panel.history.clear()
            }
        }
        Loader {
            objectName: "timerTab"
            anchors.fill: parent
            active: panel.tab === "timer" && panel.timer !== null
            sourceComponent: TimerTab {
                timer: panel.timer
            }
        }
        Loader {
            objectName: "updatesTab"
            anchors.fill: parent
            active: panel.tab === "updates"
            sourceComponent: UpdatesTab {
                packages: panel.updatePackages
                onUpgradeRequested: panel.upgradeRequested()
            }
        }
        Loader {
            id: wifiSlot
            objectName: "wifiSlot"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            active: panel.tab === "wifi" && panel.wifiBackend !== null
            sourceComponent: WifiPanel {
                backend: panel.wifiBackend
                onBackRequested: panel.selectTab("home")
            }
        }
        Loader {
            id: weatherSlot
            objectName: "weatherSlot"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            active: panel.tab === "weather"
            onLoaded: {
                if (!panel.reducedMotion)
                    weatherEntrance.restart()
                else
                    opacity = 1
            }
            NumberAnimation {
                id: weatherEntrance
                target: weatherSlot
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutCubic
            }
            sourceComponent: WeatherPage {
                weather: panel.weather
                motion: panel.weatherMotion && !panel.reducedMotion
                onBackRequested: panel.selectTab("home")
                onCityPicked: place => panel.cityPicked(place)
                onForecastRequested: url => panel.linkRequested(url)
            }
        }
    }

    Loader {
        id: hardwareSlot
        objectName: "hardwareSlot"
        anchors.top: tabContent.top
        anchors.left: parent.left
        anchors.right: parent.right
        active: panel.hardwareActive || opacity > 0
        enabled: panel.hardwareActive
        visible: opacity > 0
        opacity: panel.hardwareActive ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
        sourceComponent: HardwarePanel {
            backend: panel.hardwareBackend
            linuxPower: panel.powerBackend
            reducedMotion: panel.reducedMotion
            availableHeight: Math.max(0, panel.availablePanelHeight - tabContent.y)
        }
    }

    Loader {
        id: powerSlot
        objectName: "powerSlot"
        anchors.top: tabContent.top
        anchors.left: parent.left
        anchors.right: parent.right
        active: panel.powerActive || opacity > 0
        enabled: panel.powerActive
        visible: opacity > 0
        opacity: panel.powerActive ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
        sourceComponent: SystemPanel {
            reducedMotion: panel.reducedMotion
            power: panel.powerBackend
            status: panel.batteryBackend
            wifiBackend: panel.wifiBackend
            devices: panel.btDevices
            sound: panel.sound
        }
    }

    Rectangle {
        objectName: "undoBar"
        visible: opacity > 0 && !panel.powerActive && !panel.hardwareActive
        opacity: panel.pendingUndo ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: undoRow.implicitWidth + 28
        height: 34
        radius: 17
        color: palette.button
        border.color: palette.dark
        Row {
            id: undoRow
            anchors.centerIn: parent
            spacing: 14
            Text {
                objectName: "undoText"
                anchors.verticalCenter: parent.verticalCenter
                text: panel.pendingUndo ? panel.pendingUndo.text : ""
                color: palette.windowText
                font.pixelSize: 12
            }
            Text {
                objectName: "undoButton"
                anchors.verticalCenter: parent.verticalCenter
                text: "Undo"
                color: undoArea.containsMouse ? Qt.lighter(palette.accent, 1.2) : palette.accent
                font.pixelSize: 12
                font.weight: Font.DemiBold
                MouseArea {
                    id: undoArea
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.runUndo()
                }
            }
        }
    }

    // Clicking anywhere else closes the menu.
    MouseArea {
        anchors.fill: parent
        visible: panel.menuOpen
        z: 9
        onClicked: panel.menuOpen = false
    }

    Rectangle {
        id: moreMenu
        objectName: "moreMenu"
        visible: panel.menuOpen
        z: 10
        x: tabs.width - width
        y: tabs.height + 6
        width: 150
        height: menuColumn.height + 12
        radius: 16
        color: palette.base
        border.color: palette.button

        Column {
            id: menuColumn
            x: 6
            y: 6
            width: parent.width - 12
            Repeater {
                model: panel.tools
                delegate: Rectangle {
                    required property var modelData
                    objectName: "menu-" + modelData.key
                    width: menuColumn.width
                    height: 36
                    radius: 10
                    color: itemArea.containsMouse ? palette.button : "transparent"
                    Row {
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9
                        Rectangle {
                            width: 24
                            height: 24
                            radius: 7
                            color: panel.extraTool === modelData.key ? palette.accent : palette.button
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                source: modelData.icon
                                color: panel.extraTool === modelData.key ? "#ffffff" : palette.windowText
                                isMask: true
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                    MouseArea {
                        id: itemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: panel.pickTool(modelData.key)
                    }
                }
            }
        }
    }
}
