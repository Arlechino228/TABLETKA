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
            color: palette.windowText
            font.pixelSize: 13
            font.bold: true
        }
    }
    Text {
        Layout.fillWidth: true
        text: control.description
        color: palette.placeholderText
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true
        Text { text: control.supported ? control.minimum + control.unit : ""; color: palette.placeholderText; font.pixelSize: 10 }
        PillSlider {
            id: slider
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
        text: control.supported ? qsTr("Current: %1%2").arg(control.current).arg(control.unit) : qsTr("Unavailable")
        color: palette.placeholderText
        font.pixelSize: 10
    }
}
