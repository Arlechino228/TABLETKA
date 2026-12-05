import QtQuick
import QtTest
import "../qml"

Item {
    id: root
    width: 900
    height: 460
    Component {
        id: islandFixture
        Island {
            x: 20
            open: true
            systemControls: false
            wifiBackend: QtObject {
                property bool busy: false
                property string error: ""
                property var networks: [{active:true, ssid:"Home", device:"wlan0", signal:79, security:"WPA2"}]
                function refresh(rescan) {}
            }
            weather: QtObject {
                property string city: "Suceava"
                property real temperature: 7
                property real high: 8
                property real low: 2
                property int code: 1
                property var hours: [{hour:"13", temperature:7}]
                property var detailedHours: [{hour:"13", code:1, temperature:7, chance:5}]
                property var days: Array.from({length: 7}, (_, i) =>
                    ({date:"2026-12-0" + (i + 1), code:1, high:8+i, low:2+i, chance:5}))
            }
        }
    }
    Component {
        id: weatherFixture
        WeatherPage {
            width: parent.width
            weather: QtObject {
                property string city: "Suceava"
                property real temperature: 7
                property real humidity: 75
                property string sunrise: "07:12"
                property string sunset: "16:32"
                property var detailedHours: [{hour:"13", code:1, temperature:7, chance:5}]
                property var days: [{date:"2026-12-04", code:1, high:8, low:2, chance:5}]
            }
        }
    }

    Component {
        id: wifiFixture
        WifiPanel {
            width: parent.width
            backend: QtObject {
                property bool busy: false
                property string error: ""
                property bool refreshed: false
                property var networks: [{active:true, ssid:"Home", device:"wlan0", signal:79, security:"WPA2"}]
                function refresh(rescan) { refreshed = rescan }
            }
        }
    }
    TestCase {
        name: "NetworkWeatherPanels"
        when: windowShown
        function test_WeatherFitsAndHoldsSearch() {
            const panel = createTemporaryObject(weatherFixture, root)
            verify(panel.implicitHeight < root.height)
            panel.searchOpen = true
            verify(panel.interacting)
            let place = null
            panel.cityPicked.connect(value => { place = value })
            panel.useCity({name:"Iași", latitude:47.16, longitude:27.59})
            compare(place.name, "Iași")
            verify(!panel.searchOpen)
        }
        function test_wifiRefreshAndBusyHold() {
            const panel = createTemporaryObject(wifiFixture, root)
            verify(panel.backend.refreshed)
            panel.backend.busy = true
            verify(panel.interacting)
        }
        function test_weatherNavigationAndSummaryOpenVisibleIslandPage() {
            const island = createTemporaryObject(islandFixture, root)
            const panel = findChild(island, "homePanel")
            verify(panel)
            const tab = findChild(panel, "tab-weather")
            const summary = findChild(panel, "weatherCard")
            verify(tab && tab.visible)
            mouseMove(tab)
            mouseClick(tab)
            tryCompare(panel, "tab", "weather")
            const card = findChild(panel, "weatherCurrentCard")
            const range = findChild(panel, "dailyTemperatureRange")
            compare(findChild(panel, "weatherDailyRows").count, 7)
            verify(card && card.visible)
            verify(range && range.visible && range.width > 0)
            verify(!summary.visible)
            verify(island.size.h <= root.height)
            mouseClick(findChild(panel, "tab-home"))
            verify(summary.visible)
            mouseClick(summary)
            tryCompare(panel, "tab", "weather")
            verify(findChild(panel, "weatherCurrentCard").visible)
            panel.selectTab("wifi")
            const wifi = findChild(panel, "wifiSlot")
            verify(wifi.item && wifi.item.visible)
            compare(wifi.item.backend.networks[0].ssid, "Home")
        }
    }
}
