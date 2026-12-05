import QtQuick

Item {
    id: effect
    property string kind: ""
    property bool running: false
    property bool musicActive: false
    property color musicTint: "#add6e5"
    property var bands: []
    readonly property bool spectrumShowing: musicEdge.showing
    property real edgeRadius: 0

    readonly property real edgeLeft: Math.min(width / 2, edgeRadius + 2)
    readonly property real edgeWidth: Math.max(0, width - 2 * edgeLeft)
    readonly property real edgeY: height
    readonly property bool rain: kind === "rain"
    readonly property bool snow: kind === "snow"
    AudioSpectrumEdge {
        id: musicEdge
        objectName: "musicEdge"
        active: effect.musicActive
        bands: effect.bands
        tint: effect.musicTint
        x: effect.edgeLeft
        y: effect.edgeY - overlap
        width: effect.edgeWidth
    }

    Rectangle {
        visible: effect.running && effect.snow
        x: effect.edgeLeft
        y: effect.edgeY - 0.9
        width: effect.edgeWidth
        height: 2
        radius: 1
        color: "#b3edf5ff"
        Repeater {
            model: parent.visible ? 11 : 0
            Rectangle {
                required property int index
                x: parent.width * (index + 1) / 12 - width / 2
                y: index % 2 === 0 ? -.5 : .25
                width: 5 + index * 13 % 16
                height: 1.4
                radius: 1
                color: "#a6edf5ff"
            }
        }
    }

    Repeater {
        model: effect.running ? effect.rain ? 7 : effect.snow ? 10 : 0 : 0
        Image {
            id: particle
            objectName: "edgeParticle-" + index
            required property int index
            property real phase: 0
            readonly property real airborne: Math.max(0, (phase - .36) / .64)
            readonly property real growth: Math.min(1, phase / .36)
            readonly property real originX: effect.edgeLeft + effect.edgeWidth * (index + 0.6) / (effect.rain ? 7 : 10)
            readonly property real dropDistance: 24 + index * 13 % 21
            source: effect.rain ? "raindrop.svg" : "snowflake.svg"
            sourceSize: Qt.size(20, 20)
            x: originX - width / 2 + (effect.snow ? 4 * Math.sin(airborne * 5 + index) * airborne : 0)
            y: effect.edgeY - .5 + (effect.rain ? dropDistance * airborne * airborne : dropDistance * airborne)
            width: effect.rain ? 2 + 1.5 * growth : 3 + index * 7 % 5
            height: effect.rain ? 1 + 6 * growth - 2 * airborne : width
            opacity: Math.min(1, phase * 7) * (1 - airborne * airborne) * (effect.rain ? .72 : .85)
            rotation: effect.snow ? (index % 2 ? 1 : -1) * airborne * 95 : 0
            SequentialAnimation on phase {
                loops: Animation.Infinite
                running: effect.running
                PauseAnimation { duration: 150 + particle.index * 137 % 1100 }
                NumberAnimation { from: 0; to: 1; duration: effect.rain ? 1330 + particle.index % 3 * 150 : 2600 + particle.index % 3 * 240 }
                PropertyAction { value: 0 }
            }
        }
    }

    Rectangle {
        id: sunlight
        visible: effect.running && effect.kind === "clear"
        x: effect.width / 2 - width / 2
        y: effect.edgeY - 3
        width: Math.min(32, effect.edgeWidth)
        height: 1.5
        radius: .75
        color: "#f5d399"
        opacity: .08
        SequentialAnimation on opacity {
            running: sunlight.visible
            loops: Animation.Infinite
            NumberAnimation { to: .25; duration: 1550; easing.type: Easing.InOutSine }
            NumberAnimation { to: .08; duration: 1550; easing.type: Easing.InOutSine }
        }
    }
}
