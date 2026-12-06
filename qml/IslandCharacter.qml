import QtQuick
import QtQuick.Shapes
import "characters.js" as C

Item {
    id: face
    required property string style
    property point gaze: Qt.point(0, 0)
    property bool moving: false
    property bool wet: false
    property bool charging: false
    property bool asleep: false
    property bool preview: false
    property real intensity: 1
    property real speed: 1
    property real level: 0
    property real eyeSize: 11
    property real eyeSpacing: 6
    property color eyeColor: "transparent"
    property color bodyColor: "transparent"
    property string reaction: ""
    property bool blinking: false
    property string weatherKind: ""
    implicitWidth: 30
    implicitHeight: implicitWidth * 0.75

    readonly property var profile: C.profiles[style] || C.profiles.robot
    readonly property Item weatherAnchor: rig
    readonly property real beat: visible && moving && !asleep ? Math.round(Math.max(0, level) * 8) / 8 * intensity : 0
    readonly property bool canBlink: visible && moving && !asleep && !preview
    readonly property real openness: asleep ? 0.18 : blinking ? 0.12
        : reaction === "surprised" ? 1.28 : reaction === "happy" ? 0.65 : wet ? 0.88 : 1
    readonly property color ink: eyeColor.a > 0 ? eyeColor : profile.ink

    function react(expression) {
        if (!visible)
            return
        reaction = expression
        reactionTimer.restart()
    }

    onCanBlinkChanged: {
        if (canBlink)
            blinkDelay.restart()
        else {
            blinkDelay.stop()
            blinkHold.stop()
            blinking = false
        }
    }

    Timer {
        id: blinkDelay
        interval: Math.round((2850 + Math.random() * 3100) / face.speed)
        onTriggered: { face.blinking = true; blinkHold.restart() }
    }

    Timer {
        id: blinkHold
        interval: Math.round(105 / face.speed)
        onTriggered: {
            face.blinking = false
            blinkDelay.interval = Math.round((2850 + Math.random() * 3100) / face.speed)
            blinkDelay.restart()
        }
    }

    Timer {
        id: reactionTimer
        interval: 1500
        onTriggered: face.reaction = ""
    }

    Item {
        id: rig
        width: 32
        height: 24
        x: (face.width - width) / 2
        y: (face.height - height) / 2 + idle * (face.asleep ? 0.4 : face.profile.idle[1]) * face.intensity
           - face.profile.beat[0] * face.beat - (face.reaction !== "" && face.moving ? 1.5 : 0)
        scale: (face.width / width) * (1 + face.profile.beat[2] * face.beat + (face.asleep ? -0.10 : 0))
        rotation: (idle * face.profile.idle[2] * face.intensity + face.profile.beat[1] * face.beat
                   + (face.reaction !== "" && face.moving ? face.profile.idle[2] : 0)) * (face.asleep ? 0.35 : 1)
        property real idle: 0

        Behavior on scale {
            enabled: face.moving && face.visible
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }

        SequentialAnimation on idle {
            running: face.visible && face.moving && face.intensity > 0
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: face.profile.idle[0] * (face.asleep ? 1.7 : 0.5) / face.speed; easing.type: Easing.InOutSine }
            NumberAnimation { to: -1; duration: face.profile.idle[0] * (face.asleep ? 1.7 : 0.5) / face.speed; easing.type: Easing.InOutSine }
            onStopped: rig.idle = 0
        }

        Shape {
            objectName: "characterSilhouette"
            anchors.fill: parent
            preferredRendererType: Shape.GeometryRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: face.bodyColor.a > 0 ? face.bodyColor : face.profile.color
                PathSvg { path: face.profile.body }
            }
            ShapePath {
                strokeWidth: -1
                fillColor: face.charging ? Qt.tint(face.profile.detail, "#806be5a0") : face.profile.detail
                PathSvg { path: face.profile.trim }
            }
        }

        Item {
            id: look
            objectName: "characterLook"
            x: face.profile.gaze[0] + (face.asleep ? 0 : face.gaze.x * 0.55)
            y: face.profile.gaze[1] + (face.asleep ? 1 : face.gaze.y * 0.48)
            Behavior on x {
                enabled: face.moving && face.visible
                SmoothedAnimation { velocity: 52 * face.speed }
            }
            Behavior on y {
                enabled: face.moving && face.visible
                SmoothedAnimation { velocity: 44 * face.speed }
            }

            Repeater {
                model: face.profile.lens ? 0 : 2
                Rectangle {
                    required property int index
                    width: 2.45 * face.eyeSize / 11
                    height: 4.1 * face.eyeSize / 11 * face.openness
                    radius: Math.min(width, height) / 2
                    x: (index === 0 ? -1 : 1) * (face.profile.gaze[2] + (face.eyeSpacing - 6) * 0.35) / 2 - width / 2
                    y: -height / 2
                    rotation: face.reaction === "happy" ? (index === 0 ? -15 : 15) : 0
                    color: face.ink
                    antialiasing: true
                    Behavior on height {
                        enabled: face.moving && face.visible
                        NumberAnimation { duration: (face.asleep ? 440 : 95) / face.speed; easing.type: Easing.OutCubic }
                    }
                }
            }

            Rectangle {
                objectName: "characterLens"
                visible: !!face.profile.lens
                width: (face.profile.lens || 0) * face.eyeSize / 11
                height: width * face.openness
                x: -width / 2
                y: -height / 2
                radius: height / 2
                color: "#173548"
                border.color: face.ink
                border.width: Math.min(1, height * 0.2)
                antialiasing: true
                Rectangle {
                    anchors.centerIn: parent
                    visible: parent.height > 3
                    width: parent.width * 0.42
                    height: width
                    radius: width / 2
                    color: face.reaction === "surprised" ? "#d1fbff" : "#62b5db"
                }
                Behavior on height {
                    enabled: face.moving && face.visible
                    NumberAnimation { duration: (face.asleep ? 440 : 105) / face.speed; easing.type: Easing.OutCubic }
                }
            }
        }

        CharacterWeather {
            objectName: "characterOutfit"
            x: face.profile.outfit[0] - width / 2
            y: face.profile.outfit[1] - height / 2
            scale: face.profile.outfit[2]
            kind: face.weatherKind
            visible: kind !== ""
            moving: face.moving && !face.asleep
        }
    }
}
