import QtQuick

Item {
    id: effect
    property string kind: ""
    property bool running: false
    clip: true
    readonly property bool falling: kind === "rain" || kind === "snow"

    Repeater {
        model: effect.falling ? 4 : 1
        Rectangle {
            id: particle
            required property int index
            property real phase: 0
            width: effect.falling ? (effect.kind === "rain" ? 1.5 : 2.5) : 26
            height: effect.falling ? (effect.kind === "rain" ? 6 : 2.5) : 2
            radius: width / 2
            x: effect.width * (.12 + index * .24) + (effect.kind === "snow" ? 6 * phase : 0)
            y: effect.height - (effect.falling ? 12 : 4) + (effect.falling ? 10 * phase : 0)
            color: effect.kind === "clear" ? "#f5d399" : effect.kind === "rain" ? "#8ebfe9" : "#d4dde9"
            opacity: Math.sin(Math.PI * phase) * (effect.falling ? .32 : .17)
            SequentialAnimation on phase {
                loops: Animation.Infinite
                running: effect.running && effect.kind !== ""
                PauseAnimation { duration: particle.index * 235 }
                NumberAnimation { from: 0; to: 1; duration: effect.falling ? 1200 : 2800 }
                PauseAnimation { duration: 500 - particle.index * 90 }
                onStopped: particle.phase = 0
            }
        }
    }
}
