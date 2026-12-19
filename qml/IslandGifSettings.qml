import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import "islandtheme.js" as T

ColumnLayout {
    id: editor
    required property var theme
    required property string role
    property alias title: heading.text
    property bool inViewport: visible
    readonly property var config: theme[role]
    property var draft: null
    property bool importing: false
    property string error: ""

    function change(key, value) {
        const updated = Object.assign({}, draft ?? config, { [key]: value })
        if (draft)
            draft = updated
        else
            theme.setAnimation(role, updated)
    }

    FileDialog {
        id: picker
        title: qsTr("Choose a local GIF")
        nameFilters: [qsTr("GIF images (*.gif *.GIF)"), qsTr("All files (*)")]
        onAccepted: {
            editor.error = ""
            editor.importing = true
            editor.theme.library.importFile(selectedFile)
        }
    }

    Connections {
        target: editor.theme.library
        function onImported(asset, error) {
            if (!editor.importing)
                return
            editor.importing = false
            editor.error = error
            if (asset)
                editor.draft = Object.assign({}, editor.config, { asset: asset })
        }
    }

    QQC.Label {
        id: heading
        font.bold: true
    }

    RowLayout {
        QQC.Button {
            objectName: "chooseIslandGif-" + editor.role
            text: editor.importing ? qsTr("Checking GIF…") : qsTr("Choose GIF")
            Accessible.name: editor.role === "background" ? qsTr("Choose GIF background") : qsTr("Choose GIF character")
            enabled: editor.theme.library && !editor.theme.library.busy
            onClicked: picker.open()
        }
        QQC.Button {
            text: qsTr("Apply GIF")
            visible: editor.draft !== null
            enabled: preview.ready
            onClicked: {
                editor.theme.setAnimation(editor.role, editor.draft)
                editor.theme.store.selected = "animated"
                editor.draft = null
            }
        }
        QQC.Button {
            text: editor.draft ? qsTr("Cancel preview") : qsTr("Remove GIF")
            visible: editor.draft !== null || editor.config.asset !== ""
            onClicked: {
                if (editor.draft)
                    editor.draft = null
                else
                    editor.theme.setAnimation(editor.role, T.animation())
            }
        }
    }

    QQC.Label {
        visible: text !== ""
        text: editor.error || (preview.failed ? qsTr("This GIF could not be played.") : "")
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 88
        visible: (editor.draft?.asset ?? editor.config.asset) !== ""
        radius: 8
        color: "#292b36"
        IslandGif {
            id: preview
            anchors.fill: parent
            anchors.margins: 6
            library: editor.theme.library
            config: editor.draft ?? editor.config
            display: editor.inViewport && parent.visible
            moving: editor.theme.motionAllowed
        }
    }

    GridLayout {
        Layout.fillWidth: true
        visible: (editor.draft?.asset ?? editor.config.asset) !== ""
        columns: 2

        QQC.Label { text: qsTr("Fit") }
        QQC.ComboBox {
            model: [qsTr("Cover"), qsTr("Contain"), qsTr("Stretch")]
            currentIndex: (editor.draft ?? editor.config).fit
            onActivated: editor.change("fit", currentIndex)
        }
        Repeater {
            model: [
                { key: "opacity", label: qsTr("Opacity"), min: 0, max: 100 },
                { key: "speed", label: qsTr("Speed"), min: 25, max: 250 },
                { key: "size", label: qsTr("Size"), min: 20, max: 200 },
                { key: "x", label: qsTr("Horizontal offset"), min: -100, max: 100 },
                { key: "y", label: qsTr("Vertical offset"), min: -100, max: 100 }
            ]
            delegate: RowLayout {
                required property var modelData
                Layout.columnSpan: 2
                Layout.fillWidth: true
                QQC.Label { text: modelData.label; Layout.preferredWidth: 140 }
                QQC.Slider {
                    id: slider
                    Layout.fillWidth: true
                    Accessible.name: modelData.label
                    from: modelData.min
                    to: modelData.max
                    stepSize: 1
                    value: (editor.draft ?? editor.config)[modelData.key]
                    onMoved: editor.change(modelData.key, value)
                }
                QQC.Label { text: slider.value + "%"; Layout.preferredWidth: 44 }
            }
        }
        QQC.CheckBox {
            Layout.columnSpan: 2
            text: qsTr("Loop")
            checked: (editor.draft ?? editor.config).loop
            onToggled: editor.change("loop", checked)
        }
    }
}
