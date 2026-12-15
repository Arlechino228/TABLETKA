import QtQuick
Item {
    height: 34
    MouseArea {
        anchors.fill: parent
        DragHandler { target: null; onActiveChanged: if (active) win.startSystemMove() }
        onDoubleClicked: win.visibility===Window.Maximized ? win.showNormal() : win.showMaximized()
    }
    Row {
        anchors.right: parent.right
        Repeater {
            model: ["—",win.visibility===Window.Maximized ? "❐" : "□","×"]
            Rectangle {
                width: 44; height: 34
                color: hit.containsMouse ? (index===2 ? "#cf3046" : theme.line) : "transparent"
                Text { text: modelData; anchors.centerIn: parent; color: theme.ink; font.pixelSize: 17 }
                MouseArea {
                    id: hit; anchors.fill: parent; hoverEnabled: true
                    onClicked: index===0 ? win.showMinimized() : index===2 ? win.close() :
                        win.visibility===Window.Maximized ? win.showNormal() : win.showMaximized()
                }
            }
        }
    }
}
