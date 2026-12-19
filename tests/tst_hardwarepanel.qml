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
                function setProfile(profile) { data = Object.assign({}, data, { profile }) }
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
            mouseClick(findChild(slot, "ctrlSection-1"))
            compare(slot.item.page, 1)
            tryVerify(() => panel.fitHeight > monitorHeight)
            const boost = findChild(slot, "ctrlCpuBoost")
            verify(!boost.checked)
            verify(!boost.enabled)
            const writableData = Object.assign({}, panel.hardwareBackend.data, {cpuPolicy: {boost: "0", helper: true}})
            panel.hardwareBackend.data = writableData
            verify(boost.enabled)
            mouseClick(boost)
            compare(panel.hardwareBackend.lastCpuSetting, ["boost", "1"])
            verify(!boost.checked)
            panel.hardwareBackend.data = Object.assign({}, writableData, { cpuPolicy: { boost: "1", helper: true } })
            verify(boost.checked)
            mouseClick(boost)
            compare(panel.hardwareBackend.lastCpuSetting, ["boost", "0"])
            const linuxMode = findChild(slot, "ctrlLinuxMode")
            compare(linuxMode.currentText, "Balanced")
            panel.powerBackend.activeProfile = "power-saver"
            tryCompare(linuxMode, "currentText", "Power Saver")
            compare(slot.item.profile, "quiet")
            mouseClick(findChild(slot, "ctrlProfile-performance"))
            compare(slot.item.profile, "performance")
            mouseClick(findChild(slot, "ctrlProfile-quiet"))
            compare(slot.item.profile, "quiet")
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
            mouseClick(findChild(slot, "ctrlSection-2"))
            compare(slot.item.page, 2)
            tryVerify(() => panel.fitHeight < stage.height)
            const graph = findChild(slot, "fanCurveGraph")
            tryCompare(graph, "serialized", "40c:50,80c:255")
            const cpuCard = findChild(slot, "fanSelect-cpu")
            const gpuCard = findChild(slot, "fanSelect-gpu")
            compare(cpuCard.rpm, 2300)
            compare(gpuCard.rpm, 2400)
            verify(graph.width > 350)
            mouseClick(gpuCard)
            compare(slot.item.fan, "gpu")
            tryCompare(graph, "serialized", "")
            mouseClick(cpuCard)
            compare(slot.item.fan, "cpu")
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

        function test_controls_scroll_on_short_and_narrow_screens() {
            const panel = createTemporaryObject(fixture, stage, { width: 560, availablePanelHeight: 238 })
            panel.toggleHardware()
            const slot = findChild(panel, "hardwareSlot")
            tryCompare(slot, "opacity", 1)
            const nav = findChild(slot, "ctrlSection-1")
            mouseClick(nav)
            compare(slot.item.page, 1)
            const scroll = findChild(slot, "ctrlScrollArea")
            const aura = findChild(slot, "ctrlAuraColor")
            tryVerify(() => scroll.contentHeight > scroll.height
                         && scroll.contentHeight >= aura.mapToItem(scroll.contentItem, 0, aura.height).y)
            verify(panel.fitHeight <= panel.availablePanelHeight + 1)
            scroll.contentY = scroll.contentHeight - scroll.height
            verify(aura.mapToItem(scroll, 0, aura.height).y <= scroll.height + 1)
            verify(nav.mapToItem(slot, 0, 0).y < scroll.mapToItem(slot, 0, 0).y)
            mouseClick(findChild(slot, "ctrlSection-2"))
            tryCompare(scroll, "contentY", 0)
            compare(slot.item.page, 2)
            panel.width = 824
            panel.availablePanelHeight = 700
            mouseClick(nav)
            tryVerify(() => scroll.contentHeight <= scroll.height + 1)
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
