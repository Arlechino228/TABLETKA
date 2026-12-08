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
