import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: view
    required property var backend
    required property var battery
    property bool compact: false
    property bool windowsPower: false
    signal hardwareRequested()
    readonly property bool charging: battery.batteryState === "Charging"
    property string pending: ""
    spacing: 12

    readonly property var actions: [
        { key: "shutdown", label: qsTr("Shutdown"), icon: "system-shutdown", confirm: true },
        { key: "restart", label: qsTr("Restart"), icon: "system-reboot", confirm: true },
        { key: "sleep", label: qsTr("Sleep"), icon: "system-suspend", confirm: view.windowsPower },
        { key: "hibernate", label: qsTr("Hibernate"), icon: "system-suspend-hibernate", confirm: true },
        { key: "lock", label: qsTr("Lock screen"), icon: "system-lock-screen" },
        { key: "logout", label: qsTr("Log out"), icon: "system-log-out", confirm: true }
    ]
    readonly property var profiles: [
        { key: "power-saver", label: qsTr("Power Saver"), icon: "battery-low" },
        { key: "balanced", label: qsTr("Balanced"), icon: "speedometer" },
        { key: "performance", label: qsTr("Performance"), icon: "power-profile-performance" }
    ]

    function minutesText(minutes) {
        if (minutes < 0)
            return "—"
        const hours = Math.floor(minutes / 60)
        const rest = minutes % 60
        return hours > 0 ? qsTr("%1 h %2 min").arg(hours).arg(rest) : qsTr("%1 min").arg(rest)
    }

    component PowerButton: PillButton {
        id: button
        implicitHeight: 34
        hoverEnabled: true
        icon.width: 16
        icon.height: 16
        icon.color: palette.windowText
        font.pixelSize: 12

    }

    Text {
        text: view.windowsPower ? qsTr("Battery") : view.compact ? qsTr("Battery & power") : qsTr("Battery & Power Center")
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: palette.windowText
    }

    PillButton {
        visible: view.windowsPower
        text: qsTr("Hardware & Performance")
        onClicked: view.hardwareRequested()
    }

    GridLayout {
        Layout.fillWidth: true
        columns: view.compact ? 1 : 2
        columnSpacing: 14
        rowSpacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 8

            RowLayout {
                spacing: 14

                Item {
                    implicitWidth: 134
                    implicitHeight: 46
                    Rectangle {
                        width: parent.width - 6
                        height: parent.height
                        radius: 11
                        color: palette.base
                        border.color: palette.placeholderText
                        border.width: 1

                        Item {
                            anchors.fill: parent
                            anchors.margins: 5
                            Rectangle {
                                property real level: 0
                                height: parent.height
                                width: parent.width * level / 100
                                radius: Math.min(width / 2, 6)
                                color: view.charging ? "#80d9a0" : palette.windowText
                                Component.onCompleted: Qt.callLater(() => {
                                    level = Qt.binding(() => Math.max(0, Math.min(100, view.battery.battery)))
                                })
                                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 4
                        height: 15
                        radius: 2
                        color: palette.placeholderText
                    }
                    Image {
                        anchors.centerIn: parent
                        width: 22
                        height: 22
                        source: "charging.svg"
                        visible: view.charging
                    }
                }
                ColumnLayout {
                    spacing: 1
                    Text {
                        text: view.battery.battery < 0 ? "—" : view.battery.battery + "%"
                        color: view.charging ? "#80d9a0" : palette.windowText
                        font.pixelSize: 27
                    }
                    Text {
                        text: view.battery.batteryState || qsTr("Battery unavailable")
                        color: palette.placeholderText
                        font.pixelSize: 12
                    }
                }
            }

            GridLayout {
                columns: 2
                columnSpacing: 18
                rowSpacing: 5
                Repeater {
                    model: [
                        view.battery.batteryState === "Charging" ? qsTr("Charging power")
                          : view.battery.batteryState === "Discharging" ? qsTr("Discharging power") : qsTr("Battery power"),
                        view.battery.batteryWatts >= 0 ? qsTr("%1 W").arg(view.battery.batteryWatts.toFixed(1)) : "—",
                        qsTr("Remaining time"), view.minutesText(view.battery.batteryState === "Discharging" ? view.battery.batteryMinutes : -1),
                        qsTr("Time until charged"), view.minutesText(view.battery.batteryState === "Charging" ? view.battery.batteryMinutes : -1),
                        qsTr("Battery health"), view.battery.batteryHealth < 0 ? "—" : view.battery.batteryHealth + "%"
                    ].concat(view.windowsPower ? [
                        qsTr("Design capacity"), view.battery.designCapacity > 0 ? qsTr("%1 Wh").arg((view.battery.designCapacity / 1000).toFixed(1)) : "—",
                        qsTr("Full charge capacity"), view.battery.fullChargeCapacity > 0 ? qsTr("%1 Wh").arg((view.battery.fullChargeCapacity / 1000).toFixed(1)) : "—",
                        qsTr("Battery wear"), view.battery.batteryHealth >= 0 ? (100 - view.battery.batteryHealth) + "%" : "—"
                    ] : [])
                    Text {
                        required property string modelData
                        required property int index
                        text: modelData
                        font.pixelSize: 12
                        color: index % 2 ? palette.windowText : palette.placeholderText
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            columns: 2
            columnSpacing: 6
            rowSpacing: 6
            QQC.Label {
                visible: view.windowsPower
                Layout.columnSpan: 2
                text: qsTr("Power Actions")
                font.bold: true
            }

            Repeater {
                model: view.actions
                PowerButton {
                    required property var modelData
                    Layout.fillWidth: true
                    objectName: "power-" + modelData.key
                    enabled: view.backend.actions.includes(modelData.key) && !view.backend.busy
                    text: modelData.label
                    icon.name: view.windowsPower ? "" : modelData.icon
                    icon.source: view.windowsPower ? "qrc:/windows-icons/"
                        + (modelData.key === "lock" ? "lock" : modelData.key === "logout" ? "logout"
                           : modelData.key === "restart" ? "updates" : modelData.key === "sleep" || modelData.key === "hibernate" ? "idle" : "power")
                        + ".svg" : ""
                    onClicked: {
                        if (modelData.confirm)
                            view.pending = modelData.key
                        else {
                            view.pending = ""
                            view.backend.perform(modelData.key, false)
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        visible: view.pending !== ""
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            color: palette.windowText
            font.pixelSize: 12
            text: view.pending ? qsTr("Confirm %1? Save any open work first.").arg(view.actions.find(a => a.key === view.pending).label) : ""
        }
        PowerButton {
            objectName: "power-cancel"
            text: qsTr("Cancel")
            onClicked: view.pending = ""
        }
        PowerButton {
            objectName: "power-confirm"
            text: qsTr("Confirm")
            enabled: !view.backend.busy && view.backend.actions.includes(view.pending)
            onClicked: {
                const action = view.pending
                view.pending = ""
                view.backend.perform(action, true)
            }
        }
    }

    Text {
        visible: view.windowsPower
        text: qsTr("Performance · Windows power plans")
        color: palette.windowText
        font.bold: true
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: view.profiles
            PowerButton {
                required property var modelData
                objectName: "profile-" + modelData.key
                Layout.fillWidth: true
                enabled: !view.backend.busy && view.backend.profiles.includes(modelData.key)
                checked: view.backend.activeProfile === modelData.key
                text: modelData.label
                icon.name: view.windowsPower ? "" : modelData.icon
                icon.source: view.windowsPower ? "qrc:/windows-icons/"
                    + (modelData.key === "power-saver" ? "battery" : modelData.key === "balanced" ? "behaviour" : "effects")
                    + ".svg" : ""
                onClicked: {
                    view.pending = ""
                    view.backend.setProfile(modelData.key)
                }
            }
        }
    }

    PillButton {
        visible: view.windowsPower
        Layout.fillWidth: true
        text: qsTr("Windows Power Mode settings")
        onClicked: view.battery.openSystemSettings("powersleep")
    }

    RowLayout {
        visible: view.windowsPower && !!view.backend.powerMode
        Layout.fillWidth: true
        QQC.Label {
            Layout.fillWidth: true
            text: qsTr("Power Mode · Current power source")
            wrapMode: Text.Wrap
        }
        QQC.ComboBox {
            Accessible.name: qsTr("Windows Power Mode")
            readonly property var modes: ["power-saver", "balanced", "performance"]
            model: [qsTr("Best power efficiency"), qsTr("Balanced"), qsTr("Best performance")]
            currentIndex: modes.indexOf(view.backend.powerMode)
            onActivated: index => view.backend.setPowerMode(modes[index])
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: view.backend.error
        wrapMode: Text.Wrap
        color: palette.windowText
        font.pixelSize: 12
    }
}
