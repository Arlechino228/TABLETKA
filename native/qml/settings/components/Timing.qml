import QtQuick
Item {
    property string title
    property int value
    signal editedValue(int milliseconds)
    width: parent.width; height: 34
    Label { text: title; anchors.verticalCenter: parent.verticalCenter }
    Rectangle {
        width: 96; height: 32; radius: 8; color: theme.line; anchors.right: parent.right
        TextInput {
            anchors.centerIn: parent; text: value; selectByMouse: true; color: theme.ink
            validator: IntValidator { bottom: 0; top: 5000 }
            onEditingFinished: if (acceptableInput) editedValue(Number(text))
        }
    }
}
