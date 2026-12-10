import QtQuick
import QtTest
import "../qml"

TestCase {
    name: "WindowsPowerPanel"
    when: windowShown
    width: 650
    height: 640

    QtObject {
        id: mockPower
        property var actions: ["shutdown", "restart", "sleep", "hibernate", "lock", "logout"]
        property var profiles: []
        property string activeProfile: ""
        property string powerMode: ""
        property bool busy: false
        property string error: ""
        property var calls: []
        function perform(action, confirmed) { calls = calls.concat([{ action, confirmed }]) }
    }

    QtObject {
        id: mockBattery
        property int battery: -1
        property string batteryState: ""
        property int batteryMinutes: -1
        property real batteryWatts: -1
        property int batteryHealth: -1
        property int designCapacity: -1
        property int fullChargeCapacity: -1
    }

    PowerPanel {
        id: panel
        width: parent.width
        backend: mockPower
        battery: mockBattery
        windowsPower: true
    }

    function test_disruptiveActionsRequireConfirmation() {
        for (const action of ["shutdown", "restart", "sleep", "hibernate", "logout"]) {
            mockPower.calls = []
            const button = findChild(panel, "power-" + action)
            verify(button.enabled)
            button.click()
            compare(panel.pending, action)
            compare(mockPower.calls.length, 0)
            const confirm = findChild(panel, "power-confirm")
            verify(confirm.enabled)
            confirm.click()
            compare(mockPower.calls.length, 1)
            compare(mockPower.calls[0].action, action)
            verify(mockPower.calls[0].confirmed)
        }
    }
}
