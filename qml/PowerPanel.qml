import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: view
    required property var backend
    required property var battery
    property bool compact: false
    readonly property bool charging: battery.batteryState === "Charging"
    property bool reducedMotion: false
    spacing: 10

    readonly property var actions: [
        { key: "shutdown", label: qsTr("Shutdown"), icon: "system-shutdown", confirm: true },
        { key: "restart", label: qsTr("Restart"), icon: "system-reboot", confirm: true },
        { key: "sleep", label: qsTr("Sleep"), icon: "system-suspend" },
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
        text: view.compact ? qsTr("Battery & power") : qsTr("Battery & Power Center")
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: palette.windowText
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
                Layout.fillWidth: true
                spacing: 16
                Item {
                    id: gauge
                    implicitWidth: 108
                    implicitHeight: 108
                    readonly property color tone: view.charging ? "#68efbb" : view.battery.battery < 20 ? "#ff9286" : "#80caff"
                    readonly property real fraction: Math.min(1, Math.max(0,view.battery.battery / 100))
                    Repeater {
                        model: 48
                        Item {
                            required property int index
                            anchors.fill: parent
                            rotation: index * 7.5
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 2
                                width: 4
                                height: 10
                                radius: 2
                                color: parent.index < Math.round(gauge.fraction * 48) ? gauge.tone : Qt.alpha(palette.windowText,0.13)
                            }
                        }
                    }
                    Item {
                        anchors.fill: parent
                        visible: view.charging && !view.reducedMotion
                        RotationAnimator on rotation {
                            running: view.visible && view.charging && !view.reducedMotion
                            from: 0; to: 360; duration: 3800; loops: Animation.Infinite
                        }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 9; height: 9; radius: 5; color: "white" }
                    }
                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.pixelSize: 24; font.weight: Font.DemiBold
                            text: view.battery.battery < 0 ? "—" : view.battery.battery + "%"
                            color: palette.windowText
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: view.battery.batteryState || "—"
                            font.pixelSize: 10
                            color: palette.windowText
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: [
                            [view.charging ? qsTr("Charging power") : qsTr("Power draw"),view.battery.batteryWatts >= 0 ? view.battery.batteryWatts.toFixed(1)+" W" : "—"],
                            [view.charging ? qsTr("Until full") : qsTr("Time left"),view.minutesText(view.battery.batteryMinutes)],
                            [qsTr("Battery health"),view.battery.batteryHealth < 0 ? "—" : view.battery.batteryHealth+"%"]
                        ]
                        Rectangle {
                            id: stat
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 30
                            radius: 9
                            color: Qt.alpha(palette.windowText,0.06)
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 9; anchors.rightMargin: 9
                                Text { text: stat.modelData[0]; color: palette.windowText; font.pixelSize: 12; Layout.fillWidth: true; elide: Text.ElideRight }
                                Text { text: stat.modelData[1]; color: palette.windowText; font.pixelSize: 13; font.bold: true }
                            }
                        }
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            columns: 2
            Text {
                Layout.columnSpan: 2
                text: qsTr("Hold 1.5 s to activate · Release to cancel")
                color: palette.placeholderText
                font.pixelSize: 11
            }
            columnSpacing: 6
            rowSpacing: 6

            Repeater {
                model: view.actions
                HoldAction {
                    reducedMotion: view.reducedMotion
                    tint: modelData.key === "shutdown" ? "#ff8799" : modelData.key === "restart" ? "#ffbd86" : "#93bfff"
                    required property var modelData
                    Layout.fillWidth: true
                    objectName: "power-" + modelData.key
                    enabled: view.backend.actions.includes(modelData.key) && !view.backend.busy
                    text: modelData.label
                    icon.name: modelData.icon
                    onCompletedHold: view.backend.perform(modelData.key, !!modelData.confirm)
                }
            }
        }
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
                primary: checked
                checked: view.backend.activeProfile === modelData.key
                text: modelData.label
                icon.name: modelData.icon
                onClicked: {
                    view.backend.setProfile(modelData.key)
                }
            }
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
