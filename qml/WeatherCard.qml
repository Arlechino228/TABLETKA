import QtQuick
import org.kde.kirigami as Kirigami
import "weather.js" as W

Column {
    id: card

    property var weather
    property bool detailsEnabled: false
    // Clicking the card asks to open a full forecast.
    signal forecastRequested(string url)
    property bool motion: false
    readonly property var info: W.describe(weather ? weather.code : -1)
    readonly property bool hasData: weather !== null && weather !== undefined && !isNaN(weather.temperature)

    spacing: 14

    Row {
        visible: card.hasData
        spacing: 14
        Text {
            id: deg
            text: card.hasData ? card.weather.temperature + "°" : ""
            color: palette.windowText
            font.pixelSize: 52
            font.weight: Font.ExtraLight
            font.letterSpacing: -1
            font.features: { "tnum": 1 }
        }
        Column {
            anchors.bottom: deg.baseline
            width: card.width - deg.width - parent.spacing
            spacing: 2
            Row {
                spacing: 6
                WeatherGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: width
                    code: card.weather?.code ?? -1
                    temperature: card.weather?.temperature ?? NaN
                    fahrenheit: card.weather?.fahrenheit ?? false
                    wind: card.weather?.wind ?? NaN
                    motion: card.motion
                }
                Text {
                    text: card.info.text + (Number.isFinite(card.weather?.precipitationChance)
                          ? " · " + card.weather.precipitationChance + "%" : "")
                    color: palette.windowText
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: card.hasData ? (card.weather.city ? card.weather.city + " · " : "") + "Max " + card.weather.high + "°  Min " + card.weather.low + "°" : ""
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    Row {
        visible: card.hasData && card.weather.hours.length > 0
        spacing: 0
        Repeater {
            model: card.hasData ? card.weather.hours : []
            delegate: Column {
                required property var modelData
                width: card.width / Math.max(1, card.weather.hours.length)
                spacing: 4
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData.hour + ":00"
                    color: palette.placeholderText
                    font.pixelSize: 11
                    font.features: { "tnum": 1 }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Number.isFinite(modelData.temperature) ? modelData.temperature + "°" : "—"
                    color: palette.windowText
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    Text {
        visible: !card.hasData
        text: "Weather unavailable"
        color: palette.placeholderText
        font.pixelSize: 12
    }

    // Handlers, not a MouseArea: a Column places its children itself.
    readonly property bool clickable: detailsEnabled || (hasData && !!weather.forecastUrl)
    TapHandler {
        enabled: card.clickable
        onTapped: card.forecastRequested(card.weather?.forecastUrl || "")
    }
    HoverHandler {
        enabled: card.clickable
        cursorShape: Qt.PointingHandCursor
    }
}
