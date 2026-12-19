import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "logic.js" as L

ColumnLayout {
    id: panel
    required property var status
    required property var power
    property var sound: null
    property var wifiBackend: null
    property var devices: []
    property bool reducedMotion: false
    property string page: "overview"
    property bool mixerOpen: false
    readonly property real fullVolume: 65536
    readonly property var output: sound?.defaultOutput ?? null
    readonly property var connectedWifi: wifiBackend?.networks?.find(network => network.active)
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
    readonly property bool interacting: area.hovered || !!wifiBackend?.busy || !!wifi.item?.interacting || !!power.busy
                                       || master.pressed || masterMute.pressed || wifiToggle.pressed || bluetoothToggle.pressed
                                       || mixerList.moving || appDrag.active
    spacing: 10

    function reset() {
        page = "overview"
        mixerOpen = false
        wifi.item?.clearSelection()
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
        padding: 10
        property color tone: "#80baff"
        background: Rectangle {
            radius: 19
            border.color: Qt.alpha(card.tone,0.25)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Qt.tint(card.palette.base,Qt.alpha(card.tone,0.12)) }
                GradientStop { position: 1; color: Qt.tint(card.palette.base,Qt.alpha(card.tone,0.018)) }
            }
        }
        Component.onCompleted: if (!panel.reducedMotion) enter.start()
        NumberAnimation { id: enter; target: card; property: "scale"; from: 0.955; to: 1; duration: 300; easing.type: Easing.OutBack }
        contentItem: ColumnLayout {
            spacing: 7
            QQC.Label {
                visible: text.length > 0
                text: card.title
                font.pixelSize: 14
                font.weight: Font.DemiBold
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

    RowLayout {
        visible: panel.page === "overview"
        Layout.fillWidth: true
        spacing: 10

        Card {
            Layout.fillWidth: true
            tone: "#64e8bc"
            Layout.preferredWidth: 380
            Layout.fillHeight: true
            PowerPanel {
                id: battery
                compact: true
                reducedMotion: panel.reducedMotion
                Layout.fillWidth: true
                backend: panel.power
                battery: panel.status
            }
            Item { Layout.fillHeight: true }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 390
            Layout.fillHeight: true
            spacing: 10

            Card {
                tone: "#65cfff"
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    QQC.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.bold: true
                        text: panel.status.wifi ? qsTr("Wi-Fi") : qsTr("Wi-Fi · Off")
                    }
                    PillButton {
                        id: wifiToggle
                        primary: panel.status.wifi
                        icon.name: "network-wireless"
                        text: panel.status.wifi ? qsTr("Turn off") : qsTr("Turn on")
                        enabled: typeof panel.status.setWifi === "function" && !panel.wifiBackend?.busy
                        onClicked: panel.status.setWifi(!panel.status.wifi)
                    }
                    PillButton {
                        visible: panel.status.wifi && !!panel.wifiBackend
                        icon.name: "view-refresh"
                        Accessible.name: qsTr("Refresh")
                        enabled: !panel.wifiBackend?.busy
                        onClicked: panel.wifiBackend.refresh(true)
                    }
                }
                Loader {
                    id: wifi
                    Layout.fillWidth: true
                    active: panel.status.wifi && !!panel.wifiBackend
                    visible: active
                    sourceComponent: WifiPanel {
                        objectName: "inlineWifi"
                        embedded: true
                        backend: panel.wifiBackend
                    }
                }
            }

            Card {
                tone: "#ad9aff"
                Layout.fillWidth: true
                RowLayout {
                    Layout.fillWidth: true
                    QQC.Label {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: !panel.status.bluetooth ? qsTr("Bluetooth · Off")
                            : panel.devices.length
                              ? panel.devices.map(device => device.name + (device.battery >= 0 ? " " + device.battery + "%" : "")).join(" · ")
                              : qsTr("On · No connected devices")
                    }
                    PillButton {
                        id: bluetoothToggle
                        primary: panel.status.bluetooth
                        icon.name: "bluetooth"
                        text: panel.status.bluetooth ? qsTr("Turn off") : qsTr("Turn on")
                        enabled: typeof panel.status.setBluetooth === "function"
                        onClicked: panel.status.setBluetooth(!panel.status.bluetooth)
                    }
                }
            }

            Card {
                title: qsTr("Sound")
                tone: "#f3a3cc"
                Layout.fillWidth: true
                QQC.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: palette.placeholderText
                    text: panel.output ? L.deviceLabel(panel.output.description, panel.output.ports?.[panel.output.activePortIndex]?.description || "")
                                       : qsTr("No audio output available")
                }
                RowLayout {
                    Layout.fillWidth: true
                    AudioSlider {
                        id: master
                        palette.accent: "#efa4cf"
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
            }
        }
    }

    Item {
        id: mixerSection
        visible: panel.page === "overview" && (panel.mixerOpen || implicitHeight > 0)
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


}
