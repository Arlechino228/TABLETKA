import QtQuick
Item {
    id: control
    property string title
    property bool checked
    signal toggle()
    width: parent.width; height: 32
    Label { text: control.title; anchors.verticalCenter: parent.verticalCenter }
    Rectangle {
        anchors.right: parent.right; y: 4; width: 42; height: 24; radius: 12
        color: control.checked ? prefs.accent : "#787880"
        Rectangle {
            x: control.checked ? 20 : 2; y: 2; width: 20; height: 20; radius: 10; color: "white"
            Behavior on x { NumberAnimation { duration: moving ? 140 : 0 } }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: control.toggle() }
}
