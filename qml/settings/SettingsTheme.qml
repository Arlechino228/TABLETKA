import QtQuick

QtObject {
    property bool light: false
    property color accent: "#0a84ff"
    readonly property color canvas: light ? "#f5f5f8" : "#101726"
    readonly property color sidebar: light ? "#ececf1" : "#182337"
    readonly property color card: light ? "#ffffff" : "#1d2b40"
    readonly property color control: light ? "#ececf1" : "#26374e"
    readonly property color ink: light ? "#181820" : "#f7f7fa"
    readonly property color secondary: light ? "#525263" : "#b8c9e2"
    readonly property color line: light ? "#d9d9e3" : "#344861"
    readonly property color selection: Qt.tint(card, Qt.alpha(accent, light ? 0.13 : 0.23))
    readonly property color selectedText: light ? Qt.darker(accent, 1.65) : Qt.lighter(accent, 1.55)
    readonly property int radius: 17
    readonly property int spacing: 12
}
