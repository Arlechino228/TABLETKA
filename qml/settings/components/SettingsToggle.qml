import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Switch {
    id: toggle
    required property var theme
    implicitHeight: Math.max(32, contentItem.implicitHeight + 8)
    indicator: Rectangle {
        implicitWidth: 34
        implicitHeight: 19
        x: toggle.leftPadding
        y: (toggle.height - height) / 2
        radius: height / 2
        color: toggle.checked ? toggle.theme.accent : toggle.theme.control
        border.color: toggle.visualFocus ? toggle.theme.accent : toggle.theme.line
        Rectangle {
            x: toggle.checked ? parent.width - width - 3 : 3
            y: 3
            width: 13
            height: width
            radius: width / 2
            color: toggle.checked ? "white" : toggle.theme.secondary
        }
    }
    contentItem: Text {
        leftPadding: 42
        text: toggle.text
        font: toggle.font
        color: toggle.theme.ink
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
    }
}
