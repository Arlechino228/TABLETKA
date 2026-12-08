import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

ColumnLayout {
    id: view
    property var backend: null
    property string shortcut: ""
    readonly property var options: backend?.options ?? ({})
    enabled: backend !== null

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: qsTr("Global keyboard shortcut: %1").arg(view.shortcut)
    }
    QQC.Button {
        visible: Qt.platform.os !== "windows"
        text: qsTr("Configure shortcuts in KDE")
        onClicked: view.backend.openSystemModule("kcm_keys")
    }
    Repeater {
        model: [
            ["enabled", qsTr("Enable TABLETKA Search")], ["apps", qsTr("Search applications")],
            ["files", qsTr("Search files")], ["system", qsTr("Search system settings")],
            ["calculator", qsTr("Enable calculator")], ["favorites", qsTr("Show favorites")],
            ["recent", qsTr("Show recent applications")], ["history", qsTr("Keep launch history")], ["fuzzy", qsTr("Enable fuzzy search")],
            ["hidden", qsTr("Include hidden files")], ["closeOnLaunch", qsTr("Close after launching an application")]
        ]
        delegate: QQC.Switch {
            required property var modelData
            text: modelData[1]
            checked: !!view.options[modelData[0]]
            onToggled: view.backend.setOption(modelData[0], checked)
        }
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: Qt.platform.os === "windows"
            ? qsTr("Search directories, one absolute path per line. Leave empty to search Desktop, Documents and Downloads.")
            : qsTr("Search directories, one absolute path per line. Leave empty to use Baloo or search Desktop, Documents and Downloads.")
    }
    QQC.TextArea {
        Layout.fillWidth: true
        text: (view.options.directories ?? []).join("\n")
        placeholderText: qsTr("Search directories")
        wrapMode: TextEdit.WrapAnywhere
        onActiveFocusChanged: if (!activeFocus && view.backend) view.backend.setOption("directories", text.split("\n"))
    }
    QQC.Label { text: qsTr("Panel size") }
    QQC.ComboBox {
        Layout.fillWidth: true
        model: [qsTr("Small"), qsTr("Medium"), qsTr("Large"), qsTr("Custom")]
        currentIndex: view.options.size ?? 0
        onActivated: index => view.backend.setOption("size", index)
    }
    Repeater {
        model: [
            ["width", qsTr("Custom width"), 340, 900], ["height", qsTr("Custom height"), 240, 720],
            ["iconSize", qsTr("Icon size"), 16, 48], ["columns", qsTr("Grid columns"), 1, 5],
            ["animation", qsTr("Animation duration (ms)"), 0, 800],
            ["limit", qsTr("Maximum search results"), 5, 100],
            ["delay", qsTr("Search delay (ms)"), 0, 1000],
            ["recentLimit", qsTr("Recent applications shown"), 1, 30]
        ]
        delegate: RowLayout {
            required property var modelData
            visible: (modelData[0] !== "width" && modelData[0] !== "height") || view.options.size === 3
            Layout.fillWidth: true
            QQC.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: modelData[1]
            }
            QQC.SpinBox {
                editable: true
                from: modelData[2]
                to: modelData[3]
                value: view.options[modelData[0]] ?? from
                Accessible.name: modelData[1]
                onValueModified: view.backend.setOption(modelData[0], value)
            }
        }
    }
    QQC.Button {
        text: qsTr("Clear search history")
        onClicked: view.backend.clearHistory()
    }
    QQC.Button {
        text: qsTr("Reset Search to defaults")
        onClicked: view.backend.reset()
    }
}
