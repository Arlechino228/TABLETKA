import QtQuick

Item {
    id: face

    required property var settings
    property bool motionEnabled: true
    property real intensity: 1
    property bool awake: true
    property bool curious: false
    property bool charging: false
    property int weatherCode: -1
    property real level: -1
    property point gaze: Qt.point(0, 0)
    property string reaction: ""
    property bool blinking: false

    readonly property real eyeSize: Math.max(6, Math.min(16, settings.eyeSize))
    readonly property real gap: Math.max(3, Math.min(14, settings.spacing))
    readonly property real speed: Math.max(0.5, Math.min(2, settings.speed / 100))
    readonly property bool sleeping: !awake && !!settings.sleep
    readonly property real beat: visible && awake && motionEnabled && settings.music
                                 ? Math.round(Math.max(0, Math.min(1, level)) * 8) / 8 * intensity : 0
    readonly property bool snowy: !!settings.weather && ((weatherCode >= 71 && weatherCode <= 77)
                                                        || weatherCode === 85 || weatherCode === 86)
    readonly property bool wet: !!settings.weather && ((weatherCode >= 51 && weatherCode <= 67)
                                                     || (weatherCode >= 80 && weatherCode <= 82))
    readonly property bool storm: !!settings.weather && weatherCode >= 95 && weatherCode <= 99
    readonly property bool foggy: !!settings.weather && (weatherCode === 45 || weatherCode === 48)
    readonly property string expression: reaction || (sleeping ? "sleepy"
        : curious || snowy || storm ? "curious" : charging ? "happy" : "neutral")

    implicitWidth: eyeSize * 0.96 + gap + 10
    implicitHeight: eyeSize + 10

    function react(expression) {
        reaction = expression
        reactionTimer.restart()
    }

    Timer {
        id: reactionTimer
        interval: 1700
        onTriggered: face.reaction = ""
    }

    function scheduleBlink() {
        blinkDelay.interval = Math.round((2300 + Math.random() * 4400) / speed)
        blinkDelay.restart()
    }

    readonly property bool canBlink: visible && awake && motionEnabled
    onCanBlinkChanged: {
        if (canBlink) {
            scheduleBlink()
        } else {
            blinkDelay.stop()
            blinkHold.stop()
            blinking = false
        }
    }
    Timer {
        id: blinkDelay
        onTriggered: {
            face.blinking = true
            blinkHold.restart()
        }
    }
    Timer {
        id: blinkHold
        interval: Math.round(100 / face.speed)
        onTriggered: {
            face.blinking = false
            face.scheduleBlink()
        }
    }

    Item {
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        anchors.horizontalCenterOffset: face.awake ? face.gaze.x : 0
        anchors.verticalCenterOffset: (face.awake ? face.gaze.y : 0) - 2 * face.beat
        Behavior on anchors.horizontalCenterOffset {
            enabled: face.visible && face.motionEnabled
            SmoothedAnimation { velocity: 56 * face.speed }
        }
        Behavior on anchors.verticalCenterOffset {
            enabled: face.visible && face.motionEnabled
            SmoothedAnimation { velocity: 48 * face.speed }
        }

        Repeater {
            model: 2
            delegate: Rectangle {
                required property int index
                readonly property int side: index === 0 ? -1 : 1
                readonly property string pose: face.expression
                readonly property real openness: face.blinking ? 0.14
                    : pose === "sleepy" ? 0.16 : pose === "surprised" ? 1.24
                    : pose === "happy" ? 0.64 : pose === "curious" ? 1 + side * 0.17
                    : face.wet ? 0.86 : face.foggy ? 0.94 : 1
                anchors.centerIn: parent
                anchors.alignWhenCentered: false
                anchors.horizontalCenterOffset: side * (face.eyeSize * 0.48 + face.gap) / 2
                anchors.verticalCenterOffset: pose === "sleepy" ? 2 : pose === "curious" ? -side : 0
                width: face.eyeSize * (pose === "surprised" ? 0.55 : 0.42)
                height: face.eyeSize * (openness + 0.19 * face.beat)
                radius: Math.min(width, height) / 2
                color: face.settings.color
                rotation: face.blinking ? 0 : pose === "happy" ? side * 18
                          : pose === "curious" ? -8 : face.wet ? 5 : 0
                antialiasing: true

                Behavior on width {
                    enabled: face.visible && face.motionEnabled
                    NumberAnimation { duration: Math.round(160 / face.speed); easing.type: Easing.OutCubic }
                }
                Behavior on height {
                    enabled: face.visible && face.motionEnabled
                    NumberAnimation {
                        duration: Math.round((face.blinking ? 65 : face.sleeping ? 500 : 170) / face.speed)
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on anchors.verticalCenterOffset {
                    enabled: face.visible && face.motionEnabled
                    NumberAnimation { duration: Math.round(170 / face.speed); easing.type: Easing.OutCubic }
                }
                Behavior on rotation {
                    enabled: face.visible && face.motionEnabled
                    NumberAnimation { duration: Math.round(190 / face.speed); easing.type: Easing.OutCubic }
                }
            }
        }
    }
}
