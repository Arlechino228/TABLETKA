import QtQuick
Item {
    id: board
    property color ink
    property bool preview: false
    property string selectedDate: Qt.formatDate(new Date(),"yyyy-MM-dd")
    property int selectedMonth: 0
    property bool fromDay: false
    function openDay(date,offset) {
        if(preview) return
        fromDay=true
        selectedDate=date
        selectedMonth=offset
        select(4)
    }
    readonly property color muted: prefs.style===4 ? "#605448" : "#9baab8"
    readonly property int tab: preview ? 0 : root.music ? 1 : root.section
    signal configure()
    function select(index) {
        if(index===6 && board.tab===6) root.controlPanel=0
        root.music=index===1
        root.section=index===1 ? 0 : index
    }
    Navigation {
        x: 18; y: 18; width: 824; height: 38
        current: board.tab; ink: board.ink; muted: board.muted
        onNavigate: index=>board.select(index)
        onConfigure: board.configure()
    }
    Loader {
        id: page
        x: 18; y: 72; width: 824; height: board.height-90
        sourceComponent: [home,player,timerPage,notifications,calendarPage,extra,powerPage,weatherPage,searchPage][board.tab]
        onLoaded: if (moving && !testing && root.reveal===1) fade.restart()
        NumberAnimation { id: fade; target: page; property: "opacity"; from: 0; to: 1; duration: 130 }
    }
    Component {
        id: home
        Row {
            spacing: 26
            Column {
                width: 300; spacing: 16
                MusicCard { width: parent.width; height: 97; ink: board.ink }
                CalendarCard { onPicked: (date,offset)=>board.openDay(date,offset); width: parent.width; height: 192; ink: board.ink; muted: board.muted }
            }
            Column {
                width: 272; spacing: 22
                WeatherCard {
                    width: parent.width; ink: board.ink; muted: board.muted
                    TapHandler { onTapped: board.select(7) }
                }
                Column {
                    spacing: 10
                    Text { text: "UP NEXT"; font.pixelSize: 12; font.weight: Font.DemiBold; font.letterSpacing: 0.6; color: board.muted }
                    Text { text: reminders.nextLabel || "No upcoming reminders"; textFormat: Text.PlainText
                        width: parent.width; maximumLineCount: 2; wrapMode: Text.Wrap; elide: Text.ElideRight
                        font.pixelSize: 13; color: board.muted }
                }
            }
            Column {
                width: 200; spacing: 24
                TimerCard { width: parent.width; ink: board.ink; muted: board.muted }
                Loader {
                    width: parent.width
                    active: prefs.quickShutdown
                    sourceComponent: QuickShutdown {}
                }
            }
        }
    }
    Component { id: player; MusicPlayer { ink: board.ink } }
    Component { id: timerPage; TimerPage {} }
    Component {
        id: weatherPage
        WeatherPage {
            onChangeCity: { root.page=3; board.configure() }
        }
    }
    Component { id: searchPage; SearchPage { onBack: board.select(0) } }
    Component { id: calendarPage; CalendarPage {} }
    Component { id: notifications; NotificationCenter {} }
    Component {
        id: extra
        Column {
            spacing: 8
            PillButton {
                visible: chargingService.percent<0 || !prefs.batteryIcon
                objectName: "powerFallback"; label: "Battery & power"; onClicked: board.select(6)
            }
            Repeater {
                model: ["Appearance","Layout","Behaviour","Widgets","Performance","General","Updates"]
                PillButton { label: modelData; onClicked: { root.page=index; board.configure() } }
            }
        }
    }
    Component {
        id: powerPage
        Item {
            objectName: "batteryPage"
            BatteryPanel { width: 398; height: parent.height-60 }
            QuickPanel { x: 410; width: parent.width-x; height: parent.height-60 }
            PowerActions { anchors.bottom: parent.bottom; width: parent.width; height: 48 }
        }
    }
}

