import QtQuick
Card {
    Label { text: "Appearance presets"; font.bold: true }
    Rectangle {
        width: parent.width; height: 34; color: theme.line; radius: 8
        TextInput {
            id: entry
            anchors.fill: parent; anchors.leftMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            color: theme.ink; maximumLength: 36; selectByMouse: true
            Text { visible: !entry.text; text: "New name"; color: theme.muted; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Choice {
        options: ["Save current style"]; current: 0
        enabled: entry.text.trim().length>0 && !presets.names.includes(entry.text.trim())
        opacity: enabled ? 1 : 0.45
        onPick: presets.save(entry.text,prefs)
    }
    Repeater {
        model: presets.names
        Column {
            required property string modelData
            width: parent.width; spacing: 6
            Label { text: modelData; textFormat: Text.PlainText }
            Choice {
                current: -1
                options: ["Apply","Rename to new name","Delete"]
                onPick: v=>v===0 ? presets.apply(modelData,prefs) : v===1 ? presets.rename(modelData,entry.text) : presets.remove(modelData)
            }
        }
    }
}
