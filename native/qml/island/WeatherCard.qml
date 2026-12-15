import QtQuick
Column {
    id: weather
    property color ink
    property color muted
    readonly property var w: prefs.weather ? forecast.data : ({})
    spacing: 14
    Row {
        width: parent.width; spacing: 14
        Text { id: degrees; text: w.temp || "—°"; color: weather.ink; font.pixelSize: 52; font.weight: Font.Light; font.letterSpacing: -1 }
        Column {
            anchors.verticalCenter: parent.verticalCenter; spacing: 2
            width: parent.width-degrees.width-14
            Row {
                spacing: 6
                WeatherIcon { width: 18; height: 18; kind: w.kind || "" }
                Text { color: weather.ink; text: w.kind || "Weather"; font.pixelSize: 14 }
            }
            Text {
                width: parent.width; elide: Text.ElideRight; font.pixelSize: 12
                text: prefs.weather ? w.name || "Open-Meteo" : "Weather disabled"; color: weather.muted
            }
            Text {
                visible: !!w.temp; color: weather.muted; font.pixelSize: 12
                text: w.temp ? "H "+w.high+"°   L "+w.low+"°   Feels "+w.feels+"°" : ""
            }
        }
    }
    Row {
        width: parent.width
        Repeater {
            model: (w.hours || []).slice(0,6)
            Column {
                width: weather.width/6; spacing: 6
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.time; color: weather.muted; font.pixelSize: 10 }
                WeatherIcon { anchors.horizontalCenter: parent.horizontalCenter; width: 19; height: 19; kind: modelData.kind }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.temp; color: weather.ink; font.pixelSize: 12 }
            }
        }
    }
    Text {
        visible: !!text; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
        text: prefs.weather ? forecast.status : ""; color: weather.muted; font.pixelSize: 12
    }
    Text { text: "Open-Meteo"; color: weather.muted; font.pixelSize: 10; visible: !!w.temp }
}
