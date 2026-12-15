import QtQuick
import "../components"
import "../../island"
import "../../themes"

Column {
    spacing: 14
    property int backdrop: 1
    property bool large: false
    property bool details: false
    Rectangle {
        width: parent.width; height: large ? 275 : 106; radius: 16
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: ["#181821","#5965ce","#e3e5ee"][backdrop] }
            GradientStop { position: 1; color: ["#373744","#df8396","#fff"][backdrop] }
        }
        Island {
            anchors.centerIn: parent
            width: large ? 860 : implicitWidth; height: large ? 395 : prefs.pillHeight
            scale: large ? Math.min(0.65,(parent.width-12)/860) : 1
            opened: large; demo: true
            visible: scroll.contentY<parent.height
            onToggle: large=!large
        }
    }
    Flow {
        width: parent.width; spacing: 10
        Choice { width: 194; options: ["Compact","Expanded"]; current: large?1:0; onPick: v=>large=v===1 }
        Choice { width: 235; options: ["Dark","Color","Light"]; current: backdrop; onPick: v=>backdrop=v }
    }
    Label { text: "Island style"; font.bold: true }
    Grid {
        width: parent.width; columns: 4; spacing: 8
        Repeater {
            model: ["Solid","Glass","Transparent","Cyberpunk","Paper","Terminal","Custom Animated"]
            Rectangle {
                width: (parent.width-24)/4; height: 83; radius: 12
                color: theme.card; border.width: 2; border.color: prefs.style===index ? prefs.accent : theme.line
                Surface {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 13
                    width: parent.width-20; height: 29
                    styleIndex: index
                    animateSurface: false
                    Text { anchors.centerIn: parent; text: desktop.clock+"     •     —°"; color: parent.ink; font.pixelSize: 11 }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; y: 51; text: modelData; color: theme.ink; font.pixelSize: 12 }
                MouseArea { id: galleryHit; hoverEnabled: true; anchors.fill: parent; onClicked: prefs.style=index }
            }
        }
    }
    Card {
        SwitchRow { title: "Light mode"; checked: prefs.light; onToggle: prefs.light=!prefs.light }
        Label { text: "Accent" }
        Row {
            spacing: 10
            Repeater {
                model: ["#55b7e9","#387df8","#8e5bef","#d44285","#cc512e","#14865a","#147e91"]
                Rectangle {
                    width: 26; height: 26; radius: 13; color: modelData
                    border.width: prefs.accent===color ? 2 : 0; border.color: theme.ink
                    MouseArea { anchors.fill: parent; onClicked: prefs.accent=modelData }
                }
            }
        }
        SwitchRow { title: "Style options"; checked: details; onToggle: details=!details }
        Column {
            width: parent.width; spacing: 10; visible: details
            SwitchRow { title: "Border"; checked: prefs.outline; onToggle: prefs.outline=!prefs.outline }
            Label { text: "Opacity" }
            Choice { options: ["50%","75%","100%"]; current: prefs.alpha*4-2; onPick: v=>prefs.alpha=(v+2)/4 }
            Label { text: "Corner radius" }
            Choice { options: ["0","8","12","24","30"]; current: [0,8,12,24,30].indexOf(prefs.rounding); onPick: v=>prefs.rounding=[0,8,12,24,30][v] }
            Label { text: "Custom Animated  ·  Background (#RRGGBB)" }
            TextInput {
                text: prefs.custom; color: theme.ink; selectByMouse: true
                validator: RegularExpressionValidator { regularExpression: /#[a-fA-F0-9]{6}/ }
                onEditingFinished: if (acceptableInput) prefs.custom=text
            }
            Label { text: "Glass uses translucency without system blur. GIF import is unavailable."; color: theme.muted }
        }
    }
    AudioOptions {}
    Card {
        SwitchRow { title: "Charging animation"; checked: prefs.chargeMotion; onToggle: prefs.chargeMotion=!prefs.chargeMotion }
        Label { text: "Event animation" }
        Choice { options: ["Scale","Slide","Instant"]; current: prefs.eventStyle; onPick: v=>prefs.eventStyle=v }
    }
    PresetsCard {}
    Card {
        Label { text: "Compact maximum width   ·   px" }
        Choice { options: [300, 330, 354, 380]; current: [300, 330, 354, 380].indexOf(prefs.pillWidth); onPick: v=>prefs.pillWidth=[300, 330, 354, 380][v] }
        Label { text: "Compact height   ·   px" }
        Choice { options: [36, 40, 42]; current: [36, 40, 42].indexOf(prefs.pillHeight); onPick: v=>prefs.pillHeight=[36, 40, 42][v] }
        Label { text: "Animation speed" }
        Choice { options: [0.7, 1, 1.4]; current: [0.7, 1, 1.4].indexOf(prefs.speed); onPick: v=>prefs.speed=[0.7, 1, 1.4][v] }
        SwitchRow { title: "Dynamic Island transitions"; checked: prefs.transitions; onToggle: prefs.transitions=!prefs.transitions }
    }
}
