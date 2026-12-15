import QtQuick
Row {
    spacing: 5
    Repeater {
        model: 2
        Rectangle {
            width: 11; height: avatar.asleep ? 2 : avatar.mood==="notification" ? 19 : 15
            anchors.verticalCenter: parent.verticalCenter; radius: 6; color: "white"
            rotation: avatar.dancing ? (index ? 16 : -16)*avatar.beat : 0
            Rectangle {
                visible: !avatar.asleep; width: 5; height: 6; radius: 3; color: "#162330"
                x: 3+(avatar.asleep ? 0 : characters.gaze.x)*2; y: 4+(avatar.asleep ? 0 : characters.gaze.y)*3
                Behavior on x { NumberAnimation { duration: 180 } }
                Behavior on y { NumberAnimation { duration: 180 } }
            }
            transform: Scale {
                origin.y: 7
                SequentialAnimation on yScale {
                    running: avatar.awake && !avatar.asleep; loops: Animation.Infinite
                    PauseAnimation { duration: 2900 }
                    NumberAnimation { to: .08; duration: 90 }
                    NumberAnimation { to: 1; duration: 120 }
                }
            }
        }
    }
}
