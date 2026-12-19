import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Button {
    id: button
    required property var theme
    implicitHeight: 34
    leftPadding: 12
    rightPadding: 12
    opacity: enabled ? 1 : 0.53
    contentItem: Basic.Label {
        text: button.text
        font: button.font
        color: button.checked ? button.theme.selectedText : button.theme.ink
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    background: Rectangle {
        radius: 9
        color: button.checked || button.hovered ? button.theme.selection : button.theme.control
        border.color: button.checked || button.visualFocus ? button.theme.accent : button.theme.line
    }
}
