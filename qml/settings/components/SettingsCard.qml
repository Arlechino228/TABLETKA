import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    required property var theme
    default property alias entries: body.data
    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + 24
    radius: theme.radius
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.tint(card.theme.card,Qt.alpha(card.theme.accent,0.075)) }
        GradientStop { position: 1; color: card.theme.card }
    }
    border.color: theme.line
    border.width: 1

    ColumnLayout {
        id: body
        width: Math.max(0, parent.width - 24)
        x: 12
        y: 12
        spacing: 10
    }
}
