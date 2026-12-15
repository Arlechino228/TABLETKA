import QtQuick
Item {
    id: card
    property color ink

    readonly property var track: mediaService.data
    readonly property color muted: prefs.style===4 ? "#605448" : "#9baab8"
    MouseArea { anchors.fill: parent; onClicked: root.music=true }
    Rectangle {
        id: art
        width: 56; height: width; radius: 10
        color: "#243340"
        Image { anchors.centerIn: parent; width: 24; height: 24; source: "qrc:/assets/icons/island/music.svg"; opacity: 0.6 }
        Image { anchors.fill: parent; source: track.cover || ""; fillMode: Image.PreserveAspectFit; cache: false }
    }
    Column {
        x: art.width+12; y: (56-height)/2; width: parent.width-x; spacing: 2
        Repeater {
            model: [track.title || (track.notice && track.notice!=="No active media session" ? track.notice : "Nothing playing"),track.artist || ""]
            Text {
                width: parent.width; visible: !!modelData; text: modelData; textFormat: Text.PlainText
                elide: Text.ElideRight; color: index || !track.title ? card.muted : card.ink
                font.pixelSize: index ? 12 : 14; font.weight: !index && track.title ? Font.DemiBold : Font.Normal
            }
        }
    }
    Rectangle {
        y: 61; width: parent.width; height: 3; color: "#304353"; visible: !!track.duration
        Rectangle { height: 3; color: prefs.accent; width: parent.width*(track.duration ? track.position/track.duration : 0) }
    }
    Row {
        x: (parent.width-width)/2; y: 67; spacing: 20
        Repeater {
            model: ["previous","toggle","next"]
            PillButton {
                icon: index===1 ? (track.playing ? "pause" : "play") : modelData
                quiet: index!==1; enabled: !!track[modelData]
                onClicked: mediaService.command(modelData,0)
            }
        }
    }
}
