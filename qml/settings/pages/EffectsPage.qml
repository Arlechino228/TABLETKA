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
    title: qsTr("Visual effects")
    SettingsCard {
        theme: win.design
        Rectangle {
            id: effectsPreview
            Layout.fillWidth: true
            implicitHeight: 125
            radius: 11
            color: "#222225"
            MiniPill { win: pageView.win;
                id: effectsSample
                drawCharacter: pageView.inViewport(effectsPreview.y, effectsPreview.height)
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20
                style: win.prefs.character.style
                responsive: true
            liveWeather: true
            }
        }
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.CheckBox {
                text: "Weather effects on the pill"
                checked: win.prefs.weather.effects
                onToggled: win.prefs.weather.effects = checked
            }
            QQC.CheckBox {
                text: "Rain droplets"
                checked: win.prefs.weather.rainEffect
                enabled: win.prefs.weather.effects
                onToggled: win.prefs.weather.rainEffect = checked
            }
            QQC.CheckBox {
                text: "Falling snow"
                checked: win.prefs.weather.snowEffect
                enabled: win.prefs.weather.effects
                onToggled: win.prefs.weather.snowEffect = checked
            }
            SliderRow {
                objectName: "snowSize"
                Kirigami.FormData.label: qsTr("Snowflake size")
                from: 4; to: 11; suffix: " px"
                value: win.prefs.effects.snowSize
                onMoved: v => win.prefs.effects.snowSize = v
            }
            SliderRow {
                objectName: "snowDensity"
                Kirigami.FormData.label: qsTr("Snow density")
                from: 20; to: 150; suffix: "%"
                value: win.prefs.effects.snowDensity
                onMoved: v => win.prefs.effects.snowDensity = v
            }
            SliderRow {
                objectName: "snowSpeed"
                Kirigami.FormData.label: qsTr("Snowfall speed")
                from: 30; to: 200; suffix: "%"
                value: win.prefs.effects.snowSpeed
                onMoved: v => win.prefs.effects.snowSpeed = v
            }
            SliderRow {
                objectName: "rainSize"
                Kirigami.FormData.label: qsTr("Raindrop size")
                from: 4; to: 11; suffix: " px"
                value: win.prefs.effects.rainSize
                onMoved: v => win.prefs.effects.rainSize = v
            }
            SliderRow {
                objectName: "rainFrequency"
                Kirigami.FormData.label: qsTr("Raindrop frequency")
                from: 20; to: 180; suffix: "%"
                value: win.prefs.effects.rainFrequency
                onMoved: v => win.prefs.effects.rainFrequency = v
            }
            SliderRow {
                objectName: "spectrumIntensity"
                Kirigami.FormData.label: qsTr("Spectrum intensity")
                from: 0; to: 200; suffix: "%"
                value: win.prefs.effects.spectrumIntensity
                onMoved: v => win.prefs.effects.spectrumIntensity = v
            }
            SliderRow {
                objectName: "spectrumHeight"
                Kirigami.FormData.label: qsTr("Audio bar height")
                from: 6; to: 35; suffix: " px"
                value: win.prefs.effects.spectrumHeight
                onMoved: v => win.prefs.effects.spectrumHeight = v
            }
            SliderRow {
                objectName: "edgeThickness"
                Kirigami.FormData.label: qsTr("Edge thickness")
                from: 1; to: 7; suffix: " px"
                value: win.prefs.effects.edgeThickness
                onMoved: v => win.prefs.effects.edgeThickness = v
            }
            QQC.CheckBox {
                text: "Animate in compact mode"
                checked: win.prefs.character.compactMotion
                onToggled: win.prefs.character.compactMotion = checked
            }
            QQC.CheckBox {
                text: "Reduce motion"
                checked: win.prefs.character.reducedMotion
                onToggled: win.prefs.character.reducedMotion = checked
            }
        }
    }
    readonly property bool effectsPreviewVisible: effectsSample.visible && effectsSample.drawCharacter
}
