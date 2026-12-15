import QtQuick
import "../island"
Item {
    Cat {
        id: cat
        anchors.verticalCenter: parent.verticalCenter
        walking: Math.abs(x)>.4 && avatar.awake && !avatar.asleep && !avatar.dancing
        asleep: avatar.asleep
        happy: avatar.mood==="charged" || avatar.mood==="music"
        ink: avatar.mood==="low" ? "#ff7777" : avatar.mood==="charging" ? "#64e8a4" : avatar.ink
        rotation: avatar.asleep ? -8 : avatar.mood==="notification" ? 14 : avatar.beat*14
        transform: Scale { origin.y: 18; yScale: avatar.asleep ? .55 : 1+avatar.beat*.18 }
        SequentialAnimation on x {
            running: avatar.awake && !avatar.asleep && !avatar.dancing
            loops: Animation.Infinite
            PauseAnimation { duration: 3600 }
            NumberAnimation { to: -6; duration: 650 }
            NumberAnimation { to: 5; duration: 950 }
            NumberAnimation { to: 0; duration: 450 }
        }
    }
    Text { visible: avatar.asleep || avatar.mood!==""; text: avatar.asleep ? "z" : avatar.mood==="low" ? "!" : "♥"; color: cat.ink; font.pixelSize: 9 }
}
