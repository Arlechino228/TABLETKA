import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

SettingsCard {
    id: section
    property string title
    property bool expanded: false
    default property alias content: details.data

    QQC.ItemDelegate {
        Layout.fillWidth: true
        text: (section.expanded ? "−  " : "+  ") + section.title
        onClicked: section.expanded = !section.expanded
    }
    ColumnLayout {
        id: details
        Layout.fillWidth: true
        visible: section.expanded
    }
}
