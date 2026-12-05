import QtQuick
import QtTest
import "../qml"

Item {
    id: stage
    width: 1000
    height: 510
    Component {
        id: islandFixture
        Island { open: true; systemControls: false }
    }
    Component {
        id: fixture
        HomePanel {
            width: 824
            height: stage.height
            showQuickButtons: false
            songClock: LivePosition {}
            powerBackend: QtObject {
                property var profiles: ["power-saver", "balanced", "performance"]
                property string activeProfile: "balanced"
                property bool busy: false
                property string error: ""
                function refreshProfiles() {}
                function setProfile(mode) { activeProfile = mode }
            }
            hardwareBackend: QtObject {
                property bool available: true
                property bool staticAura: true
                property bool busy: false
                property string error: ""
                property bool polling: false
                property var lastCurve: []
                property var lastCpuSetting: []
                property string fanProfile: ""
                property var fanCurves: ({})
                property var data: ({
                    cpuTemp: 55, gpuTemp: 52, gpuFan: 2400, cpuFan: 2300,
                    profile: "quiet", profiles: ["quiet", "balanced", "performance"],
                    firmware: { ppt_apu_sppt: { value: 28, min_value: 25, max_value: 35, default_value: 35 } },
                    cpuPolicy: { boost: "0", boostWritable: false }
                })
                function setActive(active) { polling = active }
                function setCpuSetting(key, value) { lastCpuSetting = [key, value] }
                function setCurve(fan, profile, points, baseline) { lastCurve = [fan, profile, points, baseline] }
                function loadFanProfile(profile) {
                    fanProfile = profile
                    fanCurves = ({
                        quiet: { cpu: { points: "40c:50,80c:255", enabled: true } },
                        balanced: { cpu: { points: "45c:65,85c:255", enabled: false } },
                        performance: { cpu: { points: "35c:90,75c:255", enabled: true } }
                    })[profile] || ({})
                }
            }
        }
    }
    TestCase {
        name: "HardwarePanel"
        when: windowShown
        function test_panelLifecycle() {
            const panel = createTemporaryObject(fixture, stage)
            verify(panel)
            panel.toggleHardware()
            verify(panel.hardwareActive)
            verify(panel.hardwareBackend.polling)
            const slot = findChild(panel, "hardwareSlot")
            tryCompare(slot, "opacity", 1)
            verify(slot.item.implicitHeight > 0)
            verify(panel.fitHeight > slot.item.implicitHeight)
            const monitorHeight = panel.fitHeight
            slot.item.page = 1
            tryVerify(() => panel.fitHeight > monitorHeight)
            const boost = findChild(slot, "ctrlCpuBoost")
            compare(boost.currentText, "Disabled")
            verify(!boost.enabled)
            const writableData = Object.assign({}, panel.hardwareBackend.data, {cpuPolicy: {boost: "0", helper: true}})
            panel.hardwareBackend.data = writableData
            verify(boost.enabled)
            mouseClick(boost)
            tryVerify(() => boost.popup.visible && slot.item.held.includes(boost))
            boost.activated(1)
            compare(panel.hardwareBackend.lastCpuSetting, ["boost", "1"])
            boost.popup.close()
            const linuxMode = findChild(slot, "ctrlLinuxMode")
            compare(linuxMode.currentText, "Balanced")
            panel.powerBackend.activeProfile = "power-saver"
            tryCompare(linuxMode, "currentText", "Power Saver")
            compare(slot.item.profile, "quiet")
            const profile = findChild(slot, "ctrlProfile")
            profile.popup.open()
            tryVerify(() => slot.item.held.includes(profile))
            profile.popup.close()
            tryVerify(() => !slot.item.held.includes(profile))
            const limit = findChild(slot, "ppt_apu_sppt")
            const slider = findChild(limit, "ctrlTuningSlider")
            mousePress(slider, slider.width / 2, slider.height / 2)
            verify(limit.holding)
            verify(slot.item.held.includes(limit))
            mouseRelease(slider, slider.width / 2, slider.height / 2)
            verify(!limit.holding)
            const aura = findChild(slot, "ctrlAuraColor")
            aura.forceActiveFocus()
            tryCompare(slot.item, "activeFocusItem", aura)
            panel.forceActiveFocus()
            tryCompare(slot.item, "activeFocusItem", null)
            slot.item.page = 2
            tryVerify(() => panel.fitHeight < stage.height)
            const graph = findChild(slot, "fanCurveGraph")
            tryCompare(graph, "serialized", "40c:50,80c:255")
            mouseClick(findChild(slot, "fanProfile-balanced"))
            tryCompare(graph, "serialized", "45c:65,85c:255")
            mouseClick(findChild(slot, "fanProfile-performance"))
            tryCompare(graph, "serialized", "35c:90,75c:255")
            compare(slot.item.profile, "quiet")
            mouseClick(findChild(slot, "fanProfile-quiet"))
            tryCompare(graph, "serialized", "40c:50,80c:255")
            mousePress(graph, graph.xFor(40), graph.yFor(50))
            verify(graph.editing)
            verify(panel.typing)
            mouseMove(graph, graph.xFor(55), graph.yFor(110))
            mouseRelease(graph, graph.xFor(55), graph.yFor(110))
            verify(graph.dirty)
            verify(!graph.editing)
            compare(graph.points[0].temp, 55)
            verify(Math.abs(graph.points[0].pwm - 110) <= 1)
            compare(panel.hardwareBackend.lastCurve.length, 0)
            mouseClick(findChild(slot, "applyFanCurve"))
            compare(panel.hardwareBackend.lastCurve, ["cpu", "quiet", graph.serialized, "40c:50,80c:255"])

            graph.source = "45c:65,80c:255"
            verify(graph.stale)
            graph.reset()
            compare(graph.serialized, "45c:65,80c:255")
            verify(!graph.dirty)
            panel.toggleHardware()
            verify(!panel.hardwareBackend.polling)
            compare(panel.tab, "home")
        }

        function test_collapse_waits_for_pending_action() {
            const sample = createTemporaryObject(fixture, stage)
            const island = createTemporaryObject(islandFixture, stage, { hardwareBackend: sample.hardwareBackend })
            const panel = findChild(island, "homePanel")
            verify(panel)
            panel.toggleHardware()
            verify(panel.hardwareActive)
            sample.hardwareBackend.busy = true
            mouseMove(stage, 980, 490)
            wait(400)
            verify(island.open)
            sample.hardwareBackend.busy = false
            wait(100)
            verify(island.open)
            tryCompare(island, "open", false)
        }
    }
}
