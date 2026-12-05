import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

Row {
    id: quick
    spacing: 6
    property var battery: null
    property bool powerActive: false
    property bool hardwareActive: false
    signal powerRequested()
    signal hardwareRequested()

    QQC.Button {
        objectName: "qb-hardware"
        Accessible.name: qsTr("CTRL Hardware Control")
        width: 30
        height: 30
        hoverEnabled: true
        icon.source: Qt.resolvedUrl("fan.svg")
        icon.width: 15
        icon.height: 15
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: Accessible.name
        onClicked: quick.hardwareRequested()
        background: Rectangle { radius: 15; color: quick.hardwareActive ? palette.button : palette.base }
    }

    QQC.Button {
        id: systemButton
        objectName: "qb-battery"
        readonly property int level: quick.battery?.battery ?? -1
        readonly property bool charging: quick.battery?.batteryState === "Charging"
        width: badge.implicitWidth + 18
        height: 30
        hoverEnabled: true
        Accessible.name: qsTr("System and battery")
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: Accessible.name
        onClicked: quick.powerRequested()
        background: Rectangle { radius: 15; color: quick.powerActive ? palette.button : palette.base }
        contentItem: Item {
            Row {
                id: badge
                anchors.centerIn: parent
                spacing: 4
                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: 15
                    source: systemButton.charging ? Qt.resolvedUrl("charging.svg")
                            : systemButton.level < 0 ? "preferences-system"
                            : "battery-" + String(Math.round(systemButton.level / 20) * 20).padStart(3, "0")
                    color: systemButton.charging ? "#80d9a0" : palette.windowText
                    isMask: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: systemButton.level >= 0
                    text: systemButton.level + "%"
                    color: palette.windowText
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
