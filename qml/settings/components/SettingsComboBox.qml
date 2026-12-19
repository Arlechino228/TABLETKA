import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.ComboBox {
    id: picker
    required property var theme
    implicitHeight: 34
    implicitWidth: Math.max(120, contentItem.implicitWidth + leftPadding + rightPadding)
    leftPadding: 10
    rightPadding: 28
    background: Rectangle {
        radius: 9
        color: picker.theme.control
        border.color: picker.visualFocus ? picker.theme.accent : picker.theme.line
    }
    indicator: Text {
        x: picker.width - width - 10
        y: (picker.height - height) / 2
        text: "⌄"
        color: picker.theme.secondary
    }
}
