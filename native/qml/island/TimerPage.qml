import QtQuick
Item {
    id: timerPage
    property int minutes: 25
    readonly property bool active: countdown.duration>0
    readonly property int remaining: active ? countdown.remaining : minutes*60
    function adjust(value) { minutes=Math.min(1440,Math.max(1,Math.round(value))) }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        Text { id: digits; text: Math.floor(timerPage.remaining/60); color: board.ink; font.pixelSize: 82; font.weight: Font.ExtraLight }
        Text { anchors.baseline: digits.baseline; text: ":"+String(timerPage.remaining%60).padStart(2,"0"); color: board.muted; font.pixelSize: 40; font.weight: Font.Light }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter; y: 112; color: board.muted
        text: !timerPage.active ? "Drag the tape or scroll to set" : countdown.phase+"   "+(countdown.running ? "Ends at "+countdown.end : "Paused")
    }
    Item {
        x: 92; y: 148; width: 640; height: 66; clip: true
        Repeater {
            model: 11
            Item {
                readonly property int mark: Math.floor(timerPage.remaining/60)+index-5
                visible: index>0 && index<10 && mark>=0 && mark<=1440; x: index*64
                opacity: 1-Math.abs(index-5)*0.18
                Rectangle { width: 2; height: index===5 ? 30 : 23; color: index===5 ? prefs.accent : board.muted }
                Repeater {
                    model: 3
                    Rectangle { x: 16*(index+1); width: 1; height: 12; color: board.muted; opacity: 0.4 }
                }
                Text { x: -width/2; y: 35; text: parent.mark; font.pixelSize: 12; color: board.ink }
            }
        }
        MouseArea {
            anchors.fill: parent; enabled: !timerPage.active; cursorShape: Qt.SizeHorCursor
            property real origin
            onPressed: mouse=>origin=timerPage.minutes+mouse.x/64
            onPositionChanged: mouse=> { if (pressed) timerPage.adjust(origin-mouse.x/64) }
            onWheel: wheel=>timerPage.adjust(timerPage.minutes+Math.sign(wheel.angleDelta.y))
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter; y: 230; spacing: 7
        Repeater {
            model: timerPage.active ? [] : [1,3,5,10,15,25,45,60]
            PillButton { label: modelData+(modelData===60 ? " min" : ""); selected: timerPage.minutes===modelData; onClicked: timerPage.minutes=modelData }
        }
        PillButton { label: !timerPage.active ? "Start" : countdown.running ? "Pause" : "Resume"; primary: true; width: 78; height: 38; onClicked: !timerPage.active ? countdown.start(timerPage.minutes) : countdown.running ? countdown.pause() : countdown.resume() }
        PillButton { visible: !timerPage.active; label: "Pomodoro"; onClicked: countdown.pomodoroStart() }
        PillButton { visible: timerPage.active; label: "+1 min"; onClicked: countdown.extend() }
        PillButton { visible: timerPage.active; label: "Reset"; onClicked: countdown.reset() }
    }
}
