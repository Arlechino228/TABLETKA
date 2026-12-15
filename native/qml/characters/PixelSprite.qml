import QtQuick
Item {
    id: sprite
    required property string pattern
    required property color tint
    property int pace: 1200
    property real tilt: 4
    property real hop: 2
    Item {
        width: 28; height: 20
        rotation: avatar.asleep ? 0 : sprite.tilt*avatar.beat
        transform: Scale { origin.y: 18; yScale: avatar.asleep ? 0.62 : 1+avatar.beat*.14 }
        Repeater {
            model: sprite.pattern.length
            Rectangle {
                required property int index
                x: 2+(index%12)*2; y: 2+Math.floor(index/12)*2
                width: 2; height: 2
                visible: sprite.pattern[index]!=="."
                color: sprite.pattern[index]==="o" ? "#111824" : sprite.pattern[index]==="+" ? "#ffbc55" : sprite.tint
            }
        }
        SequentialAnimation on y {
            running: avatar.awake && !avatar.asleep
            loops: Animation.Infinite
            NumberAnimation { to: -sprite.hop; duration: sprite.pace; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: sprite.pace; easing.type: Easing.InOutSine }
        }
    }
}
