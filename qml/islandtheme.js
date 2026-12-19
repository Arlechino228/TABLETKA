.pragma library

const styles = [
    { key: "solid", name: qsTr("Solid"), description: qsTr("The original black island."),
      background: "#000000", ink: "#ffffff", accent: "#0a84ff" },
    { key: "glass", name: qsTr("Glass"), description: qsTr("Frosted glass with a soft rim."),
      background: "#19233b", ink: "#f6fbff", accent: "#80caff", border: "#7398b9", thickness: 1, opacity: 76, blur: true },
    { key: "transparent", name: qsTr("Transparent"), description: qsTr("A thin outline over the desktop."),
      background: "#11141a", ink: "#ffffff", accent: "#8ee5ff", border: "#a8b8cd", thickness: 1, opacity: 18 },
    { key: "cyberpunk", name: qsTr("Cyberpunk"), description: qsTr("Neon trim and subtle scan lines."),
      background: "#1b1434", ink: "#e5ffff", accent: "#ff61c7", border: "#58dce9", thickness: 1, glow: 32, scan: true, font: "monospace" },
    { key: "paper", name: qsTr("Paper"), description: qsTr("Warm paper with a soft shadow."),
      background: "#f9f4e8", ink: "#27221c", accent: "#235ca2", border: "#d7cdb9", thickness: 1, shadow: 35 },
    { key: "terminal", name: qsTr("Terminal"), description: qsTr("Phosphor green on a dark console."),
      background: "#08140c", ink: "#a4ffad", accent: "#65f779", border: "#48a758", thickness: 1, radius: 5, font: "monospace" },
    { key: "animated", name: qsTr("Custom Animated"), description: qsTr("Local GIFs for the surface and character."),
      background: "#322953", ink: "#ffffff", accent: "#c5a5ff", border: "#8871bf", thickness: 1 }
]

function style(key) {
    return styles.find(item => item.key === key) || styles[0]
}

function material(key, overrides) {
    return Object.assign({ border: "#ffffff", thickness: 0, opacity: 100, radius: -1,
        blur: false, shadow: 0, glow: 0, scan: false, font: "", animate: true,
        speed: 100, contrast: 35 }, style(key), overrides)
}

function animation(values) {
    return Object.assign({ asset: "", opacity: 100, speed: 100, loop: true,
        size: 100, x: 0, y: 0, fit: 0 }, values)
}

function decode(value, fallback) {
    try {
        const decoded = JSON.parse(value)
        return decoded && typeof decoded === typeof fallback && Array.isArray(decoded) === Array.isArray(fallback)
            ? decoded : fallback
    } catch (error) {
        return fallback
    }
}
