import QtQuick
import QtQuick.Controls as QQC

Flickable {
    id: group
    property bool vertical: false
    property var entries: []
    property color foreground: "white"
    property real cell: 34
    property real gap: 3
    property int iconSize: 17
    property color accent: "#0a84ff"
    property real buttonRadius: cell / 2
    property real hoverStrength: 0.14
    signal invoked(var entry, bool menu)

    readonly property real extent: entries.length ? entries.length * (cell + gap) - gap : 0
    contentWidth: vertical ? width : extent
    contentHeight: vertical ? extent : height
    flickableDirection: vertical ? Flickable.VerticalFlick : Flickable.HorizontalFlick
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Repeater {
        model: group.entries
        Item {
            id: delegate
            required property int index
            required property var modelData
            x: group.vertical ? (group.width - width) / 2 : index * (group.cell + group.gap)
            y: group.vertical ? index * (group.cell + group.gap) : (group.height - height) / 2
            width: group.cell
            height: group.cell

            QQC.ToolButton {
                id: button
                anchors.fill: parent
                icon.name: delegate.modelData.icon || ""
                icon.source: delegate.modelData.iconSource || ""
                icon.width: group.iconSize
                icon.height: group.iconSize
                icon.color: delegate.modelData.colorIcon ? "transparent" : group.foreground
                display: QQC.AbstractButton.IconOnly
                palette.buttonText: group.foreground
                padding: 1
                Accessible.name: delegate.modelData.name
                QQC.ToolTip.visible: hovered
                QQC.ToolTip.delay: 450
                QQC.ToolTip.text: delegate.modelData.name
                background: Rectangle {
                    radius: group.buttonRadius
                    color: group.accent
                    opacity: button.down ? group.hoverStrength + 0.10
                                         : button.hovered || button.visualFocus ? group.hoverStrength : 0
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }
                onClicked: group.invoked(delegate.modelData, false)
            }
            QQC.Label {
                anchors.centerIn: parent
                text: delegate.modelData.text || ""
                visible: text.length > 0
                color: group.foreground
                font.pixelSize: 10
            }
            Rectangle {
                visible: !!delegate.modelData.indicator && !!delegate.modelData.running
                width: group.vertical ? 3 : 8
                height: group.vertical ? 8 : 3
                radius: 2
                color: group.foreground
                opacity: 0.62
                x: group.vertical ? 0 : (parent.width - width) / 2
                y: group.vertical ? (parent.height - height) / 2 : parent.height - height
            }
            TapHandler {
                acceptedButtons: Qt.RightButton
                onTapped: group.invoked(delegate.modelData, true)
            }
        }
    }
}
