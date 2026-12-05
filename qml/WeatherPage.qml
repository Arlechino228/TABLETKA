import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "weather.js" as W

ColumnLayout {
    id: page
    required property var weather
    signal backRequested()
    signal forecastRequested(string url)
    signal cityPicked(var place)
    property bool finding: false
    property bool searchOpen: false
    property var places: []
    property string searchMessage: ""
    readonly property bool interacting: area.hovered || city.activeFocus || finding || searchOpen
    HoverHandler { id: area; blocking: false }
    function search() {
        if (finding || !city.text.trim() || !weather || typeof weather.searchCity !== "function")
            return
        finding = true
        places = []
        searchMessage = qsTr("Searching…")
        weather.searchCity(city.text.trim(), (error, results) => {
            finding = false
            if (searchOpen) {
                places = results
                searchMessage = error ? qsTr("City search is unavailable.") : results.length ? "" : qsTr("No matching city.")
            }
        })
    }
    spacing: 9

    function number(value, suffix, digits) {
        return typeof value === "number" && isFinite(value) ? value.toFixed(digits || 0) + suffix : "—"
    }
    function dateLabel(iso) {
        const parts = iso.split("-").map(Number)
        return Qt.formatDate(new Date(parts[0], parts[1] - 1, parts[2]), "ddd d MMM")
    }

    component Label: Text {
        color: palette.windowText
        font.pixelSize: 12
    }

    readonly property var days: weather?.days || []
    readonly property var hours: weather?.detailedHours || []
    readonly property var lows: days.map(day => day.low).filter(Number.isFinite)
    readonly property var highs: days.map(day => day.high).filter(Number.isFinite)
    readonly property real rangeStart: lows.length ? Math.min(...lows) : 0
    readonly property real rangeSpan: Math.max(1, (highs.length ? Math.max(...highs) : 1) - rangeStart)
    readonly property int code: weather?.code ?? -1
    readonly property bool sunny: code >= 0 && code <= 2
    readonly property bool snowy: (code >= 71 && code <= 77) || code === 85 || code === 86
    readonly property bool wet: (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95

    RowLayout {
        Layout.fillWidth: true
        PillButton { text: qsTr("Home"); onClicked: page.backRequested() }
        Label {
            visible: !page.searchOpen
            text: page.weather?.city || qsTr("Weather")
            font.pixelSize: 20
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        QQC.TextField {
            id: city
            visible: page.searchOpen
            Layout.fillWidth: true
            placeholderText: qsTr("Search for a city")
            onAccepted: page.search()
        }
        PillButton {
            visible: page.searchOpen
            text: qsTr("Search")
            enabled: !page.finding && !!city.text.trim()
            onClicked: page.search()
        }
        PillButton {
            text: page.searchOpen ? qsTr("Close search") : qsTr("Change city")
            onClicked: {
                page.searchOpen = !page.searchOpen
                if (page.searchOpen) city.forceActiveFocus()
                else { page.places = []; page.searchMessage = "" }
            }
        }
        PillButton {
            objectName: "weatherFullForecast"
            text: qsTr("Full forecast")
            visible: !page.searchOpen && !!page.weather?.forecastUrl
            onClicked: page.forecastRequested(page.weather.forecastUrl)
        }
    }

    RowLayout {
        visible: page.searchOpen && (page.places.length > 0 || page.searchMessage !== "")
        Layout.fillWidth: true
        QQC.Label { text: page.searchMessage; visible: text !== "" }
        QQC.ComboBox {
            id: choices
            visible: page.places.length > 0
            Layout.fillWidth: true
            model: page.places.map(place => [place.name, place.admin1, place.country].filter(Boolean).join(", "))
        }
        PillButton {
            visible: choices.visible
            text: qsTr("Apply city")
            enabled: choices.currentIndex >= 0
            onClicked: page.useCity(page.places[choices.currentIndex])
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            id: current
            objectName: "weatherCurrentCard"
            Layout.preferredWidth: 250
            Layout.fillHeight: true
            Layout.minimumHeight: currentText.implicitHeight + 28
            radius: 16
            clip: true
            color: page.sunny ? "#344258" : page.snowy ? "#31475e" : page.wet ? "#263b52" : "#2b303d"
            Behavior on color { ColorAnimation { duration: 250 } }
            Rectangle {
                width: 163
                height: width
                radius: width / 2
                x: current.width - width + 60
                y: -70
                color: page.sunny ? "#837456" : page.snowy ? "#5d7892" : "#38556f"
                opacity: .48
                Behavior on color { ColorAnimation { duration: 250 } }
            }
            ColumnLayout {
                id: currentText
                anchors.fill: parent
                anchors.margins: 14
                spacing: 4
                RowLayout {
                    Label { text: qsTr("CURRENT WEATHER"); color: "#c7d2df"; font.pixelSize: 10; font.letterSpacing: 1 }
                    Item { Layout.fillWidth: true }
                    Kirigami.Icon {
                        source: W.describe(page.code).icon
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        color: "#f0e2c6"
                        isMask: true
                    }
                }
                Label { text: page.number(page.weather?.temperature, "°"); font.pixelSize: 53; font.weight: Font.Light; color: "#ffffff" }
                Label { text: W.describe(page.code).text || qsTr("Forecast unavailable"); color: "#ffffff"; font.bold: true }
                Label { text: qsTr("Feels like %1   H %2   L %3").arg(page.number(page.weather?.feelsLike, "°")).arg(page.number(page.weather?.high, "°")).arg(page.number(page.weather?.low, "°")); color: "#d5dce7" }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#ffffff"; opacity: .15; Layout.topMargin: 5 }
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 10
                    rowSpacing: 4
                    Repeater {
                        model: [
                            qsTr("Precipitation"), page.number(page.weather?.precipitationChance, "%"),
                            qsTr("Humidity"), page.number(page.weather?.humidity, "%"),
                            qsTr("Wind"), page.number(page.weather?.wind, " km/h"),
                            qsTr("Sunrise"), page.weather?.sunrise || "—",
                            qsTr("Sunset"), page.weather?.sunset || "—"
                        ]
                        Label {
                            required property string modelData
                            required property int index
                            Layout.fillWidth: index % 2 === 0
                            text: modelData
                            color: index % 2 === 0 ? "#c7d2df" : "#ffffff"
                        }
                    }
                }
                Label {
                    text: qsTr("Rain %1  ·  Snow %2").arg(page.number(page.weather?.rain, " mm", 1)).arg(page.number(page.weather?.snow, " cm", 1))
                    color: "#c7d2df"
                }
                Label {
                    visible: page.weather?.ok === false && Number.isFinite(page.weather?.temperature)
                    text: qsTr("Last available forecast")
                    color: "#c7d2df"
                }
                Item { Layout.fillHeight: true }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 7

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: hourCard.implicitHeight + 14
                radius: 13
                color: palette.base
                ColumnLayout {
                    id: hourCard
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 3
                    Label { text: qsTr("HOURLY FORECAST"); color: palette.placeholderText; font.pixelSize: 10; font.letterSpacing: 1 }
                    Label { visible: !page.hours.length; text: qsTr("Hourly forecast unavailable") }
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: page.hours
                            ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 2
                                Label { Layout.alignment: Qt.AlignHCenter; text: modelData.hour + ":00"; color: palette.placeholderText }
                                Kirigami.Icon { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: 14; Layout.preferredHeight: 14; source: W.describe(modelData.code).icon }
                                Label { Layout.alignment: Qt.AlignHCenter; text: page.number(modelData.temperature, "°"); font.bold: true }
                                Label { Layout.alignment: Qt.AlignHCenter; text: page.number(modelData.chance, "%"); color: "#86aee0"; font.pixelSize: 10 }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: weekCard.implicitHeight + 14
                radius: 13
                color: palette.base
                ColumnLayout {
                    id: weekCard
                    anchors.fill: parent
                    anchors.margins: 7
                    spacing: 3
                    Label { text: qsTr("SEVEN-DAY FORECAST"); color: palette.placeholderText; font.pixelSize: 10; font.letterSpacing: 1 }
                    Label { visible: !page.days.length; text: qsTr("Daily forecast unavailable") }
                    Repeater {
                        objectName: "weatherDailyRows"
                        model: page.days
                        RowLayout {
                            id: day
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.minimumHeight: 22
                            spacing: 7
                            Label { Layout.preferredWidth: 77; text: page.dateLabel(day.modelData.date) }
                            Kirigami.Icon { Layout.preferredWidth: 15; Layout.preferredHeight: 15; source: W.describe(day.modelData.code).icon }
                            Label { Layout.preferredWidth: 32; text: page.number(day.modelData.chance, "%"); color: "#86aee0"; font.pixelSize: 10 }
                            Label { Layout.preferredWidth: 29; horizontalAlignment: Text.AlignRight; text: page.number(day.modelData.low, "°"); color: palette.placeholderText }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 5
                                radius: 2.5
                                color: palette.alternateBase
                                Rectangle {
                                    objectName: "dailyTemperatureRange"
                                    visible: Number.isFinite(day.modelData.low) && Number.isFinite(day.modelData.high)
                                    x: Math.max(0, (day.modelData.low - page.rangeStart) / page.rangeSpan * parent.width)
                                    width: Math.min(parent.width - x, Math.max(2, (day.modelData.high - day.modelData.low) / page.rangeSpan * parent.width))
                                    height: parent.height
                                    radius: 2.5
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: "#77a9df" }
                                        GradientStop { position: 1; color: "#efc384" }
                                    }
                                }
                            }
                            Label { Layout.preferredWidth: 29; text: page.number(day.modelData.high, "°"); font.bold: true }
                        }
                    }
                }
            }
        }
    }

    function useCity(place) {
        if (!place) return
        page.cityPicked(place)
        page.searchOpen = false
        page.places = []
        city.clear()
    }
}
