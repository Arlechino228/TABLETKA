import QtQuick
import "../components"
import "../../island"
import "../../themes"

Column {
    spacing: 14
    Card {
        SwitchRow { title: "Start TABLETKA when I sign in to Windows"; checked: desktop.autostart; onToggle: if(!testing) desktop.autostart=!desktop.autostart }
        Label { text: "Settings opens from the island or the system tray." }
        Label { text: desktop.shortcut ? "Recover island and Settings    Ctrl + Alt + "+"TIB"[prefs.restoreKey] : "Global shortcut unavailable" }
        Choice { options: ["Show / hide island","Quit TABLETKA"]; current: -1; onPick: v=>v===0 ? desktop.toggle() : Qt.quit() }
    }
}

