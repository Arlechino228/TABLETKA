import QtQuick
import QtQuick.Controls as QQC
import ".."
import "../components"

SettingsPage {
    title: qsTr("Music")
    description: qsTr("Control album artwork, lyrics and the audio meter.")
    SettingsCard {
        theme: win.design
        QQC.Switch { text: qsTr("Look up missing album covers"); checked: win.prefs.behaviour.coverLookup; onToggled: win.prefs.behaviour.coverLookup = checked }
        QQC.Switch { text: qsTr("Show lyrics"); checked: win.prefs.behaviour.lyrics; onToggled: win.prefs.behaviour.lyrics = checked }
        QQC.Switch { text: qsTr("Live audio meter"); checked: win.prefs.style.liveBars; onToggled: win.prefs.style.liveBars = checked }
        QQC.Switch { text: qsTr("Show shell media controls"); checked: win.prefs.shell.media; onToggled: win.prefs.shell.media = checked }
    }
}
