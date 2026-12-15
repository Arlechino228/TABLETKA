import QtQuick
Item {
    id: weatherPage
    signal changeCity()
    signal home()
    readonly property var w: prefs.weather ? forecast.data : ({})
    readonly property color ink: "#f0f6fc"
    readonly property color dim: "#b1c2d1"
    PillButton { id: back; label: "Home"; onClicked: weatherPage.home() }
    Text { x: back.width+10; y: 1; width: 430; elide: Text.ElideRight; text: forecast.location || "Weather"; color: board.ink; font.pixelSize: 20 }
    Row {
        anchors.right: parent.right; spacing: 6
        PillButton { objectName: "changeCity"; label: "Change city"; onClicked: weatherPage.changeCity() }
        PillButton { label: forecast.busy ? "Updating…" : "Refresh"; enabled: prefs.weather && !!forecast.location && !forecast.busy; onClicked: forecast.refresh() }
    }
    Column {
        visible: !w.temp; anchors.centerIn: parent; spacing: 15
        WeatherIcon { width: 52; height: 52; anchors.horizontalCenter: parent.horizontalCenter }
        Text { text: "Local weather"; font.pixelSize: 22; color: board.ink; anchors.horizontalCenter: parent.horizontalCenter }
        Text { text: prefs.weather ? !forecast.location ? "Use Windows location or search for a city in Weather settings." : forecast.status || "Choose a location" : "Weather is disabled"; width: 510; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: board.ink }
        PillButton { anchors.horizontalCenter: parent.horizontalCenter; objectName: "weatherSettings"; label: "Weather settings"; primary: true; onClicked: weatherPage.changeCity() }
    }
    Rectangle {
        visible: !!w.temp; y: 40; width: 245; height: parent.height-y; radius: 14; color: "#304557"
        Text { x: 14; y: 14; color: dim; text: w.day ? "NOW   /   DAY" : "NOW   /   NIGHT"; font.pixelSize: 10; font.letterSpacing: 0.7 }
        WeatherIcon { anchors.right: parent.right; anchors.rightMargin: 15; y: 14; width: 44; height: 44 }
        Text { x: 14; y: 31; text: w.temp || ""; font.pixelSize: 46; font.weight: Font.Light; color: ink }
        Text { x: 14; y: 91; text: w.kind || ""; color: ink; font.bold: true }
        Text { x: 14; y: 111; font.pixelSize: 11; text: w.temp ? "Feels like "+w.feels+"°     High "+w.high+"°   Low "+w.low+"°" : ""; color: dim }
        Rectangle { x: 14; y: 137; width: 217; height: 1; color: "#40596d" }
        Column {
            x: 14; y: 146; width: 217; spacing: 5
            Repeater {
                model: ["Precipitation","Humidity","Wind","Sunrise","Sunset"]
                Item {
                    width: parent.width; height: 16
                    Text { text: modelData; color: dim; font.pixelSize: 12 }
                    Text { anchors.right: parent.right; color: ink; font.pixelSize: 12; text: w[["chance","humidity","wind","sunrise","sunset"][index]] || "—" }
                }
            }
            Text { text: w.rain ? "Rain "+w.rain+"   ·   Snow "+w.snow : ""; color: dim; font.pixelSize: 11 }
        }
    }
    Rectangle {
        visible: !!w.temp; x: 255; y: 40; width: parent.width-x; height: 101; radius: 13; color: "#243340"
        Text { x: 12; y: 8; text: "NEXT 8 HOURS   ·   LOCAL TIME"; color: dim; font.pixelSize: 10; font.letterSpacing: 0.6 }
        Text { visible: !w.hours?.length; anchors.centerIn: parent; text: "Hourly data unavailable"; color: dim }
        Row {
            y: 25; x: 8
            Repeater {
                model: w.hours || []
                Column {
                    width: 69; spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: (modelData.day==null ? "" : modelData.day ? "Day " : "Night ")+modelData.time
                        font.pixelSize: 10; color: modelData.day==null ? dim : modelData.day ? "#ffda94" : "#acceff"
                    }
                    WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; kind: modelData.kind; width: 19; height: 19 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.temp; color: ink; font.bold: true }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.chance; color: "#92c9ef"; font.pixelSize: 10 }
                }
            }
        }
    }
    Rectangle {
        visible: !!w.temp; x: 255; y: 149; width: parent.width-x; height: parent.height-y; radius: 13; color: "#243340"
        Row {
            x: 16; y: 9
            Repeater {
                model: ["7 DAYS", "Conditions", "Precip.", "Day high", "Night low"]
                Item {
                    width: [110,136,76,108,104][index]; height: 18
                    Row {
                        spacing: 6
                        Image {
                            visible: index>=3; width: 14; height: 14
                            source: index<3 ? "" : "qrc:/assets/weather/"+(index===3 ? "clear" : "night")+".svg"
                        }
                        Text { text: modelData; color: dim; font.pixelSize: 11; font.weight: Font.Medium }
                    }
                }
            }
        }
        Text { visible: !w.days?.length; anchors.centerIn: parent; text: "Daily data unavailable"; color: dim }
        Column {
            x: 16; y: 30
            Repeater {
                model: w.days || []
                Item {
                    height: 23; width: 537
                    Text { text: index===0 ? "Today" : modelData.date; color: ink; font.pixelSize: 12; font.bold: index===0 }
                    WeatherIcon { x: 110; width: 16; height: 16; kind: modelData.kind }
                    Text { x: 133; text: modelData.kind; color: dim; font.pixelSize: 12 }
                    Text { x: 246; text: modelData.chance; color: dim; font.pixelSize: 12 }
                    Text { x: 342; text: modelData.dayHigh || "—"; color: "#ffda94"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Text { x: 450; text: modelData.nightLow || "—"; color: "#acceff"; font.pixelSize: 13; font.weight: Font.DemiBold }
                }
            }
        }
        Text { x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 5; color: dim; font.pixelSize: 10
            width: parent.width-32; elide: Text.ElideRight
            text: forecast.status || "Night includes the following morning until sunrise.     ·     Open-Meteo   "+(w.observed || "") }
    }
}
