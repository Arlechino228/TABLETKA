import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "components"

RowLayout {
    id: header
    required property var win
    Layout.fillWidth: true
    spacing: 9
    QQC.AbstractButton {
        objectName: "settingsBack"
        Accessible.name: qsTr("Back")
        implicitWidth: 34
        implicitHeight: 34
        hoverEnabled: true
        onClicked: win.backRequested()
        contentItem: SettingsIcon { name: "back"; anchors.margins: 5 }
        background: Rectangle { radius: 10; color: parent.hovered ? win.design.selection : win.design.control }
    }
    QQC.Label {
        text: qsTr("Settings")
        font.pixelSize: 18
        font.weight: Font.DemiBold
        Layout.fillWidth: true
    }
    QQC.TextField {
        id: search
        objectName: "settingsSearch"
        Layout.preferredWidth: Math.min(290, win.width * 0.52)
        implicitHeight: 34
        leftPadding: 32
        placeholderText: qsTr("Search settings")
        text: win.query
        onTextEdited: win.query = text
        Keys.onReturnPressed: if (win.results.length) win.reveal(win.results[0])
        Keys.onEscapePressed: win.closeRequested()
        background: Rectangle {
            radius: 10
            color: win.design.control
            border.color: search.activeFocus ? win.design.accent : win.design.line
        }
        SettingsIcon {
            name: "search"
            anchors.left: parent.left
            anchors.leftMargin: 7
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
        }
    }
}
