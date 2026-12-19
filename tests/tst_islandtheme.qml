import QtQuick
import QtTest
import QtCore
import "../qml"
import "../qml/settings"
import "../qml/layouts"

Item {
    id: scene
    width: 900
    height: 600

    Component {
        id: themeComponent
        IslandTheme {
            store: QtObject {
                property string selected: "solid"
                property string overrides: "{}"
                property string presets: "[]"
                property string background: "{}"
                property string character: "{}"
            }
        }
    }

    Component {
        id: prefsComponent
        Prefs { location: "file:///tmp/tabletka-style-test-" + scene.testId + ".ini" }
    }
    Component {
        id: settingsComponent
        SettingsWindow { width: 860; height: 580 }
    }
    property string testId: Date.now() + "-" + Math.random()

    Component {
        id: surfaceComponent
        IslandSurface { width: 180; height: 32; moving: false }
    }

    Component {
        id: shellComponent
        ShellLayout {
            area: Qt.rect(0, 0, scene.width, scene.height)
            prefs: ({ layout: 0 })
            apps: [{id: "test", text: "A"}]
            status: [{id: "clock", text: "12:45"}]
        }
    }

    Component {
        id: gifComponent
        IslandGif {
            width: 160; height: 100
            config: ({ asset: "fixture", loop: false })
            library: QtObject {
                function source(asset) { return Qt.resolvedUrl("fixtures/island-animation.gif") }
            }
        }
    }

    TestCase {
        name: "IslandTheme"
        when: windowShown

        function test_appearance_gallery_and_selection() {
            const prefs = createTemporaryObject(prefsComponent, scene)
            const theme = createTemporaryObject(themeComponent, scene, { store: prefs.islandStyle })
            const settings = createTemporaryObject(settingsComponent, scene, { prefs: prefs, islandTheme: theme })
            verify(settings)
            const preview = findChild(settings,"scenePreview")
            mouseClick(findChild(settings,"compactScene-cosmos"))
            compare(preview.scene,"cosmos")
            mouseClick(findChild(settings,"expandedScene-hole"))
            compare(preview.scene,"hole")
            waitForRendering(settings)
            compare(prefs.islandStyle.compactScene,"cosmos")
            compare(prefs.islandStyle.expandedScene,"hole")
            mouseClick(findChild(settings,"compactScene-aurora"))
            compare(preview.scene,"aurora")
            waitForRendering(settings)
            for (const style of theme.styles) {
                const card = findChild(settings, "islandStyle-" + style.key)
                verify(card && card.visible)
                const flick = settings.activePage.contentItem
                const y = card.mapToItem(flick.contentItem, 0, 0).y
                flick.contentY = Math.max(0, Math.min(y - 20, flick.contentHeight - flick.height))
                waitForRendering(settings)
                mouseClick(card, card.width / 2, card.height / 2)
                compare(theme.key, style.key)
                verify(card.highlighted)
            }
            findChild(settings, "customGifSettings").expanded = true
            verify(findChild(settings, "chooseIslandGif-background").visible)
            verify(findChild(settings, "chooseIslandGif-character").visible)
            settings.destroy()
            wait(0)
        }

        function test_materials_across_shell_layouts_positions_and_sizes() {
            const theme = createTemporaryObject(themeComponent, scene)
            const surface = createTemporaryObject(surfaceComponent, scene)
            const shell = createTemporaryObject(shellComponent, scene)
            const positions = [0, 3, 6, 7]
            verify(theme && surface && shell)
            compare(theme.styles.length, 7)
            for (let layout = 0; layout < 5; ++layout) {
                shell.prefs = { layout: layout }
                for (const position of positions) {
                    shell.position = position
                    const rects = shell.inputRects
                    verify(rects.length > 0)
                    for (const style of theme.styles) {
                        theme.store.selected = style.key
                        shell.material = theme.material
                        surface.material = theme.material
                        surface.fill = theme.material.background
                        for (const height of [32, 360]) {
                            surface.height = height
                            surface.pill = position !== 0
                            verify(surface.r >= 0 && surface.r <= height / 2)
                            const fill = findChild(surface, "islandFill")
                            compare(fill.fillColor, Qt.color(style.background))
                        }
                        compare(shell.inputRects, rects)
                        compare(shell.style, layout)
                        compare(shell.position, position)
                    }
                }
            }
        }

        function test_presets_and_persistence() {
            let prefs = prefsComponent.createObject(scene)
            verify(prefs)
            let theme = themeComponent.createObject(scene, { store: prefs.islandStyle })
            theme.store.selected = "paper"
            theme.customize("ink", "#111222")
            theme.setAnimation("background", { asset: "keep", opacity: 40 })
            theme.setAnimation("character", { asset: "face", speed: 75 })
            theme.savePreset("Writing")
            theme.store.selected = "glass"
            theme.savePreset("Glass")
            prefs.islandStyle.sync()
            theme.destroy()
            prefs.destroy()
            wait(0)
            prefs = createTemporaryObject(prefsComponent, scene)
            theme = createTemporaryObject(themeComponent, scene, { store: prefs.islandStyle })
            compare(theme.key, "glass")
            compare(theme.presets.length, 2)
            theme.applyPreset(0)
            compare(theme.key, "paper")
            compare(theme.material.ink, "#111222")
            compare(theme.background.opacity, 40)
            compare(theme.character.speed, 75)
            theme.resetStyle()
            compare(theme.material.ink, "#27221c")
            theme.restore()
            compare(theme.key, "solid")
            compare(theme.background.asset, "")
            compare(theme.character.asset, "")
            compare(theme.presets.length, 2)
        }

        function test_gif_stops_on_final_frame_and_pauses_when_hidden() {
            const gif = createTemporaryObject(gifComponent, scene)
            verify(gif)
            tryCompare(gif, "ready", true)
            const movie = gif.children[0]
            compare(movie.frameCount, 3)
            tryCompare(movie, "currentFrame", 2)
            wait(270)
            compare(movie.currentFrame, 2)
            gif.config = { asset: "fixture", loop: true }
            tryVerify(() => movie.currentFrame !== 2)
            gif.display = false
            const frame = movie.currentFrame
            wait(270)
            compare(movie.currentFrame, frame)
        }
    }
}
