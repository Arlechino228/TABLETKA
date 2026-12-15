import QtQuick
Window {
    id: drops
    objectName: "precipitation"
    transientParent: root
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus | Qt.NoDropShadowWindowHint
    color: "transparent"
    width: root.width+24; height: 94
    x: root.x-12; y: root.y+root.height-12
    readonly property bool snowing: climate.snow && prefs.snow
    readonly property bool wet: climate.rain && prefs.rain
    property real fade: snowing || wet ? 1 : 0
    Behavior on fade { NumberAnimation { duration: 450 } }
    visible: root.effects && fade>.001
    property real time: 0
    property bool flakes: false
    property int rate: 1
    function sync() {
        if(snowing || wet) { flakes=snowing; rate=snowing ? 1 : Math.max(1,climate.strength) }
    }
    onSnowingChanged: sync()
    onWetChanged: sync()
    Connections { target: climate; function onStrengthChanged(){ drops.sync() } }
    Component.onCompleted: sync()
    Connections {
        target: desktop
        enabled: drops.visible
        function onPulse() { drops.time+=root.ambientMs*.001*prefs.fall*prefs.speed }
    }
    Repeater {
        model: root.visible ? prefs.particleLimit : 0
        Rectangle {
            required property int index
            visible: index<Math.round((drops.flakes ? 20 : 6*drops.rate)*prefs.density)
            readonly property real t: (drops.time*(drops.flakes ? .37:1.55+drops.rate*.32)*(1+(index%5)*.11)+index*.618)%1
            x: 30+((index*.38197+.05)%1)*(drops.width-60)+(drops.flakes ? 6*Math.sin(index+t*5) : -t*4)
            y: 7+79*t
            width: drops.flakes ? 2+index%3 : 1.4
            height: drops.flakes ? width : 5+drops.rate
            radius: width/2; rotation: drops.flakes ? 0 : 6
            color: drops.flakes ? "#edfaff" : "#7bcaff"
            opacity: drops.fade*Math.min(t*9,1,(1-t)*3)*.84
        }
    }
    Text {
        visible: climate.storm; x: drops.width*.74; y: 9
        text: "⚡"; color: "#bcddff"; opacity: visible ? Math.max(0,.42-Math.abs(drops.time%6-3)*2) : 0
    }
}
