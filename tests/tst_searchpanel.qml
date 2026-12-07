import QtQuick
import QtTest
import "../qml"

TestCase {
    id: test
    name: "SearchPanel"
    when: windowShown
    width: 660
    height: 460

    QtObject {
        id: fake
        property var options: ({ columns: 3, iconSize: 24, closeOnLaunch: true })
        property var results: []
        property bool busy: false
        property string requestedCategory: ""
        signal launched()
        signal failure(string message)
        function query(text, category) { requestedCategory = category }
        function stop() {}
    }

    Component {
        id: component
        SearchPanel { width: test.width; height: test.height; backend: fake }
    }

    function test_keyboardNavigation() {
        const panel = createTemporaryObject(component, test, { backend: fake })
        const input = findChild(panel, "searchInput")
        verify(input)
        panel.focusInput()
        tryCompare(input, "activeFocus", true)
        keyClick(Qt.Key_Tab)
        compare(fake.requestedCategory, "Apps")

        fake.results = [
            { kind: "Calculator", id: "4", name: "4", description: "2+2" },
            { kind: "Calculator", id: "9", name: "9", description: "3*3" }
        ]
        keyClick(Qt.Key_Down)
        compare(panel.selected, 1)
        const copied = signalSpy.createObject(test, { target: panel, signalName: "copied" })
        keyClick(Qt.Key_Return)
        compare(copied.count, 1)
        compare(copied.signalArguments[0][0], "9")
        keyClick(Qt.Key_C, Qt.ControlModifier)
        compare(copied.count, 2)

        const closed = signalSpy.createObject(test, { target: panel, signalName: "closeRequested" })
        keyClick(Qt.Key_Escape)
        compare(closed.count, 1)
        copied.destroy()
        closed.destroy()
    }

    function test_powerActionRequiresConfirmation() {
        const panel = createTemporaryObject(component, test, { backend: fake })
        fake.results = [{ kind: "System", id: "shutdown", name: "Shutdown" }]
        const actions = signalSpy.createObject(test, { target: panel, signalName: "systemAction" })
        panel.focusInput()
        keyClick(Qt.Key_Return)
        compare(panel.confirmation.id, "shutdown")
        compare(actions.count, 0)
        keyClick(Qt.Key_Escape)
        tryVerify(() => panel.confirmation === null)
        compare(actions.count, 0)
        actions.destroy()
    }

    Component {
        id: signalSpy
        SignalSpy {}
    }
}
