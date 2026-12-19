import QtQuick
import "islandtheme.js" as T
import "logic.js" as L

QtObject {
    id: theme

    required property var store
    property var library: null
    property var legacy: null
    property bool systemLight: false
    property bool motionAllowed: true
    readonly property var styles: T.styles
    readonly property string key: T.style(store.selected).key
    readonly property var overrides: T.decode(store.overrides, ({}))
    readonly property var presets: T.decode(store.presets, [])
    readonly property var material: resolve(key)
    readonly property var background: T.animation(T.decode(store.background, ({})))
    readonly property var character: T.animation(T.decode(store.character, ({})))

    function resolve(style) {
        if (style !== "solid" || !legacy)
            return T.material(style, overrides[style])
        const light = legacy.theme === "light" || legacy.theme === "system" && systemLight
        const base = L.themeColors(light, legacy.color)
        return T.material(style, Object.assign({
            background: base.window, ink: base.windowText, accent: legacy.accent,
            opacity: L.islandOpacity(legacy.opacity, legacy.translucent), blur: legacy.translucent
        }, overrides[style]))
    }

    function customize(key, value) {
        const next = Object.assign({}, overrides)
        next[theme.key] = Object.assign({}, next[theme.key], { [key]: value })
        store.overrides = JSON.stringify(next)
    }

    function resetStyle() {
        const next = Object.assign({}, overrides)
        delete next[key]
        if (key === "solid" && legacy) {
            legacy.theme = "dark"
            legacy.color = ""
            legacy.accent = "#0a84ff"
            legacy.opacity = -1
            legacy.translucent = false
        }
        store.overrides = JSON.stringify(next)
    }

    function setAnimation(role, value) {
        store[role] = JSON.stringify(value)
    }

    function savePreset(name) {
        const label = name.trim().slice(0, 60)
        if (!label || presets.length >= 30 && !presets.some(item => item.name === label))
            return
        const next = presets.filter(item => item.name !== label)
        next.push({ name: label, key: key, material: Object.assign({}, material),
                    background: background, character: character })
        store.presets = JSON.stringify(next)
    }

    function applyPreset(index) {
        const item = presets[index]
        if (!item)
            return
        const next = Object.assign({}, overrides)
        next[item.key] = item.material
        store.overrides = JSON.stringify(next)
        setAnimation("background", item.background)
        setAnimation("character", item.character)
        store.selected = item.key
    }

    function renamePreset(index, name) {
        const label = name.trim().slice(0, 60)
        if (!label || !presets[index] || presets.some((item, i) => i !== index && item.name === label))
            return
        store.presets = JSON.stringify(presets.map((item, i) => i === index ? Object.assign({}, item, {name: label}) : item))
    }

    function removePreset(index) {
        store.presets = JSON.stringify(presets.filter((item, i) => i !== index))
    }

    function restore() {
        store.selected = "solid"
        resetStyle()
        setAnimation("background", T.animation())
        setAnimation("character", T.animation())
    }
}
