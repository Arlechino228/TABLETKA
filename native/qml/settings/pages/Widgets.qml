import QtQuick
import "../components"
Column {
    spacing: 14
    Component.onCompleted: galleryLoader.active=true
    Card {
        SwitchRow { title: "Character"; checked: prefs.character; onToggle: prefs.character=!prefs.character }
        SwitchRow { title: "Battery indicator"; checked: prefs.batteryIcon; onToggle: prefs.batteryIcon=!prefs.batteryIcon }
        SwitchRow { title: "Weather indicator"; checked: prefs.weather; onToggle: prefs.weather=!prefs.weather }
    }
    Card {
        Label { text: "Weather location  ·  Open-Meteo"; font.bold: true }
        Label { text: "Automatic uses Windows location every 30 minutes and sends approximate coordinates to Open-Meteo. Manual search sends only your query and the selected city’s coordinates."; color: theme.muted }
        Choice { enabled: prefs.weather; options: ["Automatic","Manual"]; current: forecast.automatic ? 0 : 1; onPick: v=>forecast.setAutomatic(v===0) }
        Label { text: !prefs.weather ? "Enable the weather indicator first." : forecast.location || "No city selected"; font.bold: true }
        Column {
            width: parent.width; spacing: 10; visible: !forecast.automatic && prefs.weather
            Rectangle {
                width: parent.width; height: 36; radius: 8; color: theme.line
                TextInput {
                    id: city; objectName: "cityField"; anchors.fill: parent; anchors.leftMargin: 10; color: theme.ink; clip: true
                    verticalAlignment: TextInput.AlignVCenter; selectByMouse: true
                    Text { visible: !city.text; text: "City name"; color: theme.muted; anchors.verticalCenter: parent.verticalCenter }
                    onAccepted: forecast.search(text)
                }
            }
            Choice { enabled: !!city.text.trim(); opacity: enabled ? 1 : 0.45; options: ["Search city"]; current: 0; onPick: forecast.search(city.text) }
            Repeater {
                model: forecast.cities
                Rectangle {
                    required property var modelData
                    width: parent.width; height: 35; radius: 8; color: theme.line
                    Text { x: 10; width: parent.width-20; anchors.verticalCenter: parent.verticalCenter; color: theme.ink; elide: Text.ElideRight; text: [modelData.name,modelData.admin1,modelData.country].filter(Boolean).join(", ") }
                    MouseArea { anchors.fill: parent; onClicked: forecast.select(modelData) }
                }
            }
        }
        Label { text: forecast.status || (forecast.data.temp ? forecast.data.temp+"C   ·   "+forecast.data.kind+"   ·   "+forecast.data.observed : ""); color: theme.muted }
        Choice { visible: prefs.weather && (forecast.automatic || !!forecast.location); enabled: !forecast.busy; options: forecast.automatic ? ["Refresh","Windows location permissions"] : ["Refresh"]; current: -1; onPick: v=>v===0 ? forecast.refresh() : Qt.openUrlExternally("ms-settings:privacy-location") }
    }
    NotificationOptions {}
    Loader { id: galleryLoader; width: parent.width; active: false; sourceComponent: CharacterGallery {} }
    Card {
        SwitchRow { title: "Dynamic weather effects"; checked: prefs.climateFx; onToggle: prefs.climateFx=!prefs.climateFx }
        SwitchRow { title: "Snow particles"; checked: prefs.snow; onToggle: prefs.snow=!prefs.snow }
        SwitchRow { title: "Rain particles"; checked: prefs.rain; onToggle: prefs.rain=!prefs.rain }
        SwitchRow { title: "Weather accessories"; checked: prefs.accessories; onToggle: prefs.accessories=!prefs.accessories }
        Label { text: "Particle intensity" }
        Choice { options: [0.5, 1, 1.5]; current: [0.5, 1, 1.5].indexOf(prefs.density); onPick: v=>prefs.density=[0.5, 1, 1.5][v] }
        Label { text: "Particle speed" }
        Choice { options: [0.6, 1, 1.5]; current: [0.6, 1, 1.5].indexOf(prefs.fall); onPick: v=>prefs.fall=[0.6, 1, 1.5][v] }
    }
}
