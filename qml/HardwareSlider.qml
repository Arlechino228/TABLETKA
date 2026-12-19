import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

ColumnLayout {
    id: control
    required property string label
    required property string description
    required property real current
    required property int minimum
    required property int maximum
    property int step: 1
    property string unit: ""
    property bool supported: true
    property bool canWrite: false
    property bool canRestore: false
    readonly property bool holding: slider.pressed
    property int draft: 0
    property color tone: "#70caff"
    signal applied(int value)
    signal restore()
    spacing: 2

    onCurrentChanged: if (!slider.pressed) draft = current
    Component.onCompleted: draft = current

    RowLayout {
        Layout.fillWidth: true
        Text { text: control.label; wrapMode: Text.Wrap; color: palette.windowText; font.pixelSize: 12; Layout.fillWidth: true }
        Text {
            text: !control.supported ? "—" : control.draft + control.unit
            color: palette.base.hslLightness < 0.5 ? control.tone : Qt.darker(control.tone,1.9)
            font.pixelSize: 15
            font.bold: true
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Text { text: control.supported ? control.minimum + control.unit : ""; color: palette.placeholderText; font.pixelSize: 10 }
        PillSlider {
            id: slider
            Accessible.description: control.description
            Accessible.name: control.label
            background: Rectangle {
                x: slider.leftPadding
                anchors.verticalCenter: parent.verticalCenter
                width: slider.availableWidth
                height: 6
                radius: 3
                color: Qt.alpha(palette.windowText,0.15)
                Rectangle {
                    width: parent.width * slider.position
                    height: parent.height
                    radius: 3
                    color: control.tone
                    x: slider.mirrored ? parent.width - width : 0
                }
            }
            objectName: "ctrlTuningSlider"
            Layout.fillWidth: true
            implicitHeight: 24
            from: control.minimum
            to: Math.max(from, control.maximum)
            stepSize: Math.max(1, control.step)
            snapMode: QQC.Slider.SnapAlways
            enabled: control.supported && control.canWrite && to > from
            value: control.draft
            onMoved: control.draft = Math.round(value)
        }
        Text { text: control.supported ? control.maximum + control.unit : ""; color: palette.placeholderText; font.pixelSize: 10 }
        PillButton {
            text: qsTr("Apply")
            primary: true
            enabled: slider.enabled && control.draft !== control.current
            onClicked: control.applied(control.draft)
        }
        PillButton {
            visible: control.canRestore
            text: qsTr("Default")
            enabled: control.canWrite
            onClicked: {
                control.draft = control.current
                control.restore()
            }
        }
    }
    Text {
        visible: !control.supported || control.draft !== control.current
        text: control.supported ? qsTr("Current: %1%2").arg(control.current).arg(control.unit) : qsTr("Unavailable")
        color: palette.placeholderText
        font.pixelSize: 10
    }
}
