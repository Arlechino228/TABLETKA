import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "components"

QQC.ScrollView {
    id: page
    required property var win
    property string title
    property string description
    default property alias content: column.data
    contentWidth: availableWidth
    QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
    QQC.ScrollBar.vertical.policy: QQC.ScrollBar.AsNeeded
    clip: true

    function inViewport(top, extent) {
        const flick = contentItem
        return visible && !!flick && top + extent >= flick.contentY && top <= flick.contentY + flick.height
    }

    ColumnLayout {
        id: column
        width: Math.max(0, page.availableWidth - 12)
        spacing: 12
        QQC.Label {
            Layout.topMargin: 4
            Layout.fillWidth: true
            text: page.title
            font.pixelSize: 24
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        QQC.Label {
            Layout.fillWidth: true
            visible: text !== ""
            text: page.description
            color: page.win.design.secondary
            wrapMode: Text.Wrap
        }
    }
}
