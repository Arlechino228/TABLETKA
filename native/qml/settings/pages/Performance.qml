import QtQuick
import "../components"
import "../../island"
import "../../themes"

Column {
    spacing: 14
    Card {
        Label { text: "Battery telemetry interval" }
        Choice { options: ["2 s","5 s","15 s","30 s"]; current: [2,5,15,30].indexOf(prefs.sampleSeconds); onPick: v=>prefs.sampleSeconds=[2,5,15,30][v] }
    }
    Card {
        SwitchRow { title: "Reduce motion"; checked: prefs.reduced; onToggle: prefs.reduced=!prefs.reduced }
        Label { text: "Audio analysis rate" }
        Choice { options: ["15 fps","30 fps","60 fps"]; current: [15,30,60].indexOf(prefs.audioFps); onPick: v=>prefs.audioFps=[15,30,60][v] }
        Label { text: "Current state   ·   "+root.activity }
        Label { id: usage; text: desktop.resources(); color: theme.muted }
        Timer { interval: 2000; repeat: true; running: true; onTriggered: usage.text=desktop.resources() }
        Choice { options: ["Maximum Quality","Balanced","Energy Saver","Gaming Priority"]; current: prefs.profile; onPick: v=>prefs.profile=v }
        Label { text: "Balanced allows up to 60 fps. Energy Saver pauses idle motion and caps effects at 20 fps. Fullscreen suspends the island in every profile."; color: theme.muted }
    }
    Card {
        Label { text: "Animation quality   ·   FPS" }
        Choice { options: [15, 30, 60]; current: [15, 30, 60].indexOf(prefs.animationRate); onPick: v=>prefs.animationRate=[15, 30, 60][v] }
        Label { text: "Particle quality   ·   maximum count" }
        Choice { options: [10, 24, 40]; current: [10, 24, 40].indexOf(prefs.particleLimit); onPick: v=>prefs.particleLimit=[10, 24, 40][v] }
        SwitchRow { title: "Suspend animations in Gaming Priority"; checked: prefs.gamingPause; onToggle: prefs.gamingPause=!prefs.gamingPause }
    }
}
