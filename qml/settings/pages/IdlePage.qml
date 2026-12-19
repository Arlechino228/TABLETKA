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
    title: qsTr("Idle and background GIF")
    SettingsCard {
        theme: win.design
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.ButtonGroup { id: idleGroup }
            Repeater {
                model: [
                    { key: "glances", label: "Glances" },
                    { key: "animation", label: "My animation" },
                    { key: "nothing", label: "Nothing" }
                ]
                delegate: QQC.RadioButton {
                    required property var modelData
                    required property int index
                    Kirigami.FormData.label: index === 0 ? "Idle mode:" : ""
                    text: modelData.label
                    QQC.ButtonGroup.group: idleGroup
                    checked: win.prefs.idle.mode === modelData.key
                    onToggled: win.prefs.idle.mode = modelData.key
                }
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "glances"
                Kirigami.FormData.label: "Glances:"
                text: "Events starting in 30 minutes or less"
                checked: win.prefs.idle.events
                onToggled: win.prefs.idle.events = checked
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "glances"
                text: "Battery (warns at 15% or less)"
                checked: win.prefs.idle.battery
                onToggled: win.prefs.idle.battery = checked
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "glances"
                text: "Time"
                checked: win.prefs.idle.time
                onToggled: win.prefs.idle.time = checked
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "glances"
                text: "Weather"
                checked: win.prefs.idle.weather
                onToggled: win.prefs.idle.weather = checked
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "glances"
                text: "Pending system updates"
                checked: win.prefs.idle.updates
                onToggled: win.prefs.idle.updates = checked
            }
            QQC.ComboBox {
                id: artPicker
                visible: win.prefs.idle.mode === "animation"
                Kirigami.FormData.label: "Animation:"
                readonly property string current: win.prefs.idle.animation || "builtin:aurora"
                textRole: "label"
                valueRole: "key"
                model: [
                    { key: "builtin:aurora", label: "Aurora" },
                    { key: "builtin:wave", label: "Wave" },
                    { key: "builtin:fireflies", label: "Fireflies" },
                    { key: "builtin:cat", label: "Cat" },
                    { key: "file", label: "My own GIF or WebP…" }
                ]
                currentIndex: current.startsWith("builtin:") ? Math.max(0, indexOfValue(current)) : 4
                onActivated: {
                    if (currentValue === "file")
                        fileBrowser.visible = !fileBrowser.visible
                    else
                        win.prefs.idle.animation = currentValue
                }
            }
            RowLayout {
                visible: win.prefs.idle.mode === "animation" && !artPicker.current.startsWith("builtin:")
                Kirigami.FormData.label: "File:"
                QQC.Label {
                    Layout.maximumWidth: 200
                    elide: Text.ElideMiddle
                    text: decodeURIComponent(artPicker.current.split("/").pop())
                }
                PillButton {
                    text: "Change…"
                    icon.name: "document-open"
                    onClicked: fileBrowser.visible = !fileBrowser.visible
                }
            }
            QQC.Label {
                visible: win.prefs.idle.mode === "animation"
                text: "Point at the island to see it play."
                opacity: 0.7
                font: Kirigami.Theme.smallFont
            }
            QQC.CheckBox {
                visible: win.prefs.idle.mode === "animation"
                text: "Only play when the pointer is on the island"
                checked: win.prefs.idle.animateOnHoverOnly
                onToggled: win.prefs.idle.animateOnHoverOnly = checked
            }
            ColumnLayout {
                id: fileBrowser
                visible: false
                onVisibleChanged: {
                    if (visible && String(animationFiles.folder) === "")
                        animationFiles.folder = "file://" + StandardPaths.writableLocation(StandardPaths.HomeLocation)
                }
                FolderListModel {
                    id: animationFiles
                    nameFilters: ["*.gif", "*.webp"]
                    showDirsFirst: true
                }
                RowLayout {
                    PillButton {
                        text: qsTr("Up")
                        icon.name: "go-up"
                        enabled: String(animationFiles.parentFolder) !== ""
                        onClicked: animationFiles.folder = animationFiles.parentFolder
                    }
                    QQC.Label {
                        Layout.fillWidth: true
                        text: decodeURIComponent(String(animationFiles.folder))
                        wrapMode: Text.WrapAnywhere
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight, 180)
                    clip: true
                    model: animationFiles
                    QQC.ScrollBar.vertical: QQC.ScrollBar {}
                    delegate: QQC.ItemDelegate {
                        required property string fileName
                        required property url fileUrl
                        required property bool fileIsDir
                        width: ListView.view.width - 8
                        text: fileName
                        icon.name: fileIsDir ? "folder" : "image-x-generic"
                        onClicked: {
                            if (fileIsDir)
                                animationFiles.folder = fileUrl
                            else {
                                win.prefs.idle.animation = String(fileUrl)
                                fileBrowser.visible = false
                            }
                        }
                    }
                }
            }
        }
    }

}
