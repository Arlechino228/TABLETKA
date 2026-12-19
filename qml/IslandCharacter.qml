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
        if (canBlink && intensity > 0) cheer.restart()
    }

    property double ambientMs: -1
    property real hop: 0
    SequentialAnimation {
        id: cheer
        NumberAnimation { target: face; property: "hop"; from: 0; to: 1; duration: 145; easing.type: Easing.OutQuad }
        NumberAnimation { target: face; property: "hop"; to: -0.28; duration: 160; easing.type: Easing.InQuad }
        NumberAnimation { target: face; property: "hop"; to: 0; duration: 210; easing.type: Easing.OutBack }
    }
    Repeater {
        model: face.hop > 0 ? 2 : 0
        Text {
            required property int index
            x: index ? face.width - 5 : -2
            y: (index ? 5 : 10) - face.hop * 5
            text: face.reaction === "surprised" ? "!" : "✦"
            color: index ? "#ffda81" : "#90ffed"
            font.pixelSize: 9
            opacity: face.hop
            scale: face.hop
            z: 5
        }
    }
    onCanBlinkChanged: {
        if (!canBlink) { cheer.stop(); hop = 0 }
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
           - face.profile.beat[0] * face.beat - face.hop * 2
        scale: (face.width / width) * (1 + face.profile.beat[2] * face.beat + (face.asleep ? -0.10 : 0))
        rotation: face.hop * (face.reaction === "happy" ? 11 : -8) + (idle * face.profile.idle[2] * face.intensity + face.profile.beat[1] * face.beat
                   + (face.reaction !== "" && face.moving ? face.profile.idle[2] : 0)) * (face.asleep ? 0.35 : 1)
        readonly property real idle: !face.visible || !face.moving || face.intensity <= 0 || face.asleep ? 0
            : face.ambientMs < 0 ? previewPose : Math.sin(face.ambientMs * 2 * Math.PI * face.speed / face.profile.idle[0])
        property real previewPose: 0

        Behavior on scale {
            enabled: face.moving && face.visible
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }

        // Settings previews and independent shell characters have no island clock.
        SequentialAnimation on previewPose {
            running: face.ambientMs < 0 && face.visible && face.moving && face.intensity > 0 && !face.asleep
            loops: Animation.Infinite
            NumberAnimation { to: 1; duration: face.profile.idle[0] * .5 / face.speed; easing.type: Easing.InOutSine }
            NumberAnimation { to: -1; duration: face.profile.idle[0] * .5 / face.speed; easing.type: Easing.InOutSine }
            onStopped: rig.previewPose = 0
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
