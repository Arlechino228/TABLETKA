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
    title: qsTr("Style, colours and size")
    description: qsTr("Choose an island material and adjust its appearance independently of the shell layout.")
    SettingsCard {
        theme: win.design
        IslandStyleSettings {
            Layout.fillWidth: true
            theme: win.themeModel
            settings: win
            design: win.design
            blur: win.blur
            viewport: item => {
                const relative = item.mapToItem(pageView.contentItem.contentItem, 0, 0)
                return pageView.inViewport(relative.y, item.height)
            }
        }
    }
    SettingsExpandable {
        theme: win.design
        title: qsTr("Custom GIF")
        objectName: "customGifSettings"
        IslandGifSettings {
            Layout.fillWidth: true
            title: qsTr("Background GIF")
            role: "background"
            theme: win.themeModel
            inViewport: visible && pageView.inViewport(mapToItem(pageView.contentItem.contentItem, 0, 0).y, height)
        }
        IslandGifSettings {
            Layout.fillWidth: true
            title: qsTr("Character GIF")
            role: "character"
            theme: win.themeModel
            inViewport: visible && pageView.inViewport(mapToItem(pageView.contentItem.contentItem, 0, 0).y, height)
        }
        PillButton {
            visible: !!win.prefs.character.gif
            text: qsTr("Remove previous character GIF")
            onClicked: win.prefs.character.gif = ""
        }
    }
    SettingsExpandable {
        theme: win.design
        title: qsTr("Shape, colour and size")
        objectName: "advancedAppearance"
        expanded: win.revealAdvanced
    Rectangle {
        id: appearancePreview
        Layout.fillWidth: true
        implicitHeight: Math.max(82, win.prefs.shape.height + (win.prefs.shape.musicHeight || win.prefs.shape.height) + 22)
        radius: 11
        color: "#222225"
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            width: parent.width
            MiniPill { win: pageView.win;
                anchors.horizontalCenter: parent.horizontalCenter
                style: win.prefs.character.style
                responsive: true
                drawCharacter: pageView.inViewport(appearancePreview.y, appearancePreview.height)
            }
            MiniPill { win: pageView.win;
                anchors.horizontalCenter: parent.horizontalCenter
                style: win.prefs.character.style
                responsive: true
                drawCharacter: pageView.inViewport(appearancePreview.y, appearancePreview.height)
                music: true
            }
        }
    }
    Kirigami.FormLayout {
        Layout.fillWidth: true
        QQC.ButtonGroup { id: lookGroup }
        QQC.RadioButton {
            Kirigami.FormData.label: "Style:"
            text: "Notch, joined to the top edge"
            QQC.ButtonGroup.group: lookGroup
            checked: win.prefs.style.look === "notch"
            onToggled: win.prefs.style.look = "notch"
        }
        QQC.RadioButton {
            text: "Pill, floating below the edge"
            QQC.ButtonGroup.group: lookGroup
            checked: win.prefs.style.look === "pill"
            onToggled: win.prefs.style.look = "pill"
        }
        SegmentedPills {
            Kirigami.FormData.label: qsTr("Compact layout:")
            namePrefix: "compactLayout-"
            options: [
                { key: "classic", label: qsTr("Classic") },
                { key: "minimal", label: qsTr("Minimal") },
                { key: "centered", label: qsTr("Centered character") }
            ]
            selectedKey: win.prefs.style.compactLayout
            onSelected: key => win.prefs.style.compactLayout = key
        }
        Flow {
            Layout.fillWidth: true
            Kirigami.FormData.label: "Accent colour:"
            spacing: 8
            Repeater {
                model: ["#0a84ff", "#5e5ce6", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#64d2ff", "#8e8e93"]
                delegate: Rectangle {
                    required property string modelData
                    readonly property bool current: win.prefs.style.accent.toLowerCase() === modelData
                    width: 26
                    height: 26
                    radius: 13
                    color: modelData
                    border.width: current ? 3 : 0
                    border.color: Kirigami.Theme.textColor
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.prefs.style.accent = parent.modelData
                    }
                }
            }

        }
        ColourField {
            Kirigami.FormData.label: qsTr("Custom accent")
            value: win.prefs.style.accent
            onEdited: color => win.prefs.style.accent = color
        }
        QQC.CheckBox {
            objectName: "coverTint"
            text: "Tint music controls with the cover's colour"
            checked: win.prefs.style.coverTint
            onToggled: win.prefs.style.coverTint = checked
        }
        QQC.ComboBox {
            objectName: "themePicker"
            Kirigami.FormData.label: "Colours:"
            textRole: "label"
            valueRole: "key"
            model: [{ key: "dark", label: "Dark" }, { key: "light", label: "Light" }, { key: "system", label: "Follow Plasma" }]
            currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.style.theme))
            onActivated: win.prefs.style.theme = currentValue
        }
        Flow {
            Layout.fillWidth: true
            Kirigami.FormData.label: "Island colour:"
            spacing: 8
            Repeater {
                model: ["", "#000000", "#1c1c1e", "#0b1f33", "#1e1033", "#0f2a1d", "#2a1512", "#f2f2f7", "#fff4dc"]
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    objectName: "islandColor" + index
                    readonly property bool current: (win.prefs.style.color || "").toLowerCase() === modelData
                    width: 26
                    height: 26
                    radius: 13
                    // The first one is the theme's own colour, shown half dark, half light.
                    color: modelData || "#000000"
                    border.width: current ? 3 : 1
                    border.color: current ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                    Rectangle {
                        visible: parent.modelData === ""
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.rightMargin: parent.border.width
                        width: parent.width / 2 - parent.border.width
                        height: parent.height - 2 * parent.border.width
                        radius: height / 2
                        color: "#f2f2f7"
                    }
                    QQC.ToolTip.visible: swatchArea.containsMouse
                    QQC.ToolTip.text: modelData === "" ? "The theme's colour" : modelData
                    MouseArea {
                        id: swatchArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.prefs.style.color = parent.modelData
                    }
                }
            }

        }
        ColourField {
            Kirigami.FormData.label: qsTr("Custom pill colour")
            value: win.prefs.style.color
            onEdited: color => win.prefs.style.color = color
        }
        SliderRow {
            objectName: "islandOpacity"
            Kirigami.FormData.label: "Opacity:"
            from: 20; to: 100; suffix: "%"
            value: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent)
            onMoved: v => win.prefs.style.opacity = v
        }
        QQC.CheckBox {
            objectName: "translucent"
            text: "Blur what shows through"
            enabled: L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) < 100
            checked: win.prefs.style.translucent
            onToggled: {
                // Old configs have no opacity yet; keep the one they see instead of letting it follow this box.
                if (win.prefs.style.opacity < 0)
                    win.prefs.style.opacity = L.islandOpacity(-1, win.prefs.style.translucent)
                win.prefs.style.translucent = checked
            }
        }
        SliderRow {
            objectName: "blurStrength"
            Kirigami.FormData.label: "Blur strength:"
            visible: win.blur !== null
            enabled: win.blur !== null && win.blur.effect !== "" && win.prefs.style.translucent
            from: 1; to: 15; suffix: ""
            value: win.blur ? win.blur.strength : 12
            onMoved: v => win.blur.strength = v
        }
        QQC.Label {
            visible: win.blur !== null
            Layout.maximumWidth: 380
            wrapMode: Text.WordWrap
            opacity: 0.7
            font: Kirigami.Theme.smallFont
            text: win.blur && win.blur.effect === "" ? "No blur effect is running in KWin."
                : "KWin has one blur strength for every window, so this changes the blur everywhere"
                  + (win.blur && win.blur.effect === "better_blur_dx" ? " (Better Blur DX's setting)." : ".")
        }
        QQC.CheckBox {
            objectName: "liveBars"
            text: "Level bars follow the sound"
            checked: win.prefs.style.liveBars
            onToggled: win.prefs.style.liveBars = checked
        }
        Item { Kirigami.FormData.isSection: true }
        Presets {
            Kirigami.FormData.label: qsTr("Size preset")
            options: ["Compact", "Standard", "Large"]
            selectedIndex: win.sizePreset
            onChosen: index => win.applyPreset(win.prefs.shape, win.sizeProfiles[index])
        }
        SliderRow {
            objectName: "musicWidth"
            Kirigami.FormData.label: qsTr("Music pill width")
            from: 0; to: 660; suffix: " px"
            value: win.prefs.shape.musicWidth
            onMoved: v => win.prefs.shape.musicWidth = v
        }
        SliderRow {
            objectName: "musicHeight"
            Kirigami.FormData.label: qsTr("Music pill height")
            from: 24; to: 64; suffix: " px"
            value: win.prefs.shape.musicHeight || win.prefs.shape.height
            onMoved: v => win.prefs.shape.musicHeight = v
        }
        SliderRow {
            objectName: "panelWidth"
            Kirigami.FormData.label: qsTr("Expanded panel width")
            from: 580; to: 860; suffix: " px"
            value: win.prefs.shape.panelWidth
            onMoved: v => win.prefs.shape.panelWidth = v
        }
        SliderRow {
            objectName: "panelHeight"
            Kirigami.FormData.label: qsTr("Expanded panel height")
            from: 420; to: 720; suffix: " px"
            value: win.prefs.shape.panelHeight || 580
            onMoved: v => win.prefs.shape.panelHeight = v
        }
        SliderRow {
            objectName: "topGap"
            Kirigami.FormData.label: qsTr("Distance from top")
            from: 0; to: 72; suffix: " px"
            value: win.prefs.shape.topGap >= 0 ? win.prefs.shape.topGap : win.prefs.style.look === "pill" ? 6 : 0
            onMoved: v => win.prefs.shape.topGap = v
        }
        SliderRow {
            objectName: "spacing"
            Kirigami.FormData.label: qsTr("Element spacing")
            from: 3; to: 20; suffix: " px"
            value: win.prefs.shape.spacing
            onMoved: v => win.prefs.shape.spacing = v
        }
        SliderRow {
            objectName: "iconSize"
            Kirigami.FormData.label: qsTr("Icon size")
            from: 10; to: 24; suffix: " px"
            value: win.prefs.shape.iconSize
            onMoved: v => win.prefs.shape.iconSize = v
        }
        SliderRow {
            objectName: "textSize"
            Kirigami.FormData.label: qsTr("Text size")
            from: 9; to: 20; suffix: " px"
            value: win.prefs.shape.textSize
            onMoved: v => win.prefs.shape.textSize = v
        }
        SliderRow {
            Kirigami.FormData.label: "Height:"
            from: 24; to: 64; suffix: " px"
            value: win.prefs.shape.height
            onMoved: v => win.prefs.shape.height = v
        }
        SliderRow {
            Kirigami.FormData.label: "Width when empty:"
            from: 100; to: 320; suffix: " px"
            value: win.prefs.shape.idleWidth
            onMoved: v => win.prefs.shape.idleWidth = v
        }
        SliderRow {
            Kirigami.FormData.label: "Width with music or timer:"
            from: 160; to: 560; suffix: " px"
            value: win.prefs.shape.compactWidth
            onMoved: v => win.prefs.shape.compactWidth = v
        }
        SliderRow {
            Kirigami.FormData.label: "Corner roundness:"
            from: 0; to: 20; suffix: " px"
            value: win.prefs.shape.radius
            onMoved: v => win.prefs.shape.radius = v
        }
        SliderRow {
            Kirigami.FormData.label: "Curves at the top:"
            enabled: win.prefs.style.look === "notch"
            from: 0; to: 16; suffix: " px"
            value: win.prefs.shape.ears
            onMoved: v => win.prefs.shape.ears = v
        }
        Item { Kirigami.FormData.isSection: true }
        QQC.CheckBox {
            Kirigami.FormData.label: "Top of the open panel:"
            text: "Time"
            checked: win.prefs.panel.time
            onToggled: win.prefs.panel.time = checked
        }
        QQC.CheckBox {
            text: "Date"
            checked: win.prefs.panel.date
            onToggled: win.prefs.panel.date = checked
        }
    }
    }
}
