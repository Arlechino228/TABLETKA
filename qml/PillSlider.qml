import QtQuick
import QtQuick.Controls as QQC

QQC.Slider {
    id: slider
    implicitHeight: 26
    background: Rectangle {
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: 4
        radius: 2
        color: slider.palette.mid
        opacity: slider.enabled ? 1 : 0.45
        Rectangle {
            x: slider.mirrored ? parent.width - width : 0
            width: parent.width * slider.position
            height: parent.height
            radius: 2
            color: slider.palette.accent
        }
    }
    handle: Rectangle {
        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
        y: slider.topPadding + (slider.availableHeight - height) / 2
        implicitWidth: 13
        implicitHeight: 13
        radius: width / 2
        color: slider.palette.windowText
        opacity: slider.enabled ? 1 : 0.45
        border.color: slider.palette.accent
        border.width: slider.visualFocus ? 2 : 0
    }
}
