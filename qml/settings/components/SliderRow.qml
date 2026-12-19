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

RowLayout {
    id: row
    property int from
    property int to
    property int value
    property string suffix
    signal moved(int v)
    QQC.Slider {
        Layout.fillWidth: true
        Layout.minimumWidth: 75
        Layout.preferredWidth: 170
        from: row.from
        to: row.to
        stepSize: 1
        value: row.value
        onMoved: row.moved(Math.round(value))
    }
    QQC.TextField {
        id: number
        objectName: row.objectName ? row.objectName + "Input" : ""
        Layout.preferredWidth: 64
        inputMethodHints: Qt.ImhDigitsOnly
        horizontalAlignment: Text.AlignRight
        text: row.value.toString()
        selectByMouse: true
        validator: IntValidator { bottom: 0; top: 9999 }
        onTextEdited: {
            const entered = Number(text)
            if (text !== "" && acceptableInput && entered >= row.from && entered <= row.to)
                row.moved(entered)
        }
        onEditingFinished: {
            if (text !== "" && acceptableInput)
                row.moved(Math.max(row.from, Math.min(row.to, Number(text))))
            text = Qt.binding(() => row.value.toString())
        }
    }
    QQC.Label { text: row.suffix.trim() }
}
