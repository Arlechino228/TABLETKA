import QtQuick
import QtQuick.Shapes

Item {
    id: accessory
    required property string kind
    width: 28
    height: 22

    Shape {
        id: umbrella
        visible: accessory.kind === "rain"
        y: -2
        width: 28
        height: 16
        transformOrigin: Item.Bottom
        ShapePath {
            fillColor: "#69cde1"
            strokeWidth: -1
            startX: 2; startY: 7
            PathQuad { x: 26; y: 7; controlX: 14; controlY: -5 }
            PathQuad { x: 18; y: 7; controlX: 22; controlY: 4 }
            PathQuad { x: 10; y: 7; controlX: 14; controlY: 4 }
            PathQuad { x: 2; y: 7; controlX: 6; controlY: 4 }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: "#c5e0e9"
            strokeWidth: 1
            startX: 14; startY: 6
            PathLine { x: 14; y: 11 }
        }
        SequentialAnimation on rotation {
            running: umbrella.visible
            loops: Animation.Infinite
            NumberAnimation { to: -8; duration: 1050; easing.type: Easing.InOutSine }
            NumberAnimation { to: 8; duration: 1050; easing.type: Easing.InOutSine }
        }
    }

    Item {
        anchors.fill: parent
        visible: accessory.kind === "snow"
        Rectangle { x: 5; y: -2; width: 18; height: 8; radius: 4; color: "#bd4149" }
        Rectangle { x: 4; y: 4; width: 20; height: 2; radius: 1; color: "#f4e2e4" }
        Rectangle { x: 15; y: -4; width: 4; height: 4; radius: 2; color: "#f4e2e4" }
        Rectangle { x: 6; y: 17; width: 17; height: 2.5; radius: 1; color: "#c84a51" }
        Rectangle {
            id: scarfTail
            x: 19; y: 18; width: 4; height: 7; radius: 1
            color: "#c84a51"
            transformOrigin: Item.Top
            Rectangle { width: parent.width; height: 1.5; y: 4; color: "#f4e2e4" }
            SequentialAnimation on rotation {
                running: scarfTail.visible
                loops: Animation.Infinite
                NumberAnimation { to: -28; duration: 650; easing.type: Easing.InOutSine }
                NumberAnimation { to: -8; duration: 720; easing.type: Easing.InOutSine }
            }
        }
    }
}
