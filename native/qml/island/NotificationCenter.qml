import QtQuick
Item {
    id: center
    property string filter: ""
    readonly property var visibleItems: notices.items.filter(row=>!filter || row.app===filter)
    Row {
        spacing: 8
        PillButton { label: prefs.dnd ? "Do Not Disturb · On" : "Do Not Disturb"; selected: prefs.dnd; onClicked: prefs.dnd=!prefs.dnd }
        PillButton { label: prefs.privateText ? "Previews hidden" : "Hide previews"; selected: prefs.privateText; onClicked: prefs.privateText=!prefs.privateText }
        PillButton { label: "Settings"; onClicked: { root.page=3; board.configure() } }
        PillButton { visible: !!center.filter; label: notices.blocked.includes(center.filter) ? "Unblock" : "Block"; onClicked: notices.block(center.filter) }
        PillButton { label: "Clear local history"; onClicked: { notices.clear(center.filter); center.filter="" } }
    }
    Text { x: 2; y: 40; width: parent.width; elide: Text.ElideRight; color: board.muted; text: notices.status; font.pixelSize: 12 }
    ListView {
        y: 67; width: 194; height: parent.height-y; clip: true; spacing: 5
        model: [""].concat(notices.apps)
        delegate: Rectangle {
            width: 186; height: 33; radius: 9
            color: center.filter===modelData ? "#38526a" : "#243340"
            Text { x: 10; width: parent.width-20; anchors.verticalCenter: parent.verticalCenter; text: (modelData || "All apps")+(notices.blocked.includes(modelData)?" · off":""); textFormat: Text.PlainText; color: "white"; elide: Text.ElideRight }
            MouseArea { anchors.fill: parent; onClicked: center.filter=modelData }
        }
    }
    ListView {
        x: 204; y: 67; width: parent.width-x; height: parent.height-y; clip: true; spacing: 6
        model: center.visibleItems
        delegate: Rectangle {
            width: ListView.view.width; height: 62; radius: 12; color: "#243340"
            Image { x: 12; y: 16; width: 28; height: 28; source: modelData.icon || "qrc:/assets/icons/island/bell.svg" }
            Text { x: 52; y: 9; width: parent.width-175; text: modelData.app; font.bold: true; color: "white"; textFormat: Text.PlainText; elide: Text.ElideRight }
            Text { x: 52; y: 32; width: parent.width-70; color: "#bbcedb"; text: modelData.text || "Preview unavailable"; textFormat: Text.PlainText; elide: Text.ElideRight }
            Text { anchors.right: parent.right; anchors.rightMargin: 12; y: 10; text: modelData.time; color: "#adbdcc" }
        }
        Text { visible: !parent.count; anchors.centerIn: parent; text: "No notifications in TABLETKA"; color: board.muted }
    }
}
