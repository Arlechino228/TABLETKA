import QtQuick

Rectangle {
    property bool animateSurface: true
    property int styleIndex: prefs.style
    readonly property color ink: styleIndex===4 ? "#302921" : styleIndex===5 ? "#65ff98" : "#f0f6fc"
    radius: Math.min(prefs.rounding,height/2,width/2)
    property real tintPower: 0
    readonly property color baseFill: ["#141f29","#f5141f29","#df141f29","#100c21","#fff4da","#021309",prefs.custom][styleIndex]
    color: tintPower>0 ? Qt.tint(baseFill,Qt.alpha(prefs.effectColor,tintPower)) : baseFill
    border.width: prefs.outline ? 1 : 0
    border.color: styleIndex===3 ? "#ff46cd" : styleIndex===5 ? ink : "#8bafc1"
    Rectangle {
        anchors.fill: parent
        anchors.margins: parent.border.width
        radius: parent.radius
        visible: parent.styleIndex===6
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#1cffffff" }
            GradientStop { position: 1; color: styleIndex===1 ? "#283144" : prefs.accent }
        }
        opacity: 0.32
        SequentialAnimation on opacity {
            running: moving && animateSurface && styleIndex===6
            loops: Animation.Infinite
            NumberAnimation { to: 0.85; duration: 1800 }
            NumberAnimation { to: 0.32; duration: 1800 }
        }
    }
}




