import QtQuick
import QtQuick.Controls as QQC

PillButton {
    id: pill
    property string iconName
    property string toolTip
    property bool selected: false

    height: 40
    width: text === "" ? height : implicitWidth
    leftPadding: height > 32 ? 18 : 13
    rightPadding: leftPadding
    checked: selected
    icon.name: iconName
    icon.width: 16
    icon.height: 16
    font.pixelSize: height > 32 ? 13 : 12
    font.weight: primary || selected ? Font.DemiBold : Font.Normal
    Accessible.name: text || toolTip || iconName
    QQC.ToolTip.visible: toolTip !== "" && hovered
    QQC.ToolTip.text: toolTip
    QQC.ToolTip.delay: 500
}
