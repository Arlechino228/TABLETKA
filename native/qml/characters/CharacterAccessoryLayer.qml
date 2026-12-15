import QtQuick
Item {
    id: gear
    readonly property int crown: [2,0,3,2,2,3,2,6,2,1,1,1,4,2,4,5,3,5,3,2,4,0,4,2,2][avatar.choice] || 0
    readonly property int span: [24,22,25,22,21,24,20,25,24,20,24,20,20,16,22,26,21,23,27,24,26,17,22,24,15][avatar.choice] || 22
    Item {
        objectName: "winter"
        visible: avatar.winter
        x: (28-width)/2; y: gear.crown-4; width: gear.span; height: 9
        Rectangle { x: 2; width: parent.width-4; height: 7; radius: 3; color: "#e93750" }
        Rectangle { y: 5; width: parent.width; height: 3; color: "white"; radius: 1 }
        Rectangle { x: 3; y: -3; width: 5; height: 5; radius: 2.5; color: "white" }
        Rectangle {
            x: 2; y: 23-gear.crown; width: parent.width-4; height: 4; color: "#e93750"
            Repeater { model: 3; Rectangle { x: parent.width*(index+.4)/3; width: 2; height: 4; color: "white" } }
            Rectangle {
                x: parent.width-4; y: 3; width: 4; height: 5; color: "#ed3653"
                transformOrigin: Item.Top; rotation: climate.wind ? -42-motion.bob*20 : -12
                Rectangle { y: 2; width: 4; height: 1; color: "white" }
            }
        }
    }
    Item {
        objectName: "umbrella"
        x: 24; y: 2; width: gear.span+6; height: 24
        scale: prefs.accessories && climate.rain ? 1 : 0
        visible: scale>0
        transformOrigin: Item.Bottom
        Behavior on scale { enabled: moving; NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
        rotation: -9+motion.bob*7-avatarTilt.rotation
        Rectangle { x: parent.width/2; width: 2; height: 22; color: "#ffd381" }
        Rectangle { width: parent.width; height: 12; radius: 6; color: "#56bfff" }
        Rectangle { y: 6; width: parent.width; height: 6; color: "#398add" }
        Rectangle { x: parent.width/2-3; width: 7; height: 12; radius: 2; color: "#87e4ff" }
    }
    Item {
        id: cans
        objectName: "headphones"
        property real worn: prefs.headphones && life.listening ? 1 : 0
        property bool ready: false
        Component.onCompleted: ready=true
        Behavior on worn { enabled: cans.ready && moving; NumberAnimation { duration: 300; easing.type: Easing.InOutCubic } }
        width: gear.span+5; height: 15
        visible: worn>0; opacity: worn
        x: (28-width)/2; y: gear.crown-1-3*(1-worn)
        Item {
            width: parent.width; height: 9; clip: true
            Rectangle { width: parent.width; height: 17; radius: 8; color: "transparent"; border.width: 2; border.color: "#85a7df" }
        }
        Repeater {
            model: 2
            Rectangle { x: index ? cans.width-4 : -1; y: 7; width: 5; height: 9; radius: 2; color: "#596adc"; border.color: "#b1d6ff" }
        }
        Text { x: -11; y: 9-avatar.beat*6; text: "♪"; color: "#91dfff"; font.pixelSize: 12 }
    }
    Text {
        visible: prefs.expressions
        x: -19; y: 1
        color: avatar.surprised ? "#ffcc66" : avatar.ink
        text: avatar.surprised ? "!" : avatar.asleep ? "z" : climate.kind==="Clear" ? "✦" : ""
        font.bold: true; font.pixelSize: 12; opacity: .7+.3*motion.bob
    }
    Rectangle {
        objectName: "chargingBadge"
        visible: avatar.inlineBattery && prefs.batteryIcon && (life.charging || life.low)
        x: climate.rain ? 55 : 36; y: 11; width: 14; height: 8; radius: 2
        color: "transparent"; border.color: life.low ? "#ff6871" : "#62e2a5"
        Rectangle { x: 2; y: 2; height: 4; width: life.low ? 2 : 4+(prefs.chargeMotion ? motion.bob*6 : 6); color: parent.border.color }
        Rectangle { x: 14; y: 2; width: 2; height: 4; color: parent.border.color }
    }
}
