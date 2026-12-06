import QtQuick
import QtQuick.Shapes

Item {
    id: effect
    property string kind: ""
    property bool running: false
    property bool musicActive: false
    property color musicTint: "#add6e5"
    property var bands: []
    property real edgeRadius: 0
    property var tuning: null
    readonly property real snowScale: Math.max(4, Math.min(11, tuning?.snowSize ?? 7)) / 7
    readonly property int snowCount: Math.max(2, Math.min(15, Math.round((tuning?.snowDensity ?? 100) / 10)))
    readonly property real snowSpeed: Math.max(30, Math.min(200, tuning?.snowSpeed ?? 100)) / 100
    readonly property real rainSize: Math.max(4, Math.min(11, tuning?.rainSize ?? 7))
    readonly property real rainFrequency: Math.max(20, Math.min(180, tuning?.rainFrequency ?? 100)) / 100
    readonly property real thickness: Math.max(1, Math.min(7, tuning?.edgeThickness ?? 3))

    readonly property real edgeLeft: Math.min(width / 2, edgeRadius + 2)
    readonly property real edgeWidth: Math.max(0, width - 2 * edgeLeft)
    readonly property real edgeY: height

    AudioSpectrumEdge {
        id: musicEdge
        objectName: "musicEdge"
        active: effect.musicActive
        bands: effect.bands
        tint: effect.musicTint
        strength: Math.max(0, Math.min(200, effect.tuning?.spectrumIntensity ?? 100)) / 100
        barHeight: Math.max(6, Math.min(35, effect.tuning?.spectrumHeight ?? 19))
        thickness: effect.thickness
        x: effect.edgeLeft
        y: effect.edgeY - overlap
        width: effect.edgeWidth
    }

    Item {
        id: precipitation
        objectName: "edgePrecipitation"
        x: effect.edgeLeft
        y: effect.edgeY
        width: effect.edgeWidth
        visible: effect.kind !== "" && opacity > 0 && width > 0
        opacity: effect.running ? 1 : 0
        Behavior on opacity {
            enabled: effect.kind !== ""
            NumberAnimation { duration: 160; easing.type: Easing.InOutSine }
        }

        Shape {
            objectName: "snowbank"
            visible: precipitation.visible && effect.kind === "snow"
            preferredRendererType: Shape.CurveRenderer
            width: 240
            height: 6
            y: -4 * effect.thickness / 3
            transform: Scale { xScale: precipitation.width / 240; yScale: effect.thickness / 3 }
            ShapePath {
                strokeWidth: -1
                fillColor: "#e5f1faff"
                startX: 0; startY: 4
                PathCubic { x: 41; y: 1; control1X: 13; control1Y: 3; control2X: 21; control2Y: 0 }
                PathCubic { x: 80; y: 2.7; control1X: 57; control1Y: 2; control2X: 62; control2Y: 4 }
                PathCubic { x: 134; y: 1.4; control1X: 107; control1Y: 1; control2X: 109; control2Y: 0.3 }
                PathCubic { x: 171; y: 2.4; control1X: 146; control1Y: 2; control2X: 158; control2Y: 3.6 }
                PathCubic { x: 210; y: 0.9; control1X: 188; control1Y: 0.5; control2X: 198; control2Y: 0.1 }
                PathCubic { x: 240; y: 4; control1X: 226; control1Y: 1.5; control2X: 231; control2Y: 3 }
                PathCubic { x: 123; y: 5.2; control1X: 225; control1Y: 6.4; control2X: 162; control2Y: 3.5 }
                PathCubic { x: 0; y: 4; control1X: 82; control1Y: 6.6; control2X: 30; control2Y: 4.5 }
            }
        }

        // Keep both sets of sprites ready. Only the set for the current weather animates.
        Repeater {
            model: 22
            Item {
                id: spawn
                required property int index
                readonly property bool snow: index < 15
                readonly property int slot: snow ? index : index - 15
                readonly property int formationTime: snow ? 260 : 260 + slot % 3 * 110
                readonly property int fallTime: snow ? Math.round((2900 + slot % 4 * 240) / effect.snowSpeed) : 570 + slot % 3 * 100
                readonly property real drift: (slot % 2 ? 1 : -1) * (4 + slot % 5)
                readonly property real distance: 25 + slot * 13 % 19
                readonly property real alpha: snow ? 0.9 : 0.8
                x: precipitation.width * (slot + 0.5) / (snow ? effect.snowCount : 7)
                visible: precipitation.visible && effect.kind === (snow ? "snow" : "rain") && (!snow || slot < effect.snowCount)

                Image {
                    id: particle
                    objectName: (spawn.snow ? "snowParticle-" : "rainParticle-") + spawn.slot
                    source: spawn.snow ? "snowflake.svg" : "raindrop.svg"
                    sourceSize: Qt.size(20, 20)
                    width: spawn.snow ? (4 + spawn.slot * 7 % 6) * effect.snowScale : effect.rainSize * 3.4 / 7
                    height: spawn.snow ? width : effect.rainSize
                    transformOrigin: spawn.snow ? Item.Center : Item.Top
                    opacity: 0
                    readonly property real startX: -width / 2
                    readonly property real startY: spawn.snow ? -height / 2 : -1

                    SequentialAnimation {
                        running: spawn.visible
                        loops: Animation.Infinite
                        onStopped: particle.opacity = 0

                        PauseAnimation { duration: Math.round((90 + spawn.slot * 227 % 1400) / (spawn.snow ? 1 : effect.rainFrequency)) }
                        PropertyAction { target: particle; property: "x"; value: particle.startX }
                        PropertyAction { target: particle; property: "y"; value: particle.startY }
                        PropertyAction { target: particle; property: "rotation"; value: 0 }
                        ParallelAnimation {
                            ScaleAnimator { target: particle; from: 0.15; to: 1; duration: spawn.formationTime; easing.type: Easing.OutQuad }
                            OpacityAnimator { target: particle; from: 0; to: spawn.alpha; duration: spawn.formationTime }
                        }
                        ParallelAnimation {
                            YAnimator {
                                target: particle
                                from: particle.startY
                                to: spawn.distance
                                duration: spawn.fallTime
                                easing.type: spawn.snow ? Easing.Linear : Easing.InQuad
                            }
                            SequentialAnimation {
                                XAnimator {
                                    target: particle
                                    from: particle.startX
                                    to: particle.startX + (spawn.snow ? spawn.drift : 0)
                                    duration: spawn.fallTime / 2
                                    easing.type: Easing.InOutSine
                                }
                                XAnimator {
                                    target: particle
                                    from: particle.startX + (spawn.snow ? spawn.drift : 0)
                                    to: particle.startX - (spawn.snow ? spawn.drift / 2 : 0)
                                    duration: spawn.fallTime - Math.floor(spawn.fallTime / 2)
                                    easing.type: Easing.InOutSine
                                }
                            }
                            RotationAnimator {
                                target: particle
                                from: 0
                                to: spawn.snow ? spawn.drift * 3 : 0
                                duration: spawn.fallTime
                            }
                            OpacityAnimator {
                                target: particle
                                from: spawn.alpha
                                to: 0
                                duration: spawn.fallTime
                                easing.type: Easing.InQuad
                            }
                        }
                    }
                }
            }
        }
    }
}
