import QtQuick
Card {
    Label { text: "Windows notifications"; font.bold: true }
    Label { text: notices.status; color: theme.muted }
    Label { text: "Only apps that send Windows notifications are supported. TABLETKA keeps the last 80 in memory. Clearing them does not dismiss Windows notifications."; color: theme.muted }
    Choice {
        options: [notices.connected ? "Disconnect" : "Request Windows access","Windows permissions"]
        current: -1
        onPick: v=>{
            if(v===1) Qt.openUrlExternally("ms-settings:privacy-notifications")
            else if(notices.connected) { prefs.apps=false; notices.disconnectListener() }
            else { prefs.apps=true; notices.request() }
        }
    }
    SwitchRow { title: "Do Not Disturb"; checked: prefs.dnd; onToggle: prefs.dnd=!prefs.dnd }
    SwitchRow { title: "Hide sensitive previews"; checked: prefs.privateText; onToggle: prefs.privateText=!prefs.privateText }
    Repeater {
        model: notices.apps
        SwitchRow { title: modelData; checked: !notices.blocked.includes(modelData); onToggle: notices.block(modelData) }
    }
}
