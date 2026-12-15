import QtQuick
PixelSprite {
    tint: avatar.mood==="device" ? "#ffae6c" : avatar.mood==="charging" ? "#5dffa8" : "#a7d7ff"
    pattern: ".....+...........#........########...##########.##oo####oo####oo####oo##.####++####...########.."
    pace: 620; tilt: -9; hop: 1
    Rectangle {
        x: 7; y: 10; width: 14; height: 2; color: "#77dfff"
        SequentialAnimation on opacity {
            running: avatar.awake; loops: Animation.Infinite
            PauseAnimation { duration: avatar.mood==="charging" ? 300 : 3000 }
            NumberAnimation { to: 1; duration: 85 }
            NumberAnimation { to: 0; duration: 110 }
        }
        opacity: 0
    }
}
