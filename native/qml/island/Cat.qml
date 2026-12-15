import QtQuick

Item {
    id: cat
    property color ink: "white"
    width: 28
    height: 18
    // Sitting pose adapted from the local PixelCat artwork.
    property bool walking: false
    property bool asleep: false
    property bool happy: false
    property bool step: false
    Timer { running: cat.walking && cat.visible; interval: 145; repeat: true; onTriggered: cat.step=!cat.step }
    readonly property string walk: ".........#...#"+"#........#####"+"#........#.#.#"+
        ".#.......#####"+"..##########.."+"..##########.."+"..##########.."+
        (step ? "...##....##..."+"..##......##.." : "..##......##.."+"...##....##...")
    readonly property string pixels: walking ? walk : ".........#...#"+".........#####"+".........#.#.#"+
        ".........#####"+"......#######."+".....########."+"#....########."+"#....########."+".####.##.##..."
    Repeater {
        model: cat.pixels.length
        Rectangle {
            required property int index
            x: index%14*2
            y: Math.floor(index/14)*2
            width: 2; height: 2
            color: cat.ink
            visible: (cat.asleep || cat.happy) && (index===38 || index===40) ? true : cat.pixels[index]==="#"
        }
    }
    SequentialAnimation on scale {
        running: moving && cat.visible && !cat.asleep
        loops: Animation.Infinite
        PauseAnimation { duration: 2500 }
        NumberAnimation { to: 0.89; duration: 180 }
        NumberAnimation { to: 1; duration: 240 }
    }
}
