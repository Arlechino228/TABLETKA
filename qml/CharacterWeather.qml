import QtQuick
import QtQuick.Shapes

Item {
    id: accessory
    required property string kind
    property bool moving: true
    width: 28
    height: 22

    Shape {
        id: umbrella
        visible: accessory.kind === "rain"
        y: -4
        width: 28
        height: 18
        transformOrigin: Item.Bottom
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: "#bfe5fd"
            strokeWidth: 1
            startX: 22; startY: 7
            PathLine { x: 22; y: 15 }
            PathQuad { x: 25.5; y: 15; controlX: 24; controlY: 18 }
        }
        ShapePath {
            fillColor: "#368bd5"
            strokeWidth: -1
            startX: 1; startY: 9
            PathCubic { x: 27; y: 9; control1X: 5; control1Y: -2; control2X: 23; control2Y: -2 }
            PathQuad { x: 18; y: 9; controlX: 23; controlY: 6 }
            PathQuad { x: 10; y: 9; controlX: 14; controlY: 6 }
            PathQuad { x: 1; y: 9; controlX: 6; controlY: 6 }
        }
        ShapePath {
            fillColor: "#65b8f3"
            strokeWidth: -1
            startX: 10; startY: 9
            PathQuad { x: 14; y: 0.75; controlX: 10; controlY: 3 }
            PathQuad { x: 18; y: 9; controlX: 18; controlY: 3 }
            PathQuad { x: 10; y: 9; controlX: 14; controlY: 6 }
        }

        SequentialAnimation {
            running: umbrella.visible && accessory.moving
            loops: Animation.Infinite
            RotationAnimator { target: umbrella; from: -4; to: 4; duration: 1250; easing.type: Easing.InOutSine }
            RotationAnimator { target: umbrella; from: 4; to: -4; duration: 1250; easing.type: Easing.InOutSine }
            onStopped: umbrella.rotation = 0
        }
    }

    Item {
        anchors.fill: parent
        visible: accessory.kind === "snow"
        Shape {
            x: 4
            y: -3
            width: 20
            height: 11
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "#ce343f"
                strokeWidth: -1
                startX: 1; startY: 9
                PathCubic { x: 8; y: 2; control1X: 2; control1Y: 5; control2X: 4; control2Y: 2 }
                PathQuad { x: 16; y: 1; controlX: 12; controlY: 0 }
                PathQuad { x: 19; y: 9; controlX: 16; controlY: 5 }
                PathLine { x: 1; y: 9 }
            }
        }
        Rectangle { x: 18; y: -4; width: 4.5; height: 4.5; radius: width / 2; color: "#fff8f8" }
        Rectangle { x: 4; y: 5; width: 20; height: 3; radius: 1.5; color: "#fff8f8" }
        Rectangle {
            x: 5; y: 17; width: 18; height: 3.5; radius: 1.5
            color: "#ce343f"
            Rectangle { x: 3; width: 2; height: parent.height; color: "#fff8f8" }
            Rectangle { x: 9; width: 2; height: parent.height; color: "#fff8f8" }
        }
        Rectangle {
            id: scarfTail
            x: 19; y: 18; width: 4; height: 8; radius: 1
            color: "#ce343f"
            transformOrigin: Item.Top
            rotation: -12
            Rectangle { y: 4; width: parent.width; height: 1.5; color: "#fff8f8" }
            SequentialAnimation {
                running: scarfTail.visible && accessory.moving
                loops: Animation.Infinite
                RotationAnimator { target: scarfTail; from: -10; to: -22; duration: 720; easing.type: Easing.InOutSine }
                RotationAnimator { target: scarfTail; from: -22; to: -10; duration: 720; easing.type: Easing.InOutSine }
                onStopped: scarfTail.rotation = -12
            }
        }
    }
}
