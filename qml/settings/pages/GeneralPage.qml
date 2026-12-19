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
    title: qsTr("General")
    description: qsTr("Startup, tray, shortcuts and application information.")
    property bool confirmReset: false
    SettingsCard {
        theme: win.design
        QQC.Label { text: qsTr("About TABLETKA"); font.bold: true }
        QQC.Label { text: (win.updater?.platform ?? "Linux") + " · " + (win.updater?.currentVersion ?? Qt.application.version) }
        QQC.Label { text: qsTr("System language: %1").arg(Qt.locale().nativeLanguageName); wrapMode: Text.Wrap }
        QQC.Switch {
            text: qsTr("Show the system tray section in Island Shell")
            checked: win.prefs.shell.tray
            onToggled: win.prefs.shell.tray = checked
        }
        QQC.Label {
            Layout.fillWidth: true
            text: win.shortcutStatus || qsTr("Shortcut availability is reported by the desktop session.")
            wrapMode: Text.Wrap
        }
        QQC.Button { text: qsTr("Recovery and keyboard shortcuts"); onClicked: win.page = 9 }
    }
    Kirigami.FormLayout {
        Layout.fillWidth: true
        QQC.Switch {
            Kirigami.FormData.label: "Start at login:"
            enabled: win.appConfig !== null
            checked: win.appConfig ? win.appConfig.autostart : false
            onToggled: if (win.appConfig) win.appConfig.autostart = checked
        }
        PillButton {
            objectName: "tourAgain"
            Kirigami.FormData.label: "Getting started:"
            text: "Show the tour again"
            icon.name: "help-hint"
            onClicked: win.tourRequested()
        }
        PillButton {
            text: "Reset to defaults"
            icon.name: "edit-reset"
            onClicked: pageView.confirmReset = true
        }
        QQC.Label {
            visible: pageView.confirmReset
            text: qsTr("Reset the appearance and behaviour preferences?")
            wrapMode: Text.Wrap
        }
        RowLayout {
            visible: pageView.confirmReset
            QQC.Button { text: qsTr("Cancel"); onClicked: pageView.confirmReset = false }
            QQC.Button {
                text: qsTr("Reset settings")
                onClicked: { win.prefs.reset(); win.themeModel.restore(); pageView.confirmReset = false }
            }
        }
        QQC.Label {
            text: "Your calendars and animation file are kept."
            opacity: 0.7
            font: Kirigami.Theme.smallFont
        }
    }
}
