import QtQuick
QtObject {
    readonly property color background: prefs.light ? "#f5f6f9" : "#101013"
    readonly property color sidebar: prefs.light ? "#e8eaf0" : "#1a1a1e"
    readonly property color card: prefs.light ? "white" : "#212126"
    readonly property color ink: prefs.light ? "#202126" : "#f4f4f6"
    readonly property color muted: prefs.light ? "#606575" : "#aaaab5"
    readonly property color line: prefs.light ? "#17000000" : "#17ffffff"
}
