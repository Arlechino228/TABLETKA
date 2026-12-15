import QtQuick
Item {
    id: cal
    property color ink
    property color muted
    property int offset: 0
    property string selectedDate: ""
    signal picked(string date,int monthOffset)
    function occurs(note,date) {
        if(note.date===date) return true
        if(!note.repeat || date<note.date) return false
        return note.repeat===1 || new Date(date).getUTCDay()===new Date(note.date).getUTCDay()
    }
    property var month: desktop.calendar(offset)
    Connections {
        target: desktop
        function onChanged() { cal.month=Qt.binding(()=>desktop.calendar(cal.offset)) }
    }
    Text {
        y: 5; color: cal.ink; text: month.month
        font.pixelSize: 14; font.weight: Font.DemiBold
        MouseArea { anchors.fill: parent; onClicked: cal.offset=0 }
    }
    Row {
        anchors.right: parent.right; spacing: 2
        PillButton { icon: "left"; quiet: true; height: 26; onClicked: cal.offset-- }
        PillButton { icon: "right"; quiet: true; height: 26; onClicked: cal.offset++ }
    }
    Grid {
        y: 32; width: parent.width; height: parent.height-y; columns: 7
        Repeater {
            model: month.days+month.start>35 ? 49 : 42
            Item {
                required property int index
                width: parent.width/7; height: parent.height/(month.days+month.start>35 ? 7 : 6)
                readonly property int day: index-6-month.start
                readonly property bool validDay: index>=7 && day>0 && day<=month.days
                readonly property string dateKey: validDay ? month.prefix+(day<10?"0":"")+day : ""
                readonly property bool selectedDay: validDay && cal.selectedDate===dateKey
                readonly property bool marked: validDay && reminders.notes.some(n=>cal.occurs(n,dateKey))
                readonly property bool today: day>0 && day===month.today
                Rectangle {
                    anchors.centerIn: parent; width: 22; height: 22; radius: 11
                    visible: parent.today || parent.selectedDay || area.containsMouse
                    color: parent.selectedDay || (parent.today && !cal.selectedDate) ? prefs.accent : area.containsMouse ? Qt.alpha(prefs.accent,.18) : "transparent"
                    border.width: parent.today ? 1 : 0; border.color: prefs.accent
                }
                Text {
                    anchors.centerIn: parent
                    text: index<7 ? ["Mo","Tu","We","Th","Fr","Sa","Su"][index] : day>0 && day<=month.days ? day : ""
                    color: selectedDay || (today && !cal.selectedDate) ? "#141f29" : index<7 ? cal.muted : cal.ink
                    font.pixelSize: index<7 ? 10 : 13; font.bold: today || selectedDay
                }
                Rectangle { visible: marked; width: 4; height: 4; radius: 2; color: prefs.accent; x: parent.width/2+12; y: parent.height/2-9 }
                MouseArea {
                    id: area; objectName: today ? "calendarToday" : ""; anchors.fill: parent; enabled: validDay; hoverEnabled: validDay
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: cal.picked(dateKey,cal.offset)
                }
            }
        }
    }
}
