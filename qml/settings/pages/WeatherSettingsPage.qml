import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import QtCore
import org.kde.kirigami as Kirigami
import "../.."
import ".."
import "../components"
import "../../characters.js" as C
import "../../logic.js" as L

SettingsPage {
    id: pageView
    title: "Weather"
    SettingsCard {
        theme: win.design
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.ButtonGroup { id: placeGroup }
            QQC.RadioButton {
                id: autoPlace
                Kirigami.FormData.label: "Location:"
                text: "Find automatically"
                QQC.ButtonGroup.group: placeGroup
                checked: win.prefs.weather.city === ""
                onToggled: if (checked) {
                    pageView.citySearchId++
                    win.prefs.weather.city = ""
                    cityStatus.text = ""
                }
            }
            QQC.RadioButton {
                id: manualPlace
                text: win.prefs.weather.city !== "" ? "Use " + win.prefs.weather.city : "Use a city I choose"
                QQC.ButtonGroup.group: placeGroup
                checked: win.prefs.weather.city !== ""
            }
            RowLayout {
                visible: manualPlace.checked
                QQC.TextField {
                    id: cityField
                    Layout.preferredWidth: 200
                    placeholderText: "City name"
                    onAccepted: if (findButton.enabled) pageView.findCity(text.trim())
                }
                PillButton {
                    id: findButton
                    text: "Find"
                    enabled: cityField.text.trim() !== ""
                    onClicked: pageView.findCity(cityField.text.trim())
                }
            }
            QQC.Label {
                id: cityStatus
                visible: manualPlace.checked && text !== ""
                opacity: 0.7
            }
            QQC.ButtonGroup { id: unitGroup }
            QQC.RadioButton {
                Kirigami.FormData.label: "Temperature:"
                text: "Celsius (°C)"
                QQC.ButtonGroup.group: unitGroup
                checked: !win.prefs.weather.fahrenheit
                onToggled: win.prefs.weather.fahrenheit = false
            }
            QQC.RadioButton {
                text: "Fahrenheit (°F)"
                QQC.ButtonGroup.group: unitGroup
                checked: win.prefs.weather.fahrenheit
                onToggled: win.prefs.weather.fahrenheit = true
            }
        }
    }
    property int citySearchId: 0
    function findCity(name) {
        const search = ++pageView.citySearchId
        cityStatus.text = "Looking…"
        const xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || search !== pageView.citySearchId)
                return
            let hit = null
            try {
                const results = JSON.parse(xhr.responseText).results
                hit = results && results.length ? results[0] : null
            } catch (e) {}
            if (xhr.status !== 200 || !hit || !isFinite(hit.latitude) || !isFinite(hit.longitude)) {
                cityStatus.text = xhr.status === 200 ? "No city found with that name" : "Couldn't search right now"
                return
            }
            win.prefs.weather.latitude = hit.latitude
            win.prefs.weather.longitude = hit.longitude
            win.prefs.weather.city = hit.name
            cityStatus.text = "Using " + hit.name + (hit.country ? ", " + hit.country : "")
            cityField.clear()
        }
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(name))
        xhr.send()
    }
}
