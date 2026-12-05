import QtQuick

Rectangle {
    id: control
    required property var options
    property string selectedKey
    property string namePrefix
    property bool reducedMotion: false
    signal selected(string key)
    implicitWidth: row.implicitWidth + 6
    implicitHeight: row.implicitHeight + 6
    radius: height / 2
    color: palette.base

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: control.options
            PillButton {
                required property var modelData
                objectName: control.namePrefix + modelData.key
                text: modelData.label
                quiet: true
                checked: control.selectedKey === modelData.key
                reducedMotion: control.reducedMotion
                onClicked: control.selected(modelData.key)
            }
        }
    }
}
