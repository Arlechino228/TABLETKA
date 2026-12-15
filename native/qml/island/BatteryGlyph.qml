import QtQuick
Item {
    id: glyph
    property int value: chargingService.percent
    property bool charging: chargingService.charging
    property bool warning: value>=0 && value<=15 && !charging
    readonly property color tone: charging ? "#5ee69d" : warning ? "#ff5869" : "#c8dbe8"
    Rectangle {
        width: parent.width-5; height: parent.height; radius: height*.24; color: "transparent"; border.color: glyph.tone
        Rectangle {
            x: 3; y: 3; width: (parent.width-6)*Math.max(0,glyph.value)/100; height: parent.height-6
            radius: parent.radius*.65; color: glyph.tone; clip: true
            Rectangle {
                height: parent.height; width: 5; color: "#8affffff"
                visible: glyph.charging
                NumberAnimation on x {
                    from: -5; to: parent.width; duration: 1300; loops: Animation.Infinite
                    running: glyph.charging && glyph.visible && moving && prefs.chargeMotion
                }
            }
        }
        Image {
            visible: glyph.charging; anchors.centerIn: parent; height: parent.height*.8; width: height
            source: "qrc:/assets/icons/island/bolt.svg"
            SequentialAnimation on scale {
                running: glyph.charging && glyph.visible && moving && prefs.chargeMotion
                loops: Animation.Infinite
                NumberAnimation { to: .78; duration: 420 }
                NumberAnimation { to: 1; duration: 420 }
            }
        }
    }
    Rectangle { width: 3; height: parent.height*.4; radius: 2; color: glyph.tone; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
}
