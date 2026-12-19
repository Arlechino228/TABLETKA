import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 850
    height: 550

    Component {
        id: fixture
        HomePanel {
            width: stage.width
            height: stage.height
            tab: "music"
            showQuickButtons: false
            songClock: LivePosition {}
            hardwareBackend: QtObject {
                property var data: ({cpuFan:2200,gpuFan:2000})
                signal fanSpeedsReady(var values)
                function requestFanSpeeds() { fanSpeedsReady({cpuFan:0,gpuFan:3000}) }
                function setActive(active) {}
            }
            powerBackend: QtObject {
                property var actions: ["shutdown", "restart", "sleep", "lock", "logout"]
                property var profiles: ["power-saver", "balanced"]
                property string activeProfile: "balanced"
                property string error: ""
                property bool busy: false
                property int refreshes: 0
                property var calls: []
                function refresh() { refreshes++ }
                function perform(action, confirmed) { calls = calls.concat([[action, confirmed]]) }
                function setProfile(profile) { activeProfile = profile }
            }
            wifiBackend: QtObject {
                property bool busy: false
                property string error: ""
                property var networks: [{ ssid: "Test Wi-Fi", active: true, signal: 80, security: "WPA2" }]
                property int scans: 0
                function refresh(scan) { if (scan) scans++ }
            }
            sound: QtObject {
                property var defaultOutput: QtObject {
                    property int volume: 42000
                    property bool muted: false
                    property string description: "Test audio output"
                }
                property var spotify: QtObject {
                    property int volume: 65536
                    property bool muted: false
                    property var properties: ({ "application.id": "spotify", "application.name": "Spotify" })
                }
                property var secondSpotify: QtObject {
                    property int volume: 65536
                    property bool muted: false
                    property var properties: ({ "application.id": "spotify", "application.name": "Spotify" })
                }
                property var game: QtObject {
                    property int volume: 65536
                    property bool muted: false
                    property var properties: ({ "application.id": "beamng", "application.name": "BeamNG.drive" })
                }
                property var apps: [spotify, secondSpotify, game]
            }
            batteryBackend: QtObject {
                property int battery: 62
                property string batteryState: "Discharging"
                property real batteryWatts: 12.5
                property int batteryMinutes: 82
                property int batteryHealth: 91
                property bool wifi: true
                property bool bluetooth: false
                property int volume: 35
                function changeVolume(delta) { volume += delta }
                function refreshBattery() {}
            }
        }
    }

    TestCase {
        name: "PowerCenter"
        when: windowShown

        function test_toolbar_motion() {
            const panel = createTemporaryObject(fixture, stage, {showQuickButtons:true})
            const control = findChild(panel,"qb-hardware")
            const spin = findChild(panel,"toolbarSpin")
            verify(spin !== null)
            tryCompare(spin,"running",true)
            mouseMove(control,15,15)
            tryVerify(() => control.scale > 1)
            panel.hardwareBackend.fanSpeedsReady({cpuFan:0,gpuFan:0})
            tryCompare(spin,"running",false)
            panel.hardwareBackend.fanSpeedsReady({cpuFan:2400,gpuFan:0})
            tryCompare(spin,"running",true)
            panel.reducedMotion = true
            tryCompare(spin,"running",false)
            tryCompare(control,"scale",1)
            panel.reducedMotion = false
            panel.hardwareBackend.fanSpeedsReady({})
            tryCompare(spin,"running",false)
        }

        function test_compact_toolbar_and_system_volume() {
            const panel = createTemporaryObject(fixture, stage, { showQuickButtons: true })
            const system = findChild(panel, "qb-battery")
            verify(system && system.visible)
            verify(findChild(panel, "qb-hardware").visible)
            verify(findChild(panel, "settingsButton").visible)
            verify(findChild(panel, "panelTime").visible)
            verify(!findChild(panel, "qb-wifi"))
            verify(!findChild(panel, "qb-bluetooth"))
            mouseClick(system)
            const slot = findChild(panel, "powerSlot")
            tryCompare(slot, "opacity", 1)
            compare(slot.item.page, "overview")
            const overviewHeight = panel.fitHeight
            const master = findChild(slot, "systemMasterVolume")
            mouseClick(master, master.width / 2, master.height / 2)
            verify(panel.sound.defaultOutput.volume < 42000)
            const masterVolume = panel.sound.defaultOutput.volume
            mouseClick(findChild(slot, "systemMixerToggle"))
            const spotify = findChild(slot, "streamVolume-app:spotify")
            tryVerify(() => panel.fitHeight > overviewHeight + 100)
            mousePress(spotify, spotify.width * 0.3, spotify.height / 2)
            verify(panel.systemInteracting)
            mouseRelease(spotify, spotify.width * 0.3, spotify.height / 2)
            verify(panel.sound.spotify.volume < 65536)
            const spotifyVolume = panel.sound.spotify.volume
            compare(panel.sound.secondSpotify.volume, spotifyVolume)
            compare(panel.sound.game.volume, 65536)
            compare(panel.sound.defaultOutput.volume, masterVolume)
            const mute = findChild(slot, "streamMute-app:spotify")
            mouseClick(mute)
            verify(panel.sound.spotify.muted)
            verify(panel.sound.secondSpotify.muted)
            verify(!panel.sound.game.muted)
            mouseClick(mute)
            verify(!panel.sound.spotify.muted)
            compare(panel.sound.spotify.volume, spotifyVolume)
            panel.sound.apps = [panel.sound.game]
            tryVerify(() => !findChild(slot, "streamVolume-app:spotify"))
            verify(!findChild(slot, "systemAvailableNetworks"))
            verify(findChild(slot, "inlineWifi").visible)
            tryVerify(() => !!findChild(slot, "signalBars"))
            compare(findChild(slot,"signalBars").bars,4)
            compare(panel.wifiBackend.scans, 1)
            panel.wifiBackend.busy = true
            verify(panel.systemInteracting)
            panel.wifiBackend.busy = false
            mouseClick(system)
            verify(!panel.powerActive)
        }

        function test_hold_and_profiles() {
            const panel = createTemporaryObject(fixture, stage)
            verify(panel)
            panel.togglePower()
            verify(panel.powerActive)
            compare(panel.tab, "music")
            compare(panel.powerBackend.refreshes, 1)
            const slot = findChild(panel, "powerSlot")
            tryCompare(slot, "opacity", 1)
            verify(panel.fitHeight > slot.y)
            verify(panel.fitHeight < stage.height)

            const shutdown = findChild(slot, "power-shutdown")
            const sleep = findChild(slot, "power-sleep")
            verify(!findChild(slot,"power-confirm"))
            verify(!findChild(slot, "power-hibernate").enabled)
            verify(!findChild(slot, "profile-performance").enabled)
            mouseClick(shutdown)
            compare(panel.powerBackend.calls.length, 0)
            mousePress(shutdown)
            wait(250)
            verify(shutdown.progress > 0)
            mouseRelease(shutdown)
            compare(shutdown.progress,0)
            compare(panel.powerBackend.calls.length,0)
            mousePress(shutdown)
            tryCompare(shutdown,"progress",1,2300)
            mouseRelease(shutdown)
            compare(panel.powerBackend.calls, [["shutdown", true]])
            mousePress(sleep)
            tryCompare(sleep,"progress",1,2300)
            mouseRelease(sleep)
            compare(panel.powerBackend.calls[1], ["sleep", false])
            mouseClick(findChild(slot, "profile-power-saver"))
            compare(panel.powerBackend.activeProfile, "power-saver")

            mousePress(shutdown)
            wait(180)
            panel.togglePower()
            compare(shutdown.progress,0)
            mouseRelease(shutdown)
            compare(panel.powerBackend.calls.length, 2)
            compare(panel.tab, "music")
            verify(!panel.powerActive)
            panel.togglePower()
            tryCompare(slot, "opacity", 1)
            verify(!findChild(slot,"power-confirm"))
            panel.selectTab("home")
            verify(!panel.powerActive)
            compare(panel.tab, "home")
        }
    }
}
