import QtQuick
import "../components"
import "../../island"
import "../../themes"

Column {
    spacing: 14
    Card {
        Label { text: "Layout" }
        Choice { options: ["Classic Island","Full Bar Island","Split Island","Dock Island","Sidebar Island"]; current: prefs.layout; onPick: v=>prefs.layout=v }
    }
    Card {
        Label { text: "Display" }
        Choice { options: Qt.application.screens.map(s=>s.name); current: prefs.monitor; onPick: v=>prefs.monitor=v }
        Rectangle {
            width: 280; height: 160; radius: 13; color: theme.sidebar; anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: 4
                Rectangle {
                    width: index<2 ? 80 : 12; height: index<2 ? 12 : 70; radius: 6
                    x: index<2 ? 100 : index===2 ? 8 : 260
                    y: index<2 ? (index===0 ? 8 : 140) : 45
                    color: index===root.side ? prefs.accent : theme.muted
                    visible: prefs.layout!==4 || index>=2
                    MouseArea { anchors.fill: parent; onClicked: prefs.edge=index }
                }
            }
            Label { anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter; text: ["Top","Bottom","Left","Right"][root.side] }
        }
    }
}
