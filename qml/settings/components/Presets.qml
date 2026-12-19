import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import QtCore
import org.kde.kirigami as Kirigami
import "../.."
import ".."
import "../components"
import "../../characters.js" as C
import "../../logic.js" as L

Flow {
    id: choices
    required property var options
    required property int selectedIndex
    signal chosen(int index)
    Layout.fillWidth: true
    spacing: 4
    Repeater {
        model: choices.options
        PillButton {
            required property string modelData
            required property int index
            text: modelData
            primary: choices.selectedIndex === index
            onClicked: choices.chosen(index)
        }
    }
    QQC.Label {
        visible: choices.selectedIndex < 0
        text: qsTr("Custom")
        height: 30
        verticalAlignment: Text.AlignVCenter
        leftPadding: 8
    }
}
