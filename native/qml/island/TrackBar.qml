import QtQuick
Item {
    id: bar
    property real value: 0
    property color ink
    signal commit(real fraction)
    height: 24
    Rectangle {
        width: parent.width; height: 4; radius: 2; color: Qt.alpha(bar.ink,0.2)
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
            width: parent.width*(drag.pressed ? Math.min(1,Math.max(0,drag.mouseX/bar.width)) : bar.value)
            height: 4; radius: 2; color: prefs.accent
            Rectangle {
                visible: bar.enabled; width: 10; height: 10; radius: 5; color: bar.ink
                anchors.right: parent.right; anchors.rightMargin: -5; anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    MouseArea { id: drag; anchors.fill: parent; onReleased: bar.commit(mouseX/bar.width) }
}
