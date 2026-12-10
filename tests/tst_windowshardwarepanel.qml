import QtQuick
import QtTest
import "../qml"

Item {
    width: 720
    height: 480

    Component {
        id: fixture
        WindowsHardwarePanel {
            width: 660
            availableHeight: 420
            backend: QtObject {
                property var data: ({
                    windows: true,
                    cpuFan: 0,
                    windowsPower: {
                        ac: { mode: "balanced", modeWritable: true, min: 5, max: 100, minWritable: true, maxWritable: true },
                        dc: { mode: "efficiency", modeWritable: false }
                    }
                })
                property bool busy: false
                property bool readOnly: false
                property bool readOnlyLocked: false
                property bool applyAtStartup: false
                property var automaticProfiles: ({})
                property var presets: []
                property string diagnostics: "WMI permission denied"
                property string lastResult: ""
                property string error: ""
                property var request: []
                function applyPower(source, values) { request = [source, values] }
            }
        }
    }

    TestCase {
        name: "WindowsHardwarePanel"
        when: windowShown

        function test_enumeratedBoostValues() {
            const panel = createTemporaryObject(fixture, parent)
            panel.backend.data = { windowsPower: { ac: {boost: 4, boostWritable: true, boostOptions: [0,2,4,6]} } }
            panel.advanced = true
            const picker = findChild(panel, "windowsBoost")
            tryVerify(() => picker.visible && picker.enabled)
            compare(picker.count, 4)
            compare(picker.currentIndex, 2)
            picker.activated(3)
            compare(panel.backend.request, ["ac", {boost: 6}])
            panel.backend.data = { windowsPower: { ac: {boost: 4, boostWritable: false, boostOptions: []} } }
            verify(!picker.enabled)
        }

        function test_firmwarePreviewNeverWrites() {
            const panel = createTemporaryObject(fixture, parent)
            panel.backend.data = { firmware: {performance: {reason:"Validation required"}, profiles: {
                balanced: {cpu: {graph:"30c:0,40c:25,50c:51,60c:76,70c:102,80c:153,90c:204,90c:204", valid:true, access:"read-only-factory"}}
            } } }
            const graph = findChild(panel, "cpuFactoryCurve")
            tryVerify(() => graph !== null && graph.visible)
            verify(!graph.editable)
            verify(!findChild(panel, "customFirmwareLimits").enabled)
            compare(panel.backend.request, [])
        }

        function test_missingTelemetryAndPermissions() {
            const panel = createTemporaryObject(fixture, parent)
            verify(panel !== null)
            compare(findChild(panel, "cpuFanSpeed").text, "0 RPM")
            compare(findChild(panel, "gpuFanSpeed").text, "N/A")
            verify(!findChild(panel, "chassisFanSpeed").visible)
            panel.advanced = true
            const mode = findChild(panel, "windowsPowerMode")
            tryVerify(() => mode.visible && mode.enabled)
            compare(mode.currentText, "Balanced")
            mode.activated(2)
            compare(panel.backend.request, ["ac", {"mode": "performance"}])
            panel.source = "dc"
            compare(mode.currentText, "Best power efficiency")
            verify(!mode.enabled)
            verify(!findChild(panel, "windowsBoost").visible)

            panel.source = "ac"
            panel.showDiagnostics = true
            compare(findChild(panel, "hardwareDiagnostics").text, "WMI permission denied")
            mouseClick(findChild(panel, "hardwareReadOnly"))
            verify(panel.backend.readOnly)
            panel.showDiagnostics = false
            verify(!mode.enabled)
        }
    }
}
