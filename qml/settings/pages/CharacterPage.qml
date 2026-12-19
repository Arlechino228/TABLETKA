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
    title: "Character"
    SettingsCard {
        theme: win.design
        GridLayout {
            id: gallery
            Layout.fillWidth: true
            columns: Math.max(2, Math.min(5, Math.floor(width / 103)))
            rowSpacing: 7
            columnSpacing: 7
            Repeater {
                model: C.gallery
                QQC.AbstractButton {
                    id: card
                    required property var modelData
                    objectName: "characterCard-" + modelData.key
                    Layout.fillWidth: true
                    Layout.preferredWidth: 92
                    implicitHeight: 73
                    text: modelData.name
                    hoverEnabled: true
                    property bool previewing: false
                    onHoveredChanged: {
                        previewing = hovered && !win.prefs.character.reducedMotion
                        if (previewing)
                            endPreview.restart()
                        else
                            endPreview.stop()
                    }
                    Timer {
                        id: endPreview
                        interval: 1250
                        onTriggered: card.previewing = false
                    }
                    checkable: true
                    checked: win.prefs.character.style === modelData.key
                    onClicked: win.prefs.character.style = modelData.key
                    background: Rectangle {
                        radius: 10
                        color: card.checked ? win.design.selection : card.hovered ? win.design.control : win.design.sidebar
                        border.width: card.checked || card.visualFocus ? 2 : 1
                        border.color: card.checked || card.visualFocus ? win.prefs.style.accent : win.design.line
                        Behavior on color {
                            enabled: !win.prefs.character.reducedMotion
                            ColorAnimation { duration: 130 }
                        }
                    }
                    contentItem: Column {
                        spacing: 5
                        topPadding: 5
                        MiniPill { win: pageView.win;
                            anchors.horizontalCenter: parent.horizontalCenter
                            style: card.modelData.key
                            drawCharacter: pageView.inViewport(gallery.y + card.y + 3, height + 5)
                            animated: (card.checked || card.previewing) && card.visible && !win.prefs.character.reducedMotion
                        }
                        QQC.Label {
                            width: parent.width
                            text: card.text
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            font.pixelSize: 11
                        }
                    }
                    Rectangle {
                        visible: card.checked
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 6
                        width: 7
                        height: width
                        radius: width / 2
                        color: win.prefs.style.accent
                    }
                }
            }
        }
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.CheckBox {
                text: "Show island character"
                checked: win.prefs.character.enabled
                onToggled: win.prefs.character.enabled = checked
            }
            SliderRow {
                objectName: "size"
                Kirigami.FormData.label: qsTr("Character width")
                from: 20; to: 54; suffix: " px"
                value: win.prefs.character.size
                onMoved: v => win.prefs.character.size = v
            }
            SliderRow {
                Kirigami.FormData.label: "Animation intensity:"
                from: 0; to: 150; suffix: "%"
                value: win.prefs.character.intensity
                onMoved: v => win.prefs.character.intensity = v
            }
            SliderRow {
                Kirigami.FormData.label: "Eye size:"
                from: 6; to: 16; suffix: " px"
                value: win.prefs.character.eyeSize
                onMoved: v => win.prefs.character.eyeSize = v
            }
            SliderRow {
                Kirigami.FormData.label: "Eye spacing:"
                from: 3; to: 14; suffix: " px"
                value: win.prefs.character.spacing
                onMoved: v => win.prefs.character.spacing = v
            }
            ColourField {
                Kirigami.FormData.label: qsTr("Eyes character colour")
                value: win.prefs.character.color
                onEdited: color => win.prefs.character.color = color
            }
            ColourField {
                Kirigami.FormData.label: qsTr("Character iris or lens colour")
                value: win.prefs.character.alternateEyeColor
                allowEmpty: true
                onEdited: color => win.prefs.character.alternateEyeColor = color
            }
            ColourField {
                Kirigami.FormData.label: qsTr("Body colour")
                value: win.prefs.character.bodyColor
                allowEmpty: true
                onEdited: color => win.prefs.character.bodyColor = color
            }
            SliderRow {
                Kirigami.FormData.label: "Cursor-following sensitivity:"
                from: 0; to: 100; suffix: "%"
                value: win.prefs.character.sensitivity
                onMoved: v => win.prefs.character.sensitivity = v
            }
            SliderRow {
                Kirigami.FormData.label: "Animation speed:"
                from: 50; to: 200; suffix: "%"
                value: win.prefs.character.speed
                onMoved: v => win.prefs.character.speed = v
            }
            Repeater {
                model: [
                    { key: "music", label: "Eyes react to music" },
                    { key: "charging", label: "React to charging" },
                    { key: "weather", label: "React to weather" },
                    { key: "notifications", label: "React to notifications" },
                    { key: "sleep", label: "Sleep during inactivity" }
                ]
                delegate: QQC.CheckBox {
                    required property var modelData
                    text: modelData.label
                    checked: win.prefs.character[modelData.key]
                    onToggled: win.prefs.character[modelData.key] = checked
                }
            }
        }
    }

}
