import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import ".."
import "components"

ColumnLayout {
    id: page
    required property var prefs
    required property var defaults
    required property var design

    Controls.Label { text: qsTr("Resource profile"); font.bold: true }
    GridLayout {
        Layout.fillWidth: true
        columns: width < 440 ? 2 : 4
        Repeater {
            model: [qsTr("Maximum Quality"), qsTr("Balanced"), qsTr("Energy Saver"), qsTr("Gaming Priority")]
            SettingsButton {
                required property int index
                required property string modelData
                Layout.fillWidth: true
                theme: page.design
                text: modelData
                checked: page.prefs.profile === index
                onClicked: page.prefs.profile = index
            }
        }
    }
    Controls.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: qsTr("Balanced reduces decorative effects while idle. Energy Saver also pauses idle animations and weather. Gaming Priority prioritizes fullscreen applications and delays background refreshes.")
    }
    Controls.CheckBox {
        text: qsTr("Detect fullscreen automatically")
        checked: page.prefs.detectFullscreen
        onToggled: page.prefs.detectFullscreen = checked
    }
    Controls.CheckBox {
        text: qsTr("Hide the island during fullscreen")
        enabled: page.prefs.detectFullscreen
        checked: page.prefs.hideFullscreen
        onToggled: page.prefs.hideFullscreen = checked
    }
    Controls.CheckBox {
        text: qsTr("Automatic Idle Mode")
        checked: page.prefs.idleEnabled
        onToggled: page.prefs.idleEnabled = checked
    }
    RowLayout {
        Controls.Label { text: qsTr("Idle activation delay (seconds)") }
        Controls.SpinBox {
            from: 10
            to: 900
            stepSize: 5
            editable: true
            enabled: page.prefs.idleEnabled
            value: page.prefs.idleSeconds
            onValueModified: page.prefs.idleSeconds = value
        }
    }
    Controls.CheckBox {
        text: qsTr("Suspend animations when hidden")
        checked: page.prefs.suspendHidden
        onToggled: page.prefs.suspendHidden = checked
    }
    Controls.CheckBox {
        text: qsTr("Reduce background hardware monitoring")
        checked: page.prefs.reduceHardware
        onToggled: page.prefs.reduceHardware = checked
    }
    Controls.Label { text: qsTr("Fullscreen exceptions (comma-separated application IDs)") }
    Controls.TextField {
        Layout.fillWidth: true
        placeholderText: "org.mozilla.firefox, org.kde.konsole"
        text: page.prefs.exceptions
        onTextEdited: page.prefs.exceptions = text
    }
    PillButton {
        text: qsTr("Reset to defaults")
        icon.name: "edit-reset"
        onClicked: {
            for (const key of Object.keys(page.defaults))
                page.prefs[key] = page.defaults[key]
        }
    }
}
