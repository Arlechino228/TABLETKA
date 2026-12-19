import QtQuick
import QtQuick.Controls as QQC
import ".."
import "../components"

SettingsPage {
    title: qsTr("Timer")
    description: qsTr("Edit countdown duration, presets and Pomodoro in the Timer widget.")
    SettingsCard {
        theme: win.design
        QQC.Label { text: qsTr("The countdown continues when the island is idle or hidden."); wrapMode: Text.Wrap; width: parent.width }
        QQC.Button {
            text: qsTr("Open Timer widget")
            onClicked: win.widgetRequested("timer")
        }
    }
}
