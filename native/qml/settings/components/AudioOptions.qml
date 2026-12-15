import QtQuick
Card {
    Label { text: "Music Reactive Effects"; font.bold: true }
    Choice { options: ["Elastic Audio Wave","Spectrum","Pulse","Liquid","Glow","Disabled","Spectrum bars"]; current: prefs.effect; onPick: v=>prefs.effect=v }
    SwitchRow { title: "Compact"; checked: prefs.compactAudio; onToggle: prefs.compactAudio=!prefs.compactAudio }
    SwitchRow { title: "Expanded"; checked: prefs.expandedAudio; onToggle: prefs.expandedAudio=!prefs.expandedAudio }
    Label { text: "Intensity" }
    Choice { options: ["Soft","Normal","Strong"]; current: [.5,1,1.5].indexOf(prefs.intensity); onPick: v=>prefs.intensity=[.5,1,1.5][v] }
    Label { text: "Sensitivity" }
    Choice { options: ["1×","2×","4×","8×"]; current: [1,2,4,8].indexOf(prefs.gain); onPick: v=>prefs.gain=[1,2,4,8][v] }
    Label { text: "Amplitude" }
    Choice { options: ["3 px","6 px","10 px"]; current: [3,6,10].indexOf(prefs.amplitude); onPick: v=>prefs.amplitude=[3,6,10][v] }
    Label { text: "Smoothing" }
    Choice { options: ["Fast","Balanced","Smooth"]; current: [.3,.65,.87].indexOf(prefs.smoothing); onPick: v=>prefs.smoothing=[.3,.65,.87][v] }
    Row {
        spacing: 10
        Repeater {
            model: ["#55b7e9","#77e5af","#ffad75","#efa6ef","#b89aff"]
            Rectangle {
                width: 26; height: 26; radius: 13; color: modelData; border.width: prefs.effectColor===color ? 2 : 0; border.color: theme.ink
                MouseArea { anchors.fill: parent; onClicked: prefs.effectColor=modelData }
            }
        }
    }
    Repeater {
        model: ["Include playback apps (.exe, comma separated)", "Exclude playback apps (.exe, comma separated)"]
        Column {
            width: parent.width; spacing: 5
            Label { text: modelData }
            Rectangle {
                height: 30; width: parent.width; radius: 8; color: theme.line
                TextInput {
                    anchors.fill: parent; anchors.margins: 6; clip: true; color: theme.ink
                    text: index ? prefs.audioExclude : prefs.audioInclude
                    onEditingFinished: if(index) prefs.audioExclude=text; else prefs.audioInclude=text
                }
            }
        }
    }
    Label { text: reactive.status+"   ·   Uses the default output when effects are active. Audio stays in memory."; color: theme.muted }
}
