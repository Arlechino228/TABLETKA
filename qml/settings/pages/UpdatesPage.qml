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
    title: qsTr("Updates")
    description: qsTr("Check the signed release channel for this Linux installation.")
    Component.onCompleted: win.appConfig?.probeInstalledVersion()
    UpdateCenter {
        Layout.fillWidth: true
        theme: win.design
        installedVersion: win.appConfig?.installedVersion ?? ""
        updater: win.updater
    }
}
