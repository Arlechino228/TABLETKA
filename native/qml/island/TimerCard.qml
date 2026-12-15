import QtQuick
Column {
    id: timerCard
    property color ink
    property color muted
    readonly property bool active: countdown.duration>0
    spacing: 8
    Text { text: "TIMER"; color: timerCard.muted; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.6 }
    Text {
        text: desktop.stamp(countdown.remaining); color: timerCard.active ? timerCard.ink : timerCard.muted
        font.pixelSize: 40; font.weight: Font.ExtraLight; font.letterSpacing: -1
    }
    Rectangle {
        width: parent.width; height: 3; color: "#304353"; visible: timerCard.active
        Rectangle { height: 3; color: prefs.accent; width: countdown.duration ? parent.width*countdown.remaining/countdown.duration : 0 }
    }
    Text { visible: timerCard.active; color: timerCard.muted; text: countdown.running ? "Ends at "+countdown.end : "Paused"; font.pixelSize: 12 }
    Flow {
        width: parent.width; spacing: 6; topPadding: 4
        Repeater {
            model: timerCard.active ? [] : [5,15,25,60]
            PillButton { width: (timerCard.width-6)/2; label: modelData+" min"; onClicked: countdown.start(modelData) }
        }
        PillButton { visible: timerCard.active; width: 38; icon: countdown.running ? "pause" : "play"; onClicked: countdown.running ? countdown.pause() : countdown.resume() }
        PillButton { visible: timerCard.active; label: "+1 min"; onClicked: countdown.extend() }
        PillButton { visible: timerCard.active; width: 38; icon: "reset"; onClicked: countdown.reset() }
    }
}
