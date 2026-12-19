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

QQC.TextField {
    id: field
    property string value
    property bool allowEmpty: false
    signal edited(string color)
    text: value
    placeholderText: "#RRGGBB"
    maximumLength: 7
    onTextEdited: {
        if (/^#[0-9a-f]{6}$/i.test(text) || (allowEmpty && text === ""))
            edited(text)
    }
    onEditingFinished: text = Qt.binding(() => field.value)
}
