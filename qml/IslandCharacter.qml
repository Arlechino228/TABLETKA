import QtQuick

Item {
    id: face
    required property string style
    property point gaze: Qt.point(0, 0)
    property bool moving: false
    property bool wet: false
    property bool charging: false
    property real intensity: 1
    property real speed: 1
    implicitWidth: 30
    implicitHeight: 22

    Item {
        visible: face.style === "flower"
        anchors.centerIn: parent
        width: 26
        height: 19
        Repeater {
            model: 2
            Item {
                id: bloom
                required property int index
                x: index * 13 + 1
                y: index * 2 + face.gaze.y * 0.35
                width: 12
                height: 16
                transform: Rotation {
                    origin.x: 6
                    origin.y: 16
                    angle: face.gaze.x * 2.8
                    Behavior on angle {
                        enabled: face.moving && bloom.visible
                        SmoothedAnimation { velocity: 62 }
                    }
                }
                Behavior on y {
                    enabled: face.moving && visible
                    SmoothedAnimation { velocity: 35 }
                }
                transformOrigin: Item.Bottom
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 7; width: 1.5; height: 9; radius: 1; color: "#97baaa" }
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        x: 4; y: 0; width: 4; height: 5; radius: 2
                        color: face.wet ? "#afd0ef" : "#dfc3dd"
                        transform: Rotation { origin.x: 2; origin.y: 5; angle: index * 72 }
                    }
                }
                Rectangle { x: 4; y: 3; width: 4; height: 4; radius: 2; color: "#f6e1a3" }
                SequentialAnimation on rotation {
                    running: face.moving && bloom.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: (bloom.index === 0 ? 8 : -8) * face.intensity; duration: 950 / face.speed; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 950 / face.speed; easing.type: Easing.InOutSine }
                    onStopped: bloom.rotation = 0
                }
            }
        }
    }

    Rectangle {
        id: robot
        visible: face.style === "robot"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2
        width: 20; height: 13; radius: 4
        color: face.charging ? "#8de3aa" : "#c5d3e2"
        Rectangle {
            id: antenna
            x: 9; y: -5; width: 2; height: 7; radius: 1
            color: robot.color
            transformOrigin: Item.Bottom
            Rectangle { x: -1; y: -1; width: 4; height: 4; radius: 2; color: robot.color }
            SequentialAnimation on rotation {
                running: face.moving && robot.visible
                loops: Animation.Infinite
                PauseAnimation { duration: 1600 / face.speed }
                NumberAnimation { to: 18 * face.intensity; duration: 130 }
                NumberAnimation { to: -12 * face.intensity; duration: 150 }
                NumberAnimation { to: 0; duration: 180 }
                onStopped: antenna.rotation = 0
            }
        }
        Row {
            id: visor
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: face.gaze.x * 0.65
            anchors.verticalCenterOffset: face.gaze.y * 0.45
            Behavior on anchors.horizontalCenterOffset { enabled: face.moving && robot.visible; SmoothedAnimation { velocity: 52 } }
            Behavior on anchors.verticalCenterOffset { enabled: face.moving && robot.visible; SmoothedAnimation { velocity: 52 } }
            spacing: 5
            Repeater { model: 2; Rectangle { width: 3; height: 4; radius: 1.5; color: "#18232e" } }
            SequentialAnimation on scale {
                running: face.moving && robot.visible
                loops: Animation.Infinite
                PauseAnimation { duration: 2800 / face.speed }
                NumberAnimation { to: 0.35; duration: 80 }
                NumberAnimation { to: 1; duration: 110 }
                onStopped: visor.scale = 1
            }
        }
    }

    Rectangle {
        id: cat
        rotation: face.gaze.x * 2
        Behavior on rotation { enabled: face.moving && cat.visible; SmoothedAnimation { velocity: 55 } }
        visible: face.style === "cat"
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 2 + face.gaze.y * 0.6
        Behavior on anchors.verticalCenterOffset { enabled: face.moving && cat.visible; SmoothedAnimation { velocity: 35 } }
        width: 20; height: 12; radius: 5
        color: "#e6cfb2"
        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: index === 0 ? 1 : 13; y: -3
                width: 6; height: 6; radius: 1
                rotation: 45
                color: cat.color
            }
        }
        Row {
            id: catEyes
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: face.gaze.x * .58
            anchors.verticalCenterOffset: face.gaze.y * .32
            Behavior on anchors.horizontalCenterOffset { enabled: face.moving && cat.visible; SmoothedAnimation { velocity: 50 } }
            Behavior on anchors.verticalCenterOffset { enabled: face.moving && cat.visible; SmoothedAnimation { velocity: 50 } }
            spacing: 5
            Repeater { model: 2; Rectangle { width: 3; height: 2; radius: 1; color: "#3d302a" } }
            SequentialAnimation on scale {
                running: face.moving && cat.visible
                loops: Animation.Infinite
                PauseAnimation { duration: 3600 / face.speed }
                NumberAnimation { to: .35; duration: 75 }
                NumberAnimation { to: 1; duration: 115 }
                onStopped: catEyes.scale = 1
            }
        }
        SequentialAnimation on scale {
            running: face.moving && cat.visible
            loops: Animation.Infinite
            NumberAnimation { to: 1 + .10 * face.intensity; duration: 780 / face.speed; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 1100 / face.speed; easing.type: Easing.InOutSine }
            onStopped: cat.scale = 1
        }
    }
}
