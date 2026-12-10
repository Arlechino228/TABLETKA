import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 720
    height: 550

    TestCase {
        id: test
        name: "WindowsQuickPanels"
        when: windowShown
        width: 720
        height: 550

        QtObject {
            id: mockStatus
            property bool wifi: true
            property string wifiStatus: "on"
            property string wifiNetwork: "Test network"
            property int wifiSignal: 85
            property bool bluetooth: true
            property string bluetoothStatus: "on"
            property int battery: -1
            property string batteryState: ""
            property int batteryMinutes: -1
            property real batteryWatts: -1
            property int batteryHealth: -1
            property int designCapacity: -1
            property int fullChargeCapacity: -1
            property bool radioBusy: false
            property string radioError: ""
            property bool connectionDetailsBusy: false
            property string connectionDetailsError: ""
            property var availableNetworks: [{name: "Test network", quality: 85, connected: true}]
            property var pairedDevices: [{name: "Test headphones", connected: true}]
            property int scans: 0
            property int deviceReads: 0
            function refreshNetworks(scan) { scans++ }
            function refreshDevices() { deviceReads++ }
        }

        QtObject {
            id: mockPower
            property bool busy: false
            property var actions: []
            property var profiles: []
            property string powerMode: ""
            property string activeProfile: ""
            property string error: ""
        }

        Component {
            id: panelComponent
            SystemPanel { width: test.width; status: mockStatus; power: mockPower; windowsPower: true }
        }

        TimerModel {
            id: mockTimer
            property real testTime: 1000
            now: () => testTime
        }

        Component {
            id: timerComponent
            TimerTab { width: test.width; height: test.height; timer: mockTimer }
        }

        Component {
            id: compactComponent
            Island {
                systemControls: false
                sound: ({ outputLevel: 0.6 })
            }
        }

        Component {
            id: expandedComponent
            MusicPlayer {
                width: test.width
                height: 330
                meterLevel: 0.7
                clock: LivePosition { player: track }
            }
        }

        QtObject {
            id: track
            property string track: "Test audio"
            property string artist: "Test artist"
            property int playbackStatus: 2
            property real position: 0
            property real length: 0
            property bool canRaise: false
            property bool canSeek: false
            property bool canGoNext: false
            property bool canGoPrevious: false
        }

        function test_internalRouting() {
            const panel = createTemporaryObject(panelComponent, test)
            verify(panel)
            findChild(panel, "systemAvailableNetworks").click()
            compare(panel.page, "networks")
            compare(mockStatus.scans, 1)
            findChild(panel, "systemDetailBack").click()
            findChild(panel, "systemDevices").click()
            compare(panel.page, "devices")
            compare(mockStatus.deviceReads, 1)
            findChild(panel, "systemDetailBack").click()
            findChild(panel, "systemSoundSettings").click()
            compare(panel.page, "sound")
            compare(findChild(panel, "systemSoundCard").parent.objectName, "systemSoundDetail")
        }

        function test_customSecondsAndEditing() {
            const timer = createTemporaryObject(timerComponent, test)
            findChild(timer, "customMinutes").value = 0
            findChild(timer, "customSeconds").value = 90
            findChild(timer, "customTimerApply").click()
            verify(mockTimer.running)
            compare(mockTimer.remainingMs, 90000)
            mockTimer.pause()
            findChild(timer, "customSeconds").value = 10
            findChild(timer, "customTimerApply").click()
            verify(mockTimer.paused)
            compare(mockTimer.pausedRemainingMs, 10000)
            mockTimer.resume()
            findChild(timer, "customMinutes").value = 2
            findChild(timer, "customSeconds").value = 15
            findChild(timer, "customTimerApply").click()
            compare(mockTimer.remainingMs, 135000)
            mockTimer.testTime += 135000
            mockTimer.tick()
            verify(!mockTimer.running)
            mockTimer.reset()
        }

        function test_weatherUnitsAndMediaMeter() {
            const compact = createTemporaryObject(compactComponent, stage)
            compact.weather = { temperature: -15, fahrenheit: false, code: 71 }
            compact.refreshGlance()
            const temperature = findChild(compact, "glanceWeather")
            compare(temperature.text, "-15°C")
            const cold = String(temperature.color)
            compact.weather = { temperature: 95, fahrenheit: true, code: 0 }
            compact.refreshGlance()
            compare(temperature.text, "95°F")
            tryVerify(() => String(temperature.color) !== cold)
            compact.weather = null
            compact.player = track
            const compactMeter = findChild(compact, "compactMusicMeter")
            tryCompare(compactMeter, "running", true)
            tryVerify(() => findChild(compactMeter, "bar0").height > 3)
            track.playbackStatus = 3
            tryCompare(compactMeter, "running", false)

            track.playbackStatus = 2
            const expanded = createTemporaryObject(expandedComponent, stage, { player: track })
            const expandedMeter = findChild(expanded, "expandedMusicMeter")
            tryCompare(expandedMeter, "running", true)
            tryVerify(() => findChild(expandedMeter, "bar0").height > 3)
            expanded.player = null
            compare(expandedMeter.running, false)
        }
    }
}
