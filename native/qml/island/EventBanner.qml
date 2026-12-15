import QtQuick
import "../characters"
Item {
    id: banner
    objectName: "compactEvent"
    property var event: root.notice
    readonly property var toast: event.toast ? notices.items.find(row=>row.id===event.toast) : null
    readonly property bool battery: event.icon==="battery"
    readonly property color tone: event.type==="low" ? "#ff5869" : event.type==="charging" ? "#5ee69d" : prefs.accent
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight
    readonly property bool hasPet: prefs.character && prefs.avatar!==11
    readonly property int petSpace: hasPet ? 50+(climate.rain ? 22 : 0) : 0
    Row {
        id: content
        anchors.centerIn: parent; spacing: 12
        BatteryGlyph { visible: banner.battery; width: 43; height: 17; anchors.verticalCenter: parent.verticalCenter }
        Image { visible: !banner.battery; source: banner.toast && banner.toast.icon ? banner.toast.icon : event.icon ? "qrc:/assets/icons/island/"+event.icon+".svg" : ""; width: 17; height: 17; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: banner.toast ? banner.toast.app+"   "+banner.toast.time.slice(-5)+(prefs.privateText ? "" : "   "+banner.toast.text) : event.text || ""; textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0,Math.min(banner.toast ? Math.max(implicitWidth,root.contentLimit) : implicitWidth,(banner.toast ? Math.min(620,root.display.width-32) : root.contentLimit)-28-(banner.battery ? 43 : 17)-12-(banner.hasPet ? banner.petSpace+12 : 0))); elide: Text.ElideRight
            font.pixelSize: 13; font.weight: Font.DemiBold; color: banner.battery ? banner.tone : skin.ink
        }
        Item {
            visible: banner.hasPet; width: banner.petSpace; height: 24
            Avatar { x: 16; inlineBattery: false; ink: skin.ink; mood: prefs.expressions ? banner.event.type || "" : "" }
        }
    }

    SequentialAnimation on opacity {
        running: moving && banner.visible && banner.event.type==="low"; loops: 3
        NumberAnimation { to: .6; duration: 380 }
        NumberAnimation { to: 1; duration: 380 }
    }
    NumberAnimation on opacity { running: moving && prefs.transitions && prefs.eventStyle!==2 && banner.event.type!=="low"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
    NumberAnimation on x { running: moving && prefs.transitions && prefs.eventStyle===1; from: -8; to: 0; duration: 200; easing.type: Easing.OutCubic }
    NumberAnimation on scale { running: moving && prefs.transitions && prefs.eventStyle===0; from: 1-.16*prefs.intensity; to: 1; duration: 220; easing.type: Easing.OutCubic }
}
