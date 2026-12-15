import QtQuick
Item {
    property real phase: 0
    readonly property bool demoMusic: !!(root.sampleMask&4)
    Timer {
        running: life.demoMusic && root.effects
        interval: 1000/root.fps; repeat: true
        onTriggered: life.phase=(life.phase+interval*.009)%6.283185
    }
    readonly property real level: demoMusic ? .55+.4*Math.sin(phase) : reactive.level
    readonly property var spectrum: !root.visible || (root.expanded && !prefs.expandedAudio) ? [] : demoMusic ? Array.from({length:24},(_,i)=>.48+.45*Math.sin(phase+i*.74)) : reactive.bands
    readonly property bool audible: moving && level>.018
    property bool listening: false
    onAudibleChanged: {
        if(audible) { release.stop(); listening=true }
        else release.restart()
    }
    Timer { id: release; interval: 1750; onTriggered: life.listening=false }
    readonly property bool surprise: prefs.expressions && root.banner && (root.notice.type==="notification" || root.notice.type.startsWith("lock"))
    readonly property bool charging: !!(root.sampleMask&16) || chargingService.charging
    readonly property bool low: !charging && chargingService.percent>=0 && chargingService.percent<=15
    readonly property bool sleeping: !surprise && !listening && (!!(root.sampleMask&64) || (prefs.expressions && characters.idle))
    readonly property real bass: listening && spectrum.length ? Math.max(...spectrum.slice(0,9)) : 0
}
