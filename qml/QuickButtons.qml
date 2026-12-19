import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

Row {
    id: quick
    spacing: 6
    property var battery: null
    property bool reducedMotion: false
    property var hardware: null
    property var sampled: ({})
    readonly property var speeds: hardwareActive ? hardware?.data || ({}) : sampled
    readonly property int rpm: Math.max(0, speeds.cpuFan || 0, speeds.gpuFan || 0)
    function rpmText(value) {
        return typeof value === "number" && value >= 0 ? value + " RPM" : "—"
    }
    Timer {
        interval: 3000
        triggeredOnStart: true
        repeat: true
        running: quick.visible && quick.enabled && !quick.hardwareActive && typeof quick.hardware?.requestFanSpeeds === "function"
        onTriggered: quick.hardware.requestFanSpeeds()
        onRunningChanged: if (!running) quick.sampled = ({})
    }
    Connections {
        target: quick.hardware
        ignoreUnknownSignals: true
        function onFanSpeedsReady(values) { if (!quick.hardwareActive && quick.visible && quick.enabled) quick.sampled = values }
    }
    property bool powerActive: false
    property bool hardwareActive: false
    signal powerRequested()
    signal hardwareRequested()

    PillButton {
        objectName: "qb-hardware"
        toolbar: true
        reducedMotion: quick.reducedMotion
        accentTone: "#6acfff"
        Accessible.name: qsTr("CTRL Hardware Control")
        checked: quick.hardwareActive
        width: 30
        height: 30
        padding: 0
        hoverEnabled: true
        contentItem: Item {
            Kirigami.Icon {
                id: rotor
                objectName: "toolbarFan"
                anchors.centerIn: parent
                width: 19; height: 19
                source: Qt.resolvedUrl("fan.svg")
                isMask: true
                color: quick.rpm > 0 && palette.windowText.hslLightness > .5 ? "#81dbff" : palette.windowText
                readonly property bool spinning: visible && enabled && !quick.reducedMotion && quick.rpm > 0
                RotationAnimator on rotation {
                    id: spin
                    objectName: "toolbarSpin"
                    running: rotor.spinning
                    from: 0; to: 360; loops: Animation.Infinite
                    duration: Math.max(500, Math.min(2600, Math.round(3100000 / Math.max(1, quick.rpm))))
                }
            }
        }
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: Accessible.name + "\nCPU  " + quick.rpmText(quick.speeds.cpuFan) + "   ·   GPU  " + quick.rpmText(quick.speeds.gpuFan)
        onClicked: quick.hardwareRequested()
    }

    PillButton {
        id: systemButton
        toolbar: true
        accentTone: "#6be5b3"
        reducedMotion: quick.reducedMotion
        objectName: "qb-battery"
        readonly property int level: quick.battery?.battery ?? -1
        readonly property bool charging: quick.battery?.batteryState === "Charging"
        checked: quick.powerActive
        width: badge.implicitWidth + 18
        height: 30
        padding: 0
        hoverEnabled: true
        Accessible.name: qsTr("System and battery")
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: Accessible.name
        onClicked: quick.powerRequested()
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
