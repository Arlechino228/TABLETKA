import QtQuick
Flow {
    id: choices
    property var options
    property int current
    signal pick(int value)
    width: parent.width; spacing: 5
    Repeater {
        model: choices.options
        Rectangle {
            width: caption.implicitWidth+22; height: 31; radius: 8
            color: index===choices.current ? prefs.accent : theme.line
            Text {
                id: caption; text: modelData; anchors.centerIn: parent
                font.pixelSize: 13; color: index===choices.current ? "white" : theme.ink
            }
            MouseArea { anchors.fill: parent; onClicked: choices.pick(index) }
        }
    }
}
