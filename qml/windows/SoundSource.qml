import QtQuick

QtObject {
    property bool monitorMic: false
    property bool monitorOutput: false
    readonly property var outputs: []
    readonly property var inputs: []
    readonly property var apps: []
    readonly property var recorders: []
    readonly property var defaultInput: null
    readonly property var defaultOutput: null
    readonly property real micLevel: -1
    readonly property real outputLevel: -1
}
