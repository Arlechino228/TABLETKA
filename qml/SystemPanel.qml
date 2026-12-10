import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "logic.js" as L

ColumnLayout {
    id: panel
    required property var status
    required property var power
    property bool windowsPower: false
    signal hardwareRequested()
    property var sound: null
    property var wifiBackend: null
    property var devices: []
    property string page: "overview"
    property bool mixerOpen: false
    readonly property real fullVolume: 65536
    readonly property var output: sound?.defaultOutput ?? null
    readonly property var connectedWifi: wifiBackend?.networks?.find(network => network.active)
    function radioLabel(status) {
        switch (status) {
        case "on": return qsTr("On")
        case "off": return qsTr("Off")
        case "no-adapter": return qsTr("No adapter reported")
        default: return qsTr("Status unavailable")
        }
    }
    readonly property var apps: sound?.apps ?? []
    readonly property var groups: {
        const result = Object.create(null)
        for (const stream of apps) {
            if (!stream)
                continue
            const properties = stream.properties ?? {}
            const appId = properties["application.id"]
            const name = properties["application.name"] || stream.client?.name || stream.name || qsTr("Unknown application")
            const binary = properties["application.process.binary"]
            const key = appId ? "app:" + appId : binary ? "binary:" + binary + ":" + name
                                                        : "stream:" + stream.index
            if (!result[key])
                result[key] = { name, icon: properties["application.icon_name"] || stream.iconName || appId || name.toLowerCase(), streams: [] }
            result[key].streams.push(stream)
        }
        return result
    }
    readonly property var groupKeys: Object.keys(groups)
    readonly property bool interacting: (windowsPower && page !== "overview")
                                       || area.hovered || !!wifiBackend?.busy || !!wifi.item?.interacting || !!power.busy
                                       || battery.pending !== "" || master.pressed || masterMute.pressed || wifiToggle.pressed || bluetoothToggle.pressed
                                       || mixerList.moving || appDrag.active
    spacing: 10

    function reset() {
        page = "overview"
        mixerOpen = false
        battery.pending = ""
    }
    function openDetail(detail) {
        page = detail
        refreshDetail()
    }
    property bool detailRefreshPending: false
    function refreshDetail() {
        const detail = page
        detailRefreshPending = ["networks", "devices"].includes(detail) && !!status.connectionDetailsBusy
        if (detailRefreshPending)
            return
        if (detail === "networks")
            status.refreshNetworks()
        else if (detail === "devices")
            status.refreshDevices()
    }
    Connections {
        target: panel.windowsPower ? panel.status : null
        ignoreUnknownSignals: true
        function onConnectionDetailsChanged() {
            if (panel.detailRefreshPending && !panel.status.connectionDetailsBusy)
                Qt.callLater(panel.refreshDetail)
        }
    }
    function syncGroups() {
        for (let i = streamGroups.count - 1; i >= 0; --i) {
            if (!groups[streamGroups.get(i).groupKey])
                streamGroups.remove(i)
        }
        const existing = new Set()
        for (let i = 0; i < streamGroups.count; ++i)
            existing.add(streamGroups.get(i).groupKey)
        for (const key of groupKeys) {
            if (!existing.has(key))
                streamGroups.append({ groupKey: key })
        }
    }

    onGroupKeysChanged: Qt.callLater(panel.syncGroups)
    Component.onCompleted: {
        syncGroups()
        if (wifiBackend)
            wifiBackend.refresh(false)
    }
    ListModel { id: streamGroups }
    HoverHandler { id: area; blocking: false }

    // A disconnected stream can destroy its delegate before the slider is released.
    QtObject {
        id: appDrag
        property int count: 0
        readonly property bool active: count > 0
    }

    component Card: QQC.Control {
        id: card
        default property alias body: bodyLayout.data
        property string title
        property string glyph
        padding: 10
        background: Rectangle { radius: 16; color: palette.base }
        contentItem: ColumnLayout {
            spacing: 7
            RowLayout {
                visible: card.title.length > 0
                Kirigami.Icon {
                    visible: panel.windowsPower && !!card.glyph
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    source: visible ? "qrc:/windows-icons/" + card.glyph + ".svg" : ""
                    isMask: true
                    color: card.palette.windowText
                }
                QQC.Label {
                    text: card.title
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
            }
            ColumnLayout {
                id: bodyLayout
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 7
            }
        }
    }

    component AudioSlider: PillSlider {
        from: 0
        to: 100
        stepSize: 1
    }

    GridLayout {
        visible: panel.page === "overview"
        Layout.fillWidth: true
        columns: panel.windowsPower && panel.width < 630 ? 1 : 2
        columnSpacing: 10
        rowSpacing: 10

        Card {
            Layout.fillWidth: true
            Layout.preferredWidth: 380
            Layout.fillHeight: true
            PowerPanel {
                id: battery
                compact: true
                Layout.fillWidth: true
                backend: panel.power
                windowsPower: panel.windowsPower
                onHardwareRequested: panel.hardwareRequested()
                battery: panel.status
            }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            id: overviewControls
            Layout.fillWidth: true
            Layout.preferredWidth: 390
            Layout.fillHeight: true
            spacing: 10
            QQC.Label {
                visible: panel.windowsPower
                text: qsTr("Connectivity")
                font.weight: Font.DemiBold
            }

            Card {
                title: qsTr("Wi-Fi")
                glyph: "wifi"
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    QQC.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: panel.windowsPower
                            ? (panel.status.wifiNetwork
                               ? panel.status.wifiNetwork + (panel.status.wifiSignal >= 0 ? " · " + panel.status.wifiSignal + "%" : "")
                               : panel.radioLabel(panel.status.wifiStatus))
                            : !panel.status.wifi ? qsTr("Off") : panel.connectedWifi?.ssid || qsTr("On")
                    }
                    PillButton {
                        id: wifiToggle
                        text: panel.status.wifi ? qsTr("Turn off") : qsTr("Turn on")
                        enabled: typeof panel.status.setWifi === "function" && (panel.windowsPower
                                 ? !panel.status.radioBusy && ["on", "off"].includes(panel.status.wifiStatus)
                                 : !panel.wifiBackend?.busy)
                        onClicked: panel.status.setWifi(!panel.status.wifi)
                    }
                    PillButton {
                        objectName: "systemAvailableNetworks"
                        text: qsTr("Networks")
                        enabled: panel.windowsPower || panel.wifiBackend !== null
                        onClicked: panel.windowsPower ? panel.openDetail("networks") : panel.page = "wifi"
                    }
                }
            }

            Card {
                title: qsTr("Bluetooth")
                glyph: "bluetooth"
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    QQC.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: panel.windowsPower ? panel.radioLabel(panel.status.bluetoothStatus)
                            : !panel.status.bluetooth ? qsTr("Off")
                            : panel.devices.length
                              ? panel.devices.map(device => device.name + (device.battery >= 0 ? " " + device.battery + "%" : "")).join(" · ")
                              : qsTr("On · No connected devices")
                    }
                    PillButton {
                        id: bluetoothToggle
                        text: panel.status.bluetooth ? qsTr("Turn off") : qsTr("Turn on")
                        enabled: typeof panel.status.setBluetooth === "function" && (!panel.windowsPower
                                 || !panel.status.radioBusy && ["on", "off"].includes(panel.status.bluetoothStatus))
                        onClicked: panel.status.setBluetooth(!panel.status.bluetooth)
                    }
                    PillButton {
                        visible: panel.windowsPower
                        objectName: "systemDevices"
                        text: qsTr("Devices")
                        onClicked: panel.openDetail("devices")
                    }
                }
            }

            QQC.Label {
                Layout.fillWidth: true
                visible: panel.windowsPower && !!panel.status.radioError
                text: visible ? panel.status.radioError : ""
                wrapMode: Text.Wrap
            }

            Card {
                parent: panel.page === "sound" ? soundDetail : overviewControls
                objectName: "systemSoundCard"
                visible: panel.page === "overview" || panel.page === "sound"
                title: qsTr("Sound")
                glyph: "sound"
                Layout.fillWidth: true
                QQC.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: palette.placeholderText
                    text: panel.output ? L.deviceLabel(panel.output.description, panel.output.ports?.[panel.output.activePortIndex]?.description || "")
                                       : qsTr("No audio output available")
                }
                QQC.ComboBox {
                    visible: panel.windowsPower && count > 1
                    Layout.fillWidth: true
                    Accessible.name: qsTr("Audio output")
                    model: panel.windowsPower ? panel.sound?.outputs ?? [] : []
                    textRole: "description"
                    currentIndex: model.findIndex(device => device === panel.output)
                    onActivated: index => model[index].default = true
                }
                RowLayout {
                    Layout.fillWidth: true
                    AudioSlider {
                        id: master
                        objectName: "systemMasterVolume"
                        Accessible.name: qsTr("Master volume")
                        Layout.fillWidth: true
                        enabled: panel.output !== null && panel.output.volumeWritable !== false
                        value: panel.output ? panel.output.volume / panel.fullVolume * 100 : 0
                        onMoved: panel.output.volume = Math.round(value / 100 * panel.fullVolume)
                    }
                    QQC.Label { text: panel.output ? Math.round(panel.output.volume / panel.fullVolume * 100) + "%" : "—" }
                    PillButton {
                        id: masterMute
                        text: panel.output?.muted ? qsTr("Unmute") : qsTr("Mute")
                        enabled: panel.output !== null
                        onClicked: panel.output.muted = !panel.output.muted
                    }
                }
                PillButton {
                    objectName: "systemMixerToggle"
                    Layout.fillWidth: true
                    text: panel.mixerOpen ? qsTr("Hide Volume Mixer") : qsTr("Volume Mixer")
                    onClicked: panel.mixerOpen = !panel.mixerOpen
                }
                PillButton {
                    visible: panel.windowsPower && panel.page !== "sound"
                    objectName: "systemSoundSettings"
                    Layout.fillWidth: true
                    text: qsTr("Sound settings")
                    onClicked: panel.openDetail("sound")
                }
            }
        }
    }

    RowLayout {
        visible: panel.windowsPower && ["networks", "devices", "sound"].includes(panel.page)
        Layout.fillWidth: true
        PillButton {
            objectName: "systemDetailBack"
            text: qsTr("Back")
            icon.source: "qrc:/windows-icons/back.svg"
            onClicked: panel.page = "overview"
        }
        QQC.Label {
            Layout.fillWidth: true
            text: panel.page === "networks" ? qsTr("Wi-Fi networks")
                  : panel.page === "devices" ? qsTr("Connected devices") : qsTr("Sound settings")
            font.weight: Font.DemiBold
        }
        PillButton {
            visible: panel.page !== "sound"
            text: qsTr("Refresh")
            enabled: !panel.status.connectionDetailsBusy
            onClicked: panel.page === "networks" ? panel.status.refreshNetworks(true) : panel.status.refreshDevices()
        }
    }

    Card {
        visible: panel.windowsPower && panel.page === "networks"
        Layout.fillWidth: true
        QQC.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: panel.status.wifiNetwork ? qsTr("Connected to %1").arg(panel.status.wifiNetwork)
                                           : panel.radioLabel(panel.status.wifiStatus)
        }
        QQC.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            visible: text.length > 0
            text: panel.status.connectionDetailsError || (panel.status.connectionDetailsBusy ? qsTr("Checking networks…")
                 : !panel.status.availableNetworks?.length ? qsTr("No Wi-Fi networks reported.") : "")
        }
        Repeater {
            model: panel.windowsPower && panel.page === "networks" ? panel.status.availableNetworks : []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                QQC.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: parent.modelData.name
                }
                QQC.Label { text: parent.modelData.quality + "%" }
                PillButton {
                    visible: parent.modelData.connected || !!parent.modelData.profile && parent.modelData.connectable
                    text: parent.modelData.connected ? qsTr("Disconnect") : qsTr("Connect")
                    enabled: !panel.status.connectionDetailsBusy
                    onClicked: panel.status.changeNetwork(parent.modelData.adapter, parent.modelData.profile, parent.modelData.connected)
                }
                QQC.Label {
                    visible: !parent.modelData.connected && !parent.modelData.profile
                    text: qsTr("No saved profile")
                    color: palette.placeholderText
                }
            }
        }
    }

    Card {
        visible: panel.windowsPower && panel.page === "devices"
        Layout.fillWidth: true
        title: qsTr("Paired Bluetooth devices")
        glyph: "bluetooth"
        QQC.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            visible: text.length > 0
            text: panel.status.connectionDetailsError || (panel.status.connectionDetailsBusy ? qsTr("Checking devices…")
                  : !panel.status.pairedDevices?.length ? qsTr("No paired Bluetooth devices reported.") : "")
        }
        Repeater {
            model: panel.windowsPower && panel.page === "devices" ? panel.status.pairedDevices : []
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                QQC.Label { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.modelData.name }
                QQC.Label { text: parent.modelData.connected === true ? qsTr("Connected") : qsTr("Paired") }
            }
        }
    }

    Card {
        visible: panel.windowsPower && panel.page === "devices"
        Layout.fillWidth: true
        title: qsTr("Audio outputs")
        glyph: "sound"
        QQC.Label {
            visible: !panel.sound?.outputs?.length
            text: qsTr("No audio output available")
            color: palette.placeholderText
        }
        Repeater {
            model: panel.windowsPower && panel.page === "devices" ? panel.sound?.outputs ?? [] : []
            delegate: RowLayout {
                id: endpoint
                required property var modelData
                Layout.fillWidth: true
                QQC.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: endpoint.modelData.description
                }
                PillButton {
                    readonly property bool selected: endpoint.modelData === panel.output
                    text: selected ? qsTr("Active") : qsTr("Use output")
                    enabled: !selected
                    onClicked: endpoint.modelData.default = true
                }
            }
        }
    }

    ColumnLayout {
        id: soundDetail
        objectName: "systemSoundDetail"
        visible: panel.page === "sound"
        Layout.fillWidth: true
    }

    Item {
        id: mixerSection
        visible: (panel.page === "overview" || panel.page === "sound") && (panel.mixerOpen || implicitHeight > 0)
        Layout.fillWidth: true
        implicitHeight: panel.mixerOpen ? mixerCard.implicitHeight : 0
        clip: true
        Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Card {
            id: mixerCard
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            title: qsTr("Application volume")
            enabled: panel.mixerOpen

            QQC.Label {
                visible: panel.groupKeys.length === 0
                text: qsTr("No applications are playing audio")
                color: palette.placeholderText
            }

            ListView {
                id: mixerList
                visible: count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(count, 4) * 38
                model: streamGroups
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
                delegate: RowLayout {
                    id: app
                    required property string groupKey
                    readonly property var group: panel.groups[groupKey]
                    readonly property var streams: group?.streams ?? []
                    readonly property var adjustable: streams.filter(stream => stream.hasVolume !== false && stream.volumeWritable !== false)
                    readonly property bool muted: streams.length > 0 && streams.every(stream => stream.muted)
                    readonly property real percent: streams.length ? Math.max(...streams.map(stream => stream.volume)) / panel.fullVolume * 100 : 0
                    property bool holding: false
                    width: ListView.view.width - (ListView.view.interactive ? 14 : 0)
                    height: 38
                    spacing: 10

                    Component.onDestruction: if (holding) appDrag.count--
                    Kirigami.Icon {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        source: app.group?.icon ?? ""
                        fallback: "application-x-executable"
                    }
                    QQC.Label {
                        Layout.preferredWidth: 170
                        elide: Text.ElideRight
                        text: app.group?.name ?? ""
                    }
                    AudioSlider {
                        objectName: "streamVolume-" + app.groupKey
                        Accessible.name: qsTr("Volume for %1").arg(app.group?.name ?? "")
                        Layout.fillWidth: true
                        enabled: app.adjustable.length > 0
                        value: app.percent
                        onMoved: {
                            const volume = Math.round(value / 100 * panel.fullVolume)
                            for (const stream of app.adjustable) {
                                if (stream.volume !== volume)
                                    stream.volume = volume
                            }
                        }
                        onPressedChanged: {
                            if (pressed === app.holding)
                                return
                            app.holding = pressed
                            appDrag.count += pressed ? 1 : -1
                        }
                    }
                    QQC.Label {
                        Layout.preferredWidth: 42
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(app.percent) + "%"
                    }
                    PillButton {
                        objectName: "streamMute-" + app.groupKey
                        Layout.preferredWidth: 72
                        text: app.muted ? qsTr("Unmute") : qsTr("Mute")
                        onClicked: {
                            const muted = !app.muted
                            for (const stream of app.streams)
                                stream.muted = muted
                        }
                    }
                }
            }
        }
    }

    Loader {
        id: wifi
        Layout.fillWidth: true
        active: panel.page === "wifi" && panel.wifiBackend !== null
        sourceComponent: WifiPanel {
            backend: panel.wifiBackend
            backLabel: qsTr("System")
            onBackRequested: panel.page = "overview"
        }
    }
}
