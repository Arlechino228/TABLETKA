import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

QQC.Button {
    id: button
    property bool primary: false
    property bool quiet: false
    property bool reducedMotion: false
    property bool alignContentLeft: false
    flat: false
    hoverEnabled: true
    implicitHeight: Math.max(30, implicitContentHeight + 10)
    leftPadding: 12
    rightPadding: 12
    topPadding: 5
    bottomPadding: 5
    font.pixelSize: 12
    opacity: enabled ? 1 : 0.45
    readonly property color ink: primary
        ? (palette.accent.hslLightness > 0.58 ? "#101012" : "white")
        : palette.windowText

    contentItem: Item {
        implicitWidth: labelRow.implicitWidth
        implicitHeight: labelRow.implicitHeight
        Row {
            id: labelRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.horizontalCenter: button.alignContentLeft ? undefined : parent.horizontalCenter
            anchors.left: button.alignContentLeft ? parent.left : undefined
            spacing: 6
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: button.display !== QQC.AbstractButton.TextOnly && (button.icon.name !== "" || String(button.icon.source) !== "")
                width: button.icon.width || 16
                height: button.icon.height || 16
                source: button.icon.name || button.icon.source
                isMask: true
                color: button.ink
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: button.display !== QQC.AbstractButton.IconOnly && text !== ""
                text: button.text
                font: button.font
                color: button.ink
            }
        }
    }

    background: Rectangle {
        radius: height / 2
        color: button.primary ? (button.down ? Qt.darker(button.palette.accent, 1.18) : button.palette.accent)
             : button.down || button.checked ? button.palette.button
             : button.hovered || button.visualFocus ? button.palette.alternateBase
             : button.quiet || button.flat ? "transparent" : button.palette.base
        Behavior on color {
            enabled: !button.reducedMotion
            ColorAnimation { duration: 160 }
        }
        transform: Scale {
            origin.x: button.width / 2
            origin.y: button.height / 2
            xScale: button.down ? 0.96 : 1
            yScale: xScale
            Behavior on xScale {
                enabled: !button.reducedMotion
                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.color: button.palette.accent
            opacity: button.visualFocus ? 1 : 0
            Behavior on opacity {
                enabled: !button.reducedMotion
                NumberAnimation { duration: 150 }
            }
        }
    }
}
