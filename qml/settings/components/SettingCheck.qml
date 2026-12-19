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

QQC.CheckBox {
    id: control
    Layout.fillWidth: true
    contentItem: Text {
        text: control.text
        color: control.palette.windowText
        font: control.font
        wrapMode: Text.Wrap
        verticalAlignment: Text.AlignVCenter
        leftPadding: control.indicator.width + control.spacing
    }
}
