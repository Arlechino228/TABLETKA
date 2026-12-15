import QtQuick
import Tabletka
Item {
    id: effect
    property color fill
    property color line
    property real corner
    readonly property var levels: reactive.bands
    readonly property real power: Math.min(1,reactive.level*prefs.intensity)
    readonly property bool wave: prefs.effect===0 || prefs.effect===3
    readonly property color tint: prefs.effectColor
    ElasticEdge {
        anchors.fill: parent
        visible: effect.wave
        frame: visible ? [effect.fill,Qt.tint(effect.line,Qt.alpha(effect.tint,effect.power)),
                          effect.levels,prefs.amplitude*prefs.intensity,reactive.level,effect.corner,0,"transparent"] : []
    }
    Repeater {
        model: prefs.effect===1 ? 24 : 0
        Rectangle {
            readonly property real spacing: (effect.width-2*effect.corner)/24
            width: Math.max(1,spacing-2); height: Math.min(effect.height*.23,(effect.levels[index] || 0)*prefs.intensity*prefs.amplitude)
            x: effect.corner+index*spacing; y: effect.height-height-1
            radius: 2; color: effect.tint
        }
    }
    Repeater {
        model: prefs.effect===4 ? 4 : prefs.effect===2 ? 1 : 0
        Rectangle {
            anchors.fill: parent; anchors.margins: index*1.5
            radius: Math.max(0,effect.corner-index*1.5)
            color: prefs.effect===2 ? Qt.alpha(effect.tint,effect.power*.18) : "transparent"
            border.width: 1; border.color: Qt.alpha(effect.tint,effect.power/(index+1))
        }
    }
}
