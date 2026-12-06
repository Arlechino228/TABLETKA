import QtQuick
import Island

QtObject {
    id: sound
    property bool suspended: true
    property bool monitorMic: false
    property bool monitorOutput: false
    readonly property var outputs: WindowsAudio.outputs
    readonly property var inputs: WindowsAudio.inputs
    readonly property var apps: WindowsAudio.apps
    readonly property var recorders: []
    readonly property var defaultInput: WindowsAudio.defaultInput
    readonly property var defaultOutput: WindowsAudio.defaultOutput
    readonly property real micLevel: WindowsAudio.micLevel
    readonly property real outputLevel: WindowsAudio.outputLevel

    property Binding micBinding: Binding {
        target: WindowsAudio
        property: "monitorMic"
        value: sound.monitorMic && !sound.suspended
    }
    property Binding outputBinding: Binding {
        target: WindowsAudio
        property: "monitorOutput"
        value: sound.monitorOutput && !sound.suspended
    }
}
