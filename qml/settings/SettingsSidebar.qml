import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "components"

Rectangle {
    id: bar
    required property var theme
    required property var groups
    required property int current
    property bool narrow: false
    property string version
    property string platform
    signal selected(int index)
    color: theme.sidebar
    radius: theme.radius
    border.color: theme.line
    border.width: 1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: bar.narrow ? 4 : 9
        spacing: 3
        Repeater {
            model: bar.groups
            ColumnLayout {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                spacing: 3
                QQC.Label {
                    visible: !bar.narrow && (index === 0 || index === 3)
                    text: index === 0 ? qsTr("PERSONALIZATION") : qsTr("SYSTEM")
                    font.pixelSize: 10
                    font.letterSpacing: 0.8
                    color: bar.theme.secondary
                    Layout.topMargin: index === 3 ? 10 : 4
                    Layout.leftMargin: 7
                }
                QQC.AbstractButton {
                    id: entry
                    Layout.fillWidth: true
                    implicitHeight: Math.min(34, Math.max(21, (bar.height - (bar.narrow ? 42 : 86)) / 7))
                    text: modelData.label
                    Accessible.name: text
                    hoverEnabled: true
                    onClicked: bar.selected(index)
                    QQC.ToolTip.visible: hovered && bar.narrow
                    QQC.ToolTip.text: text
                    background: Rectangle {
                        radius: 9
                        color: bar.current === index ? bar.theme.selection : entry.hovered ? bar.theme.control : "transparent"
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        SettingsIcon {
                            name: modelData.icon
                            Layout.preferredWidth: 24
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignHCenter
                        }
                        QQC.Label {
                            visible: !bar.narrow
                            Layout.fillWidth: true
                            text: entry.text
                            elide: Text.ElideRight
                            font.weight: bar.current === index ? Font.DemiBold : Font.Normal
                            color: bar.current === index ? bar.theme.selectedText : bar.theme.ink
                        }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            visible: bar.height > 212
            Layout.topMargin: 6
            SettingsIcon { name: "logo"; Layout.preferredWidth: 24; Layout.preferredHeight: 24 }
            ColumnLayout {
                visible: !bar.narrow
                spacing: 1
                QQC.Label { text: "TABLETKA"; font.bold: true; font.pixelSize: 11 }
                QQC.Label { text: bar.version; color: bar.theme.secondary; font.pixelSize: 10 }
                QQC.Label { text: bar.platform; color: bar.theme.secondary; font.pixelSize: 10; elide: Text.ElideRight; Layout.maximumWidth: 102 }
            }
        }
    }
}
