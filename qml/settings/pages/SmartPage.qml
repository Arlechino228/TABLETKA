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
    title: "Smart Behavior"
    SettingsCard {
        theme: win.design
        SmartBehaviorSettings {
            Layout.fillWidth: true
            smart: win.smart
            shortcutStatus: win.shortcutStatus
        }
    }

}
