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

SettingsPage {
    id: pageView
    title: qsTr("Performance")
    description: qsTr("Select a resource profile and control background activity.")
    SettingsCard {
        theme: win.design
        QQC.Label { text: qsTr("Current state"); font.bold: true }
        QQC.Label { text: win.performanceState || qsTr("Unavailable") }
        SettingsToggle {
            theme: win.design
            text: qsTr("Reduce Motion")
            checked: win.prefs.character.reducedMotion
            onToggled: win.prefs.character.reducedMotion = checked
        }
        QQC.Label {
            Layout.fillWidth: true
            text: qsTr("Deep sleep reduces optional work while the island is idle or hidden. The countdown, tray and recovery shortcuts stay available.")
            wrapMode: Text.Wrap
        }
    }
    PerformanceSettings {
        Layout.fillWidth: true
        prefs: win.prefs.performance
        defaults: win.prefs.defaults.performance
        design: win.design
    }
}
