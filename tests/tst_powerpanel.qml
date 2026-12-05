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
            mouseClick(findChild(slot, "systemAvailableNetworks"))
            compare(slot.item.page, "wifi")
            compare(panel.wifiBackend.scans, 1)
            panel.wifiBackend.busy = true
            verify(panel.systemInteracting)
            panel.wifiBackend.busy = false
            mouseClick(system)
            verify(!panel.powerActive)
        }

        function test_toggle_confirmation_and_profiles() {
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
            const confirm = findChild(slot, "power-confirm")
            verify(!findChild(slot, "power-hibernate").enabled)
            verify(!findChild(slot, "profile-performance").enabled)
            mouseClick(shutdown)
            compare(panel.powerBackend.calls.length, 0)
            verify(confirm.visible)
            mouseClick(findChild(slot, "power-cancel"))
            compare(panel.powerBackend.calls.length, 0)
            mouseClick(shutdown)
            mouseClick(confirm)
            compare(panel.powerBackend.calls, [["shutdown", true]])
            mouseClick(sleep)
            compare(panel.powerBackend.calls[1], ["sleep", false])
            mouseClick(findChild(slot, "profile-power-saver"))
            compare(panel.powerBackend.activeProfile, "power-saver")

            mouseClick(shutdown)
            panel.togglePower()
            compare(panel.tab, "music")
            verify(!panel.powerActive)
            panel.togglePower()
            tryCompare(slot, "opacity", 1)
            verify(!findChild(slot, "power-confirm").visible)
            panel.selectTab("home")
            verify(!panel.powerActive)
            compare(panel.tab, "home")
        }
    }
}
