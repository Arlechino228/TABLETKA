import QtQuick
import QtQuick.Dialogs
Item {
    id: player
    property color ink
    readonly property var track: mediaService.data
    readonly property string trackKey: (track.title || "")+"\n"+(track.artist || "")
    readonly property bool lyricsActive: visible && root.live && showLyrics
    function syncLyrics() {
        if(lyricsActive) lyrics.track(track.title || "",track.artist || "")
        else lyrics.suspend()
    }
    onTrackKeyChanged: if(lyricsActive) syncLyrics()
    onLyricsActiveChanged: syncLyrics()
    Component.onDestruction: lyrics.suspend()
    property bool showLyrics: false
    readonly property bool available: !!track.title || !!track.artist || !!track.duration || !!track.toggle
    Text {
        anchors.centerIn: parent; visible: !player.available
        text: track.notice && track.notice!=="No active media session" ? track.notice : "Nothing playing"
        color: player.ink; opacity: 0.65; font.pixelSize: 13
    }
    Item {
        width: 720; height: 297; anchors.centerIn: parent; visible: player.available
        Rectangle {
            width: 170; height: 170; radius: 16; color: "#243340"
            Image { anchors.centerIn: parent; source: "qrc:/assets/icons/island/music.svg"; width: 60; height: 60; opacity: 0.55 }
            Image { anchors.fill: parent; source: track.cover || ""; fillMode: Image.PreserveAspectFit; cache: false }
        }
        Column {
            x: 200; width: 520; spacing: 3
            Text { text: track.title || ""; font.pixelSize: 26; font.bold: true; color: player.ink; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText }
            Text { text: [track.artist,track.album].filter(Boolean).join("  ·  "); font.pixelSize: 15; color: player.ink; opacity: 0.7; width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText }
        }
        Row {
            x: 200; y: 103; spacing: 12; visible: !player.showLyrics
            PillButton {
                label: track.muted ? "Unmute" : "Mute"
                enabled: track.volume!==undefined; onClicked: mediaService.command("mute",0)
            }
            TrackBar { width: 130; y: 3; ink: player.ink; value: track.volume || 0; enabled: track.volume!==undefined; onCommit: f=>mediaService.command("volume",f) }
            Text { y: 6; text: track.volume===undefined ? "—" : Math.round(track.volume*100)+"%"; color: player.ink }
            PillButton { label: "Import LRC / TXT"; enabled: !!track.title; onClicked: picker.open() }
        }
        TrackBar {
            y: 186; width: parent.width; ink: player.ink; enabled: !!track.seek
            value: track.duration ? track.position/track.duration : 0
            onCommit: f=>mediaService.command("seek",f)
        }
        Text { y: 207; text: track.duration ? desktop.stamp(track.position) : "—"; color: player.ink; font.pixelSize: 11 }
        Text { y: 207; anchors.right: parent.right; text: track.duration ? desktop.stamp(track.duration) : "—"; color: player.ink; font.pixelSize: 11 }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter; y: 233; spacing: 22
            Repeater {
                model: ["previous","toggle","next"]
                PillButton {
                    width: index===1 ? 54 : 38; height: width; anchors.verticalCenter: parent.verticalCenter
                    icon: index===1 ? (track.playing ? "pause" : "play") : modelData
                    quiet: index!==1; enabled: !!track[modelData]
                    onClicked: mediaService.command(modelData,0)
                }
            }
        }
        PillButton {
            anchors.right: parent.right; y: 244; label: "Lyrics"; selected: player.showLyrics
            onClicked: player.showLyrics=!player.showLyrics
        }
    FileDialog {
        id: picker
        nameFilters: ["Lyrics (*.lrc *.txt)"]
        onVisibleChanged: root.dialogOpen=visible
        onAccepted: lyrics.load(selectedFile)
    }
    ListView {
        id: lines
        x: 200; y: 67; height: 110; width: 520; visible: player.showLyrics
        clip: true; model: player.lyricsActive ? lyrics.lines : []
        currentIndex: player.lyricsActive && lyrics.timed && track.duration ? lyrics.line(track.position) : -1
        preferredHighlightBegin: height/2-14; preferredHighlightEnd: height/2+14
        highlightRangeMode: lyrics.timed && track.duration ? ListView.StrictlyEnforceRange : ListView.NoHighlightRange
        highlightMoveDuration: moving ? 220 : 0
        interactive: !lyrics.timed || !track.duration
        delegate: Text {
            width: lines.width; text: modelData; textFormat: Text.PlainText; wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter; color: player.ink
            font.bold: ListView.isCurrentItem; font.pixelSize: 15; padding: 5
            opacity: !lyrics.timed || ListView.isCurrentItem ? 1 : 0.52
            Behavior on opacity { NumberAnimation { duration: moving ? 180 : 0 } }
        }
    }
    Text {
        visible: player.showLyrics && !!lyrics.message && !lyrics.lines.length; text: lyrics.message; color: player.ink; opacity: 0.64
        anchors.horizontalCenter: lines.horizontalCenter; y: 112
    }
}
}
