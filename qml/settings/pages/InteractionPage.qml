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
    title: qsTr("Interaction and animation")
    SettingsCard {
        theme: win.design
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 89
            radius: 11
            color: "#222225"
            id: behaviourPreview
            HoverHandler { id: motionHover }
            property bool expanded: false
            Timer {
                running: motionHover.hovered && !parent.expanded && win.prefs.behaviour.openOnHover
                interval: win.prefs.behaviour.openingDelay
                onTriggered: parent.expanded = true
            }
            Timer {
                running: !motionHover.hovered && parent.expanded
                interval: win.prefs.behaviour.collapseDelay
                onTriggered: parent.expanded = false
            }
            MiniPill { win: pageView.win;
                id: motionSample
                drawCharacter: pageView.inViewport(behaviourPreview.y, behaviourPreview.height)
                readonly property int duration: win.prefs.character.reducedMotion || win.prefs.behaviour.motionIntensity === 0
                    ? 0 : (parent.expanded ? win.prefs.behaviour.expandDuration : win.prefs.behaviour.shrinkDuration)
                readonly property var motionCurve: [0.20, Math.min(1, win.prefs.behaviour.motionIntensity / 100), 0.30, 1, 1, 1]
                anchors.centerIn: parent
                style: win.prefs.character.style
                width: parent.expanded ? Math.min(parent.width - 22, 234) : 70
                height: parent.expanded ? 61 : 30
                animated: motionHover.hovered && !win.prefs.character.reducedMotion
                Behavior on width { NumberAnimation { duration: motionSample.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motionSample.motionCurve } }
                Behavior on height { NumberAnimation { duration: motionSample.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: motionSample.motionCurve } }
            }
            QQC.Label {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3
                visible: !motionHover.hovered
                text: qsTr("Hover to preview")
                color: "#b8b8bf"
                font.pixelSize: 10
            }
        }
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.CheckBox {
                text: "Automatically open the panel on hover"
                checked: win.prefs.behaviour.openOnHover
                onToggled: win.prefs.behaviour.openOnHover = checked
            }
            Presets {
                Kirigami.FormData.label: qsTr("Animation preset")
                options: ["Slow", "Normal", "Fast"]
                selectedIndex: win.animationPreset
                onChosen: index => win.applyPreset(win.prefs.behaviour, win.animationProfiles[index])
            }
            SliderRow {
                objectName: "openingDelay"
                Kirigami.FormData.label: qsTr("Opening delay")
                from: 0; to: 1500; suffix: " ms"
                value: win.prefs.behaviour.openingDelay
                onMoved: v => win.prefs.behaviour.openingDelay = v
            }
            SliderRow {
                objectName: "expandDuration"
                Kirigami.FormData.label: qsTr("Expansion duration")
                from: 0; to: 800; suffix: " ms"
                value: win.prefs.behaviour.expandDuration
                onMoved: v => win.prefs.behaviour.expandDuration = v
            }
            SliderRow {
                objectName: "shrinkDuration"
                Kirigami.FormData.label: qsTr("Collapse duration")
                from: 0; to: 800; suffix: " ms"
                value: win.prefs.behaviour.shrinkDuration
                onMoved: v => win.prefs.behaviour.shrinkDuration = v
            }
            SliderRow {
                objectName: "hoverSensitivity"
                Kirigami.FormData.label: qsTr("Hover sensitivity")
                from: 10; to: 100; suffix: "%"
                value: win.prefs.behaviour.hoverSensitivity
                onMoved: v => win.prefs.behaviour.hoverSensitivity = v
            }
            SliderRow {
                objectName: "motionIntensity"
                Kirigami.FormData.label: qsTr("Motion intensity")
                from: 0; to: 150; suffix: "%"
                value: win.prefs.behaviour.motionIntensity
                onMoved: v => win.prefs.behaviour.motionIntensity = v
            }
            SliderRow {
                Kirigami.FormData.label: "Collapse delay:"
                from: 100; to: 1500; suffix: " ms"
                value: win.prefs.behaviour.collapseDelay
                onMoved: v => win.prefs.behaviour.collapseDelay = v
            }
            QQC.CheckBox {
                text: "Keep the island expanded while interacting"
                checked: win.prefs.behaviour.keepWhileInteracting
                onToggled: win.prefs.behaviour.keepWhileInteracting = checked
            }
            SliderRow {
                Kirigami.FormData.label: "Switch music and timer every:"
                from: 3; to: 30; suffix: " s"
                value: win.prefs.behaviour.cycleSeconds
                onMoved: v => win.prefs.behaviour.cycleSeconds = v
            }
            SliderRow {
                Kirigami.FormData.label: "After a swipe, hold for:"
                from: 5; to: 60; suffix: " s"
                value: win.prefs.behaviour.swipeHoldSeconds
                onMoved: v => win.prefs.behaviour.swipeHoldSeconds = v
            }
            SliderRow {
                Kirigami.FormData.label: "Keep paused music for:"
                from: 1; to: 60; suffix: " min"
                value: win.prefs.behaviour.pausedMinutes
                onMoved: v => win.prefs.behaviour.pausedMinutes = v
            }
            SettingCheck {
                Kirigami.FormData.label: "Missing song covers:"
                text: "Look up on iTunes (sends the artist and title to Apple)"
                checked: win.prefs.behaviour.coverLookup
                onToggled: win.prefs.behaviour.coverLookup = checked
            }
            SettingCheck {
                objectName: "lyricsSwitch"
                Kirigami.FormData.label: "Lyrics:"
                text: "Show lyrics in the Music tab (sends the song to the sources below when shown)"
                checked: win.prefs.behaviour.lyrics
                onToggled: win.prefs.behaviour.lyrics = checked
            }
            QQC.CheckBox {
                objectName: "pillLyricsSwitch"
                text: "Show the line being sung in place of the title on the pill"
                enabled: win.prefs.behaviour.lyrics
                checked: win.prefs.behaviour.pillLyrics
                onToggled: win.prefs.behaviour.pillLyrics = checked
            }
            Repeater {
                model: L.lyricSources
                delegate: QQC.CheckBox {
                    required property var modelData
                    required property int index
                    objectName: "lyricSource_" + modelData.key
                    Kirigami.FormData.label: index === 0 ? "Lyrics sources:" : ""
                    text: modelData.label + " (" + modelData.note + ")"
                    enabled: win.prefs.behaviour.lyrics
                    checked: !win.lyricSourcesOff.includes(modelData.key)
                    onToggled: win.prefs.behaviour.lyricSourcesOff = win.toggled(win.lyricSourcesOff, modelData.key, !checked)
                }
            }
        }
    }

}
