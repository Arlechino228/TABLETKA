import QtQuick
Item {
    id: agenda
    property string date: board.selectedDate
    property var entries: reminders.notes.filter(n=>grid.occurs(n,agenda.date))
    property bool editing: false
    property bool timed: false
    property int repeatMode: 0
    property string noteId: ""
    property string originalDate: ""
    property string error: ""
    property bool confirming: false
    readonly property string title: Qt.formatDate(new Date(date+"T12:00:00"),"ddd, d MMM yyyy")
    function edit(entry) {
        noteId=entry ? entry.id : ""
        originalDate=entry ? entry.date : date
        timed=!!(entry && entry.next)
        repeatMode=entry ? entry.repeat : 0
        note.text=entry ? entry.text : ""
        clock.text=entry && entry.time ? entry.time : "09:00"
        error=""; confirming=false; editing=true
        root.requestActivate()
        note.forceActiveFocus()
        note.cursorPosition=note.length
    }
    function save() {
        error=reminders.save(noteId,originalDate,note.text,timed ? clock.text : "",timed ? repeatMode : 0)
        if(!error) editing=false
    }
    Component.onCompleted: {
        if(board.fromDay && !entries.length)edit(null)
        board.fromDay=false
    }
    onEditingChanged: root.calendarEditing=editing
    Component.onDestruction: root.calendarEditing=false
    CalendarCard {
        id: grid; width: 414; height: parent.height-10; y: 5
        ink: board.ink; muted: board.muted; selectedDate: agenda.date
        offset: board.selectedMonth
        onOffsetChanged: {
            if(month.prefix && !agenda.date.startsWith(month.prefix)){
                board.selectedDate=month.prefix+(month.today ? (month.today<10?"0":"")+month.today : "01")
            }
        }
        enabled: !agenda.editing; opacity: enabled ? 1 : .65
        onPicked: (key,monthOffset)=>{
            board.selectedMonth=monthOffset
            board.selectedDate=key
            if(!agenda.entries.length)agenda.edit(null)
        }
    }
    Rectangle {
        x: 438; width: parent.width-x; height: parent.height; radius: 16; color: "#243340"
        Text { x: 16; y: 16; text: agenda.title; color: "#f0f6fc"; font.pixelSize: 16; font.weight: Font.DemiBold }
        PillButton { anchors.right: parent.right; anchors.rightMargin: 14; y: 10
            visible: !agenda.editing; primary: true; label: "+ Note"; objectName: "addNote"
            onClicked: agenda.edit(null) }
        Item {
            visible: !agenda.editing; anchors.fill: parent; anchors.topMargin: 52
            Column {
                visible: !agenda.entries.length; anchors.centerIn: parent; spacing: 10
                Image { anchors.horizontalCenter: parent.horizontalCenter; width: 25; height: 25; opacity: .7; source: "qrc:/assets/icons/island/calendar.svg" }
                Text { text: "No notes for this day"; color: "#b1c2d1"; font.pixelSize: 13 }
            }
            ListView {
                anchors.fill: parent; anchors.margins: 12; anchors.topMargin: 0; clip: true
                model: agenda.entries; spacing: 6
                delegate: Rectangle {
                    required property var modelData
                    objectName: "savedNote"; width: ListView.view.width; height: 66; radius: 10; color: hit.containsMouse ? "#3d5365" : "#304557"
                    Text { x: 12; y: 8; color: "#a9d8fa"; font.pixelSize: 11
                        text: modelData.time ? modelData.time+"   ·   "+(modelData.next ? ["Once","Daily","Weekly"][modelData.repeat] : "Completed") : "Note" }
                    Text { x: 12; y: 25; width: parent.width-24; text: modelData.text; textFormat: Text.PlainText
                        wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; color: "white"; font.pixelSize: 13 }
                    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: agenda.edit(modelData) }
                }
            }
        }
        Item {
            visible: agenda.editing; anchors.fill: parent
            Rectangle {
                x: 14; y: 48; width: parent.width-28; height: 86; radius: 10; color: "#172633"
                border.color: note.activeFocus ? prefs.accent : "#40596d"
                Flickable {
                    id: scrollNote; anchors.fill: parent; anchors.margins: 10; clip: true
                    contentHeight: note.height; contentWidth: width
                    TextEdit {
                        id: note; objectName: "noteText"; width: scrollNote.width; height: Math.max(scrollNote.height,contentHeight)
                        color: "white"; font.pixelSize: 14; wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText
                        selectByMouse: true
                        Text { visible: !note.text; color: "#9baab8"; text: "Write a note…" }
                        onCursorRectangleChanged: {
                            if(cursorRectangle.y<scrollNote.contentY)scrollNote.contentY=cursorRectangle.y
                            else if(cursorRectangle.y+cursorRectangle.height>scrollNote.contentY+scrollNote.height)
                                scrollNote.contentY=cursorRectangle.y+cursorRectangle.height-scrollNote.height
                        }
                        Keys.onEscapePressed: agenda.editing=false
                        Keys.onPressed: event=>{
                            if(event.key===Qt.Key_Return && event.modifiers & Qt.ControlModifier){event.accepted=true;agenda.save()}
                        }
                    }
                }
            }
            Row {
                x: 14; y: 146; spacing: 10
                PillButton { objectName: "alarmSwitch"; label: agenda.timed ? "Alarm on" : "Alarm off"; primary: agenda.timed
                    onClicked: {agenda.timed=!agenda.timed;agenda.error="";if(agenda.timed){clock.forceActiveFocus();clock.selectAll()}} }
                Rectangle {
                    visible: agenda.timed; width: 76; height: 30; radius: 8; color: "#172633"
                    border.color: clock.activeFocus ? prefs.accent : "#40596d"
                    TextInput {
                        id: clock; objectName: "noteTime"; anchors.centerIn: parent; color: "white"
                        inputMask: "99:99;_"; font.pixelSize: 15; selectByMouse: true
                        onAccepted: agenda.save()
                    }
                }
                Text { visible: agenda.timed; text: "Local time · 24 h"; color: "#b1c2d1"; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 11 }
            }
            Row {
                visible: agenda.timed; x: 14; y: 184; spacing: 4
                Repeater {
                    model: ["Once","Daily","Weekly"]
                    PillButton { objectName: "frequency"+index; label: modelData; selected: index===agenda.repeatMode; onClicked: agenda.repeatMode=index }
                }
            }
            Text {
                x: 16; y: 221; width: parent.width-32; wrapMode: Text.Wrap; font.pixelSize: 11
                color: agenda.error ? "#ffb5ab" : "#b1c2d1"
                text: agenda.error || (note.length>300 ? "Limit: 300 characters" : agenda.originalDate!==agenda.date ?
                    "Changes affect the series starting "+agenda.originalDate : agenda.timed ? "Keep TABLETKA running for alerts." : "")
            }
            PillButton {
                x: 14; y: 258; visible: !!agenda.noteId; label: agenda.confirming ? "Confirm delete" : "Delete"
                onClicked: {if(!agenda.confirming)agenda.confirming=true;else{reminders.remove(agenda.noteId);agenda.editing=false}}
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 14; y: 258; spacing: 6
                PillButton { label: "Cancel"; onClicked: agenda.editing=false }
                PillButton { label: "Save"; objectName: "saveNote"; primary: true; enabled: !!note.text.trim() && note.length<=300; onClicked: agenda.save() }
            }
        }
    }
}
