import QtQuick
import QtTest
import "../qml"
import "../qml/layouts"

TestCase {
    id: test
    name: "IslandShell"
    width: 800
    height: 600
    when: windowShown
    visible: true

    Component {
        id: shellComponent
        ShellLayout {
            area: Qt.rect(12, 24, 720, 500)
            prefs: ({layout: 0})
            reducedMotion: true
            apps: [{name: "App", action: "running"}]
            status: [{name: "Clock", text: "12:00", action: "home"}]
        }
    }

    Component {
        id: islandComponent
        Island {
            open: true
            collapseDelay: 25
            x: 120
            y: 60
        }
    }

    function test_extendedPanelStaysOpenAfterPointerExit() {
        const island = createTemporaryObject(islandComponent, test, {autoCollapse: false})
        verify(island)
        mouseMove(island, 30, 30)
        mouseClick(island, 30, 30)
        mouseMove(test, 1, 1)
        wait(100)
        verify(island.open)
        island.autoCollapse = true
        tryCompare(island, "open", false)
    }

    function test_stylesAndEdges_data() {
        const rows = []
        for (const style of [0, 1, 2, 3, 4])
            for (const position of [0, 3, 6, 7])
                rows.push({tag: style + "-" + position, style, position})
        return rows
    }

    function test_stylesAndEdges(row) {
        const shell = createTemporaryObject(shellComponent, test, {prefs: {layout: row.style}, position: row.position})
        verify(shell)
        compare(shell.vertical, row.position >= 6)
        if (shell.vertical)
            verify(shell.height > shell.width)
        else
            verify(shell.width > shell.height)
        if (row.position === 0) compare(shell.y, 32)
        if (row.position === 3) compare(shell.y + shell.height, 516)
        if (row.position === 6) compare(shell.x, 20)
        if (row.position === 7) compare(shell.x + shell.width, 724)
        if (row.style === 1)
            compare(shell.length, (shell.vertical ? 500 : 720) - 16)
        if (row.style === 3)
            verify(shell.length <= ((shell.vertical ? 500 : 720) - 16) * 0.78)
        compare(shell.inputRects.length, shell.segmented ? (shell.vertical ? 3 : 2) : 1)
        shell.visible = false
        compare(shell.inputRects.length, 0)
    }
}
