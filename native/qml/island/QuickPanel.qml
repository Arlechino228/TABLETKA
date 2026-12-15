import QtQuick
Item {
    id: quick
    readonly property var audio: mediaService.data
    objectName: "wifiPanel"
    Loader {
        id: detail
        anchors.fill: parent
        active: root.controlPanel!==0
        sourceComponent: root.controlPanel===3 ? mixer : devices
        onLoaded: if(moving) show.restart()
        NumberAnimation { id: show; target: detail; property: "opacity"; from: .4; to: 1; duration: 140 }
    }
    Component { id: mixer; MixerPanel {} }
    Component { id: devices; DevicePanel {} }
    Column {
        visible: root.controlPanel===0
        width: parent.width; spacing: 10
        Repeater {
            model: ["Wi-Fi","Bluetooth"]
            Rectangle {
                id: tile
                required property int index
                required property string modelData
                readonly property var service: index ? bluetoothService : networkService
                readonly property var info: service.data
                width: parent.width; height: 97; color: "#243340"; radius: 15
                Image { x: 15; y: 15; width: 18; height: 18; source: "qrc:/assets/icons/island/"+(tile.index?"bluetooth":"wifi")+".svg" }
                Text { x: 42; y: 13; text: tile.modelData; font.pixelSize: 15; font.weight: Font.DemiBold; color: "white" }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 15; y: 12
                    width: 47; height: 24; radius: 12
                    color: tile.info.on ? prefs.accent : "#485966"
                    enabled: !!tile.info.toggle && !tile.service.busy
                    opacity: enabled ? 1 : .55
                    Behavior on color { enabled: moving; ColorAnimation { duration: 160 } }
                    Rectangle {
                        x: tile.info.on ? 26 : 3; y: 3; width: 18; height: 18; radius: 9; color: "white"
                        Behavior on x { enabled: moving; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                    MouseArea { anchors.fill: parent; onClicked: tile.service.act(tile.index ? "radio" : "toggleWifi") }
                }
                Text {
                    x: 15; y: 47; width: 275; height: 44; font.pixelSize: 12
                    elide: Text.ElideRight; wrapMode: Text.Wrap; maximumLineCount: 2; textFormat: Text.PlainText
                    color: "#b1c2d1"
                    text: tile.service.busy && !tile.info.adapter ? "Checking devices..." :
                          tile.index && tile.info.connected ? tile.info.connected+" connected   "+tile.info.name :
                          !tile.index && tile.info.name ? tile.info.name+"   "+tile.info.signal+"%   "+tile.info.security :
                          (tile.info.connected && !tile.index ? "Connected. " : "")+(tile.service.message || (!tile.info.adapter ? "Adapter unavailable" : !tile.info.on ? "Off" :
                          tile.index ? (tile.info.paired || 0)+" paired" : "Not connected"))
                }
                PillButton {
                    objectName: tile.index ? "devicesButton" : "networksButton"
                    anchors.right: parent.right; anchors.rightMargin: 15; y: 49
                    selected: true; label: tile.index ? "Devices" : "Networks"
                    onClicked: root.controlPanel=tile.index+1
                }
            }
        }
        Rectangle {
            width: parent.width; height: 148; color: "#243340"; radius: 15
            Text { x: 15; y: 12; text: "Sound"; font.pixelSize: 15; color: "white" }
            Text { x: 15; y: 37; text: quick.audio.volume===undefined ? "Output unavailable" : "Default Windows output"; color: "#b1c2d1" }
            TrackBar { x: 18; y: 65; width: 250; ink: "white"; enabled: quick.audio.volume!==undefined; value: quick.audio.volume || 0; onCommit: f=>mediaService.command("volume",f) }
            Text { x: 280; y: 68; text: quick.audio.volume===undefined ? "—" : Math.round(quick.audio.volume*100)+"%"; color: "white" }
            PillButton { x: 324; y: 61; label: quick.audio.muted ? "Unmute" : "Mute"; enabled: quick.audio.volume!==undefined; onClicked: mediaService.command("mute",0) }
            PillButton { objectName: "mixerButton"; anchors.horizontalCenter: parent.horizontalCenter; y: 103; selected: true; label: "Volume Mixer"; onClicked: root.controlPanel=3 }
        }
    }
}
