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
    title: "Search"
    SettingsCard {
        theme: win.design
        SearchSettings {
            Layout.fillWidth: true
            backend: win.searchBackend
            shortcut: win.searchShortcut
        }
    }

}
