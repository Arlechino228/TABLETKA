import QtQuick
import QtQuick.Dialogs
import "../../characters"
Card {
    id: gallery
    objectName: "characterGallery"
    function snapshot(path) {
        if(testing) gallery.grabToImage(result=>result.saveToFile(path))
    }
    Label { text: "Character Gallery"; font.bold: true }
    Rectangle {
        width: parent.width; height: 74; color: "#141f29"; radius: 12
        Avatar { anchors.centerIn: parent; preview: true; awake: moving && scroll.contentY>=0 && gallery.mapToItem(scroll,0,0).y<scroll.height && gallery.mapToItem(scroll,0,0).y+120>0; scale: 2; choice: prefs.avatar }
    }
    Label { text: "Preview   ·   Combine effects for 15 seconds"; color: theme.muted }
    Flow {
        width: parent.width; spacing: 6
        Repeater {
            model: ["Snow","Rain","Music","Notification","Charging","Caps Lock","Sleep","Cursor tracking","Reset"]
            Rectangle {
                width: title.implicitWidth+20; height: 30; radius: 8
                color: root.sampleMask&(1<<index) ? prefs.accent : theme.line
                Text { id: title; text: modelData; anchors.centerIn: parent; color: theme.ink }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        let mask=root.sampleMask
                        if(index<2) mask&=~(1<<(1-index))
                        if(index===3 || index===5) mask&=~(1<<(8-index))
                        root.sampleMask=index===8 ? 0 : mask^(1<<index)
                    }
                }
            }
        }
    }
    Grid {
        width: parent.width; spacing: 7; columns: Math.max(3,Math.floor(width/110))
        Repeater {
            model: [1,2,7,3,0,12,13,5,14,15,16,17,18,19,20,21,22,23,24,10,11,4,6,8,9]
            Rectangle {
                id: tile
                required property int modelData
                readonly property bool selected: prefs.character ? modelData===prefs.avatar : modelData===11
                width: Math.floor((parent.width+7)/parent.columns)-7; height: 78; radius: 10
                border.width: selected ? 2 : 1; border.color: selected ? prefs.accent : theme.line
                color: "#141f29"
                Text { visible: tile.selected; text: "✓"; color: prefs.accent; x: parent.width-18; y: 4 }
                Loader {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 14
                    active: tile.modelData!==11
                    sourceComponent: tile.modelData===10 || [4,6,8,9].includes(tile.modelData) ? legacyTile : pixelTile
                    Component { id: pixelTile; PixelBody { kind: tile.modelData; scale: 1.35; happy: false; lookX: 0 } }
                    Component { id: legacyTile; Avatar { choice: tile.modelData; awake: false; preview: true } }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 50; text: characters.names[tile.modelData]; color: "#edf5ff"; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; onClicked: { prefs.avatar=tile.modelData; prefs.character=tile.modelData!==11 } }
            }
        }
    }
        SwitchRow { title: "Follow mouse"; checked: prefs.follow; onToggle: prefs.follow=!prefs.follow }
        SwitchRow { title: "Music headphones"; checked: prefs.headphones; onToggle: prefs.headphones=!prefs.headphones }
        SwitchRow { title: "Weather accessories"; checked: prefs.accessories; onToggle: prefs.accessories=!prefs.accessories }
        Label { text: "Character size" }
        Choice { options: [0.8, 1, 1.15]; current: [0.8, 1, 1.15].indexOf(prefs.avatarSize); onPick: v=>prefs.avatarSize=[0.8, 1, 1.15][v] }
        Label { text: "Character animation speed" }
        Choice { options: [0.6, 1, 1.5]; current: [0.6, 1, 1.5].indexOf(prefs.avatarSpeed); onPick: v=>prefs.avatarSpeed=[0.6, 1, 1.5][v] }
    SwitchRow { title: "React to activity and music"; checked: prefs.expressions; onToggle: prefs.expressions=!prefs.expressions }
    Choice { visible: prefs.avatar===10; options: ["Import local GIF"]; current: 0; onPick: picker.open() }
    Label { id: error; visible: !!text; color: theme.muted }
    FileDialog {
        id: picker; nameFilters: ["Animated GIF (*.gif)"]
        onAccepted: error.text=characters.importGif(selectedFile) ? "" : "Invalid GIF or too large (512 px, 8 MiB, 300 frames maximum)."
    }
}
