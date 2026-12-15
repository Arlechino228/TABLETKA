import QtQuick
Rectangle {
    id: mixer
    objectName: "mixerPage"
    color: "#243340"; radius: 16
    readonly property var d: audioMixer.data
    property string picker: ""
    PillButton { objectName: "mixerBack"; x: 10; y: 10; icon: "back"; onClicked: mixer.picker ? mixer.picker="" : root.controlPanel=0 }
    Text { x: 48; y: 15; text: "Volume Mixer"; color: "white"; font.bold: true; font.pixelSize: 16 }
    PillButton { anchors.right: parent.right; anchors.rightMargin: 12; y: 10; label: "Refresh"; enabled: !audioMixer.busy; onClicked: audioMixer.act("refresh") }
    Text { x: 15; y: 49; width: parent.width-30; color: "#b1c2d1"; text: "Choose an endpoint to adjust its level here."; font.pixelSize: 12 }
    Column {
        visible: !mixer.picker
        x: 12; y: 74; spacing: 6; width: parent.width-24
        Repeater {
            model: ["output","input"]
            Rectangle {
                required property string modelData
                readonly property var endpoint: mixer.d[modelData] || {}
                width: parent.width; height: 51; radius: 10; color: "#192938"
                Text {
                    x: 10; y: 5; width: parent.width-22; elide: Text.ElideRight; color: prefs.accent; font.pixelSize: 12
                    textFormat: Text.PlainText
                    text: (modelData==="output" ? "Output" : "Input")+"   "+(parent.endpoint.name || "Unavailable")+"   >"
                }
                MouseArea { width: parent.width; height: 25; onClicked: mixer.picker=parent.modelData }
                TrackBar {
                    ink: "white"; x: 12; y: 23; width: parent.width-75; value: parent.endpoint.value || 0
                    enabled: !!parent.endpoint.key
                    onCommit: f=>audioMixer.act("volume",{key:parent.endpoint.key,value:f})
                }
                Text { x: parent.width-48; y: 27; text: Math.round((parent.endpoint.value || 0)*100)+"%"; color: "white" }
            }
        }
    }
    ListView {
        id: apps
        x: 12; y: mixer.picker ? 75 : 192; width: parent.width-24; height: parent.height-y-48; clip: true
        model: mixer.picker ? mixer.d[mixer.picker+"s"] || [] : mixer.d.sessions || []
        spacing: 3
        delegate: Rectangle {
            required property var modelData
            width: apps.width; height: 36; radius: 9; color: "#192938"
            Text {
                x: 10; width: mixer.picker ? parent.width-20 : 138; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                text: (modelData.primary ? "Default   " : "")+modelData.name; textFormat: Text.PlainText
                color: modelData.active || modelData.primary ? prefs.accent : "white"; font.pixelSize: 12
            }
            MouseArea {
                anchors.fill: parent; enabled: !!mixer.picker && !audioMixer.busy
                onClicked: { audioMixer.act("select",{tag:mixer.picker,key:modelData.key});mixer.picker="" }
            }
            TrackBar {
                ink: "white"; visible: !mixer.picker; x: 158; width: parent.width-217; anchors.verticalCenter: parent.verticalCenter
                value: modelData.value || 0; onCommit: f=>audioMixer.act("volume",{key:modelData.key,value:f})
            }
            Text { visible: !mixer.picker; x: parent.width-49; y: 9; color: "white"; text: Math.round((modelData.value || 0)*100)+"%" }
        }
        Text { visible: !apps.count; anchors.centerIn: parent; color: "#b1c2d1"; text: audioMixer.busy ? "Loading..." : mixer.picker ? "No devices" : "No audio sessions" }
    }
    Row {
        x: 12; y: parent.height-40; spacing: 6
        PillButton { label: "Windows defaults"; onClicked: Qt.openUrlExternally("ms-settings:sound") }
        PillButton { label: "Windows mixer"; onClicked: Qt.openUrlExternally("ms-settings:apps-volume") }
    }
}
