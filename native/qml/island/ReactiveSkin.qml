import QtQuick
import Tabletka
Item {
    id: effect
    property color fill
    property color line
    property real corner
    readonly property var levels: life.spectrum
    readonly property real power: Math.min(1,life.level*prefs.intensity)
    required property bool wave
    readonly property color tint: prefs.effectColor
    ElasticEdge {
        anchors.fill: parent
        visible: effect.wave
        frame: visible ? [effect.fill,prefs.outline ? Qt.tint(effect.line,Qt.alpha(effect.tint,effect.power)) : Qt.rgba(0,0,0,0),
                          effect.levels,prefs.amplitude*prefs.intensity,life.level,effect.corner,0,prefs.style===6 ? prefs.accent : Qt.rgba(0,0,0,0),prefs.effect===1] : []
    }
    Repeater {
        model: prefs.effect===6 ? 24 : 0
        Rectangle {
            readonly property real spacing: (effect.width-2*effect.corner)/24
            width: Math.max(1,spacing-2); height: Math.min(effect.height*.23,(effect.levels[index] || 0)*prefs.intensity*prefs.amplitude)
            x: effect.corner+index*spacing; y: effect.height-height-1
            radius: 2; color: effect.tint
        }
    }
}
