import QtQuick
import QtCore
import "settings"
import "characters"
import "island"

Window {
    id: root
    title: "TABLETKA"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.NoDropShadowWindowHint
    color: "transparent"
    visible: initialized && !desktop.suspended && !smart.concealed
    SmartBehaviour { id: smart; objectName: "smart" }
    property alias benchmarkCharacter: prefs.character
    property int page: 0
    property bool expanded: false
    property int sampleMask: 0
    onSampleMaskChanged: { if(sampleMask) sampleTimeout.restart(); else sampleTimeout.stop() }
    Timer { id: sampleTimeout; interval: 15000; onTriggered: root.sampleMask=0 }
    property int effectLimit: 60
    readonly property int fps: Math.max(1,Math.min(prefs.animationRate,effectLimit))
    readonly property bool effects: !smart.retreat && !smart.passing && visible && !expanded && !vertical && moving
    CharacterWeatherController { id: climate }
    CharacterStateController { id: life }
    readonly property var notice: sampleMask&8 ? {type:"notification",icon:"bell",text:"Preview  ·  Mail   Alex  ·  Hello!"}
        : sampleMask&32 ? {type:"lock",icon:"lock",text:"Preview  ·  CAPS LOCK ON"} : events.current
    readonly property bool elastic: !vertical && prefs.compactAudio && prefs.effect===0
    readonly property bool preferencesActive: settings.visible && settings.visibility!==Window.Minimized && !desktop.suspended
    readonly property bool avatarActive: moving && prefs.character && prefs.avatar!==11 && prefs.profile!==2
    readonly property bool weatherActive: effects && ((climate.snow && prefs.snow) || (climate.rain && prefs.rain))
    readonly property string activity: {
        let state=desktop.status
        return desktop.activity(preferencesActive,life.listening,weatherActive,avatarActive)
    }
    readonly property int ambientMs: !moving ? 0 : weatherActive ? Math.ceil(1000/Math.min(fps,climate.snow?15:24)) :
        avatarActive && (!expanded || preferencesActive) ? (characters.idle ? 400 : preferencesActive ? 200 : 125) : 0
    onAmbientMsChanged: if(initialized) desktop.scheduleAmbient(ambientMs)
    property bool music: false
    property int section: 0
    property real corner: Math.min(targetWidth/2,targetHeight/2,vertical ? prefs.rounding : (1-reveal)*compactH/2+reveal*prefs.rounding)
    property bool divided: prefs.layout===2 && !banner && reveal<=0.01 && !(moving && prefs.compactAudio && life.level>0 && prefs.effect!==5)
    function updateShape() {
        if(initialized) {
            desktop.place(root,bounds,Math.min(corner,width/2,height/2),divided && smart.progress===0)
            if(smart.peeking) smart.sync()
        }
    }
    function scheduleShape() { if(initialized) Qt.callLater(root.updateShape) }
    onBoundsChanged: scheduleShape()
    onCornerChanged: scheduleShape()
    onDividedChanged: scheduleShape()
    readonly property bool quietCalendar: prefs.dnd
    readonly property bool privateCalendar: prefs.privateText
    property bool calendarEditing: false
    property bool dialogOpen: false

    property bool initialized: false
    // Linear phase lets a reversal retrace the same curve without resetting it.
    property real phase: 0
    function smooth(t) {
        let v=Math.max(0,Math.min(1,t))
        return v*v*(3-2*v)
    }
    readonly property real reveal: smooth(phase)
    readonly property real rise: smooth((phase-.065)/.935)
    readonly property real compactOpacity: 1-smooth(phase/.52)
    readonly property real homeOpacity: smooth((phase-.43)/.57)
    NumberAnimation { id: morph; target: root; property: "phase"; easing.type: Easing.Linear }
    function transition() {
        morph.stop()
        let end=expanded ? 1 : 0
        let ms=Math.round((moving && prefs.transitions && (!testing || interaction) ? (expanded ? prefs.expandDuration : prefs.collapseDuration)/prefs.speed : 0)*Math.abs(end-phase))
        if(ms<=0) phase=end
        else {
            morph.from=phase
            morph.to=end
            morph.duration=ms
            morph.start()
        }
    }
    onMovingChanged: if(initialized && !moving) transition()
    Timer {
        id: openTimer
        interval: prefs.hoverDelay
        onTriggered: if (!smart.blocked && desktop.underPointer(root) && root.visible) root.expanded=true
    }
    Timer {
        id: closeTimer
        interval: Math.max(16,prefs.collapseDelay)
        onTriggered: {
            if (root.calendarEditing) return
            if (desktop.pressed() || root.dialogOpen || (root.powerOpen && (networkService.busy || bluetoothService.busy))) closeTimer.restart()
            else if (!desktop.underPointer(root)) root.expanded=false
        }
    }
    Item {
        anchors.fill: parent
        z: 10
        HoverHandler {
        blocking: false
        onPointChanged: if(smart.protect) smart.checkPointer()
        enabled: !testing || interaction
        onHoveredChanged: {
            if (hovered) {
                smart.checkPointer()
                if(smart.blocked) return
                closeTimer.stop()
                if (!root.expanded && prefs.autoExpand && root.notice.type!=="update") {
                    if(root.phase>0) root.expanded=true
                    else openTimer.restart()
                }
            } else {
                openTimer.stop()
                if (root.expanded && prefs.autoExpand) closeTimer.restart()
            }
        }
    }
    }
    onRevealChanged: {
        if(reveal===1 && prefs.autoExpand && !testing && !desktop.underPointer(root)) closeTimer.restart()
        if(!testing && !expanded && phase>0 && prefs.autoExpand && desktop.underPointer(root)) Qt.callLater(root.resumeHover)
        if(reveal===0 && !expanded) { syncEvents(); if(!testing) { lyrics.suspend(); music=false; section=0 } }
    }
    onVisibleChanged: {
        if (!visible && !testing) Qt.callLater(root.collapseIfHidden)
    }
    onCalendarEditingChanged: if (!calendarEditing && expanded && prefs.autoExpand && !desktop.underPointer(root)) closeTimer.restart()
    onDialogOpenChanged: if (!dialogOpen && expanded && prefs.autoExpand) closeTimer.restart()
    function resumeHover() { if(!smart.blocked && visible && phase>0 && !expanded && !settings.visible && desktop.underPointer(root)) expanded=true }
    function collapseIfHidden() { if (!visible) expanded=false }
    function edgeCase(themeIndex,mask) {
        if(!testing) return
        prefs.style=themeIndex
        prefs.amplitude=10
        prefs.intensity=1.5
        prefs.weather=mask!==0
        sampleMask=mask
    }
    function preview(style, layout) { prefs.style = style; prefs.layout = layout; if(testing) prefs.avatar=(style+layout*7)%12 }
    Settings {
        id: prefs
        objectName: "preferences"
        category: testing ? "PreviewTest" : "Preferences"
        property int restoreKey: 0
        onRestoreKeyChanged: desktop.restoreKey(restoreKey)
        property int browserMode: 2
        property bool maxOnly: false
        property bool controlsOnly: true
        property bool clickHide: false
        property bool peekEnabled: true
        property int peekSize: 18
        property int hideMs: 300
        property bool showHidden: false
        property string appRules: "{}"
        property string browserNames: ""
        onBrowserNamesChanged: desktop.browsers(browserNames.split(",").filter(Boolean))
        property int style: 0
        property int pillWidth: 380
        property int pillHeight: 40
        property real speed: 1
        property bool transitions: true
        property bool follow: true
        property bool headphones: true
        property bool accessories: true
        property real avatarSize: 1
        property real avatarSpeed: 1
        property bool climateFx: true
        property bool snow: true
        property bool rain: true
        property real density: 1
        property real fall: 1
        property bool caps: true
        property bool num: true
        property bool scrollLock: true
        property bool apps: true
        property int animationRate: 60
        property int particleLimit: 24
        property bool gamingPause: true
        property int layout: 0
        property int edge: 0
        property int monitor: 0
        property int profile: 1
        property bool light: false
        property bool animations: true
        property bool privateText: true
        property bool dnd: false
        property bool character: true
        property bool chargeMotion: true
        property int eventStyle: 0
        property int eventTime: 3500
        property int priority: 0
        property bool deferred: false
        property bool holdPower: true
        property bool quickShutdown: true
        property int sampleSeconds: 5
        property bool batteryIcon: true
        property int avatar: 0
        property bool expressions: true
        property int effect: 0
        property bool compactAudio: true
        property bool expandedAudio: false
        property real intensity: 1
        property real gain: 2
        property real smoothing: 0.65
        property real amplitude: 6
        property color effectColor: "#55b7e9"
        property string audioInclude: ""
        property string audioExclude: ""
        onAudioIncludeChanged: reactive.rules(audioInclude,audioExclude)
        onAudioExcludeChanged: reactive.rules(audioInclude,audioExclude)
        property int audioFps: 30
        property bool reduced: false
        property bool weather: true
        property bool autoExpand: true

        property int hoverDelay: 100
        property int collapseDelay: 250
        property int expandDuration: 380
        property int collapseDuration: 320

        property color accent: "#55b7e9"
        property color custom: "#3d236e"
        property real alpha: 1
        property int rounding: 30
        property bool outline: false

        onProfileChanged: { desktop.configure(root.expanded,profile); if(root.initialized) root.powerMonitor() }
    }
    readonly property bool moving: prefs.animations && visible && effectLimit>0 && !prefs.reduced
    readonly property bool audioWanted: !smart.retreat && !smart.passing && visible && moving && !testing && !sampleMask && (expanded ? prefs.expandedAudio && prefs.effect!==5 : (prefs.compactAudio && prefs.effect!==5) || (prefs.character && prefs.avatar!==11 && (prefs.expressions || prefs.headphones)))
    readonly property bool watchAvatar: visible && moving && !expanded && prefs.character && prefs.avatar!==11 && (tracking || prefs.expressions)
    readonly property bool tracking: prefs.follow || !!(sampleMask&128)
    onTrackingChanged: if(initialized) characters.observe(watchAvatar,tracking,root)
    onWatchAvatarChanged: characters.observe(watchAvatar,root.tracking,root)
    function syncAudio() { reactive.configure(audioWanted,Math.min(fps,prefs.audioFps,prefs.profile===1 ? (preferencesActive ? 15 : 30) : fps),prefs.gain,prefs.smoothing) }
    onPreferencesActiveChanged: if(initialized) syncAudio()
    onFpsChanged: if(initialized) syncAudio()
    onAudioWantedChanged: syncAudio()
    Connections {
        target: prefs
        function onAvatarChanged() { characters.observe(root.watchAvatar,root.tracking,root) }
        function onGamingPauseChanged() { root.effectLimit=desktop.effectLimit(prefs.gamingPause) }
        function onAudioFpsChanged() { root.syncAudio() }
        function onGainChanged() { root.syncAudio() }
        function onSmoothingChanged() { root.syncAudio() }
    }
    readonly property var display: Qt.application.screens[prefs.monitor] || Qt.application.screens[0]
    readonly property bool vertical: prefs.layout===4 || (prefs.layout===1 && prefs.edge>=2)
    readonly property int side: prefs.layout===4 && prefs.edge<2 ? 2 : prefs.edge
    readonly property bool banner: !smart.retreat && visible && !expanded && !vertical && !!notice.type
    readonly property int resizeTime: initialized && moving && prefs.transitions && (!testing || interaction) ? 210/prefs.speed : 0
    readonly property int contentLimit: Math.min(display.width-32,prefs.pillWidth)
    property string testTitle: ""
    readonly property string trackTitle: testing ? testTitle : mediaService.data.playing ? mediaService.data.title || "" : ""
    property real measuredCompact: 160
    Binding { target: root; property: "measuredCompact"; when: !!islandLoader.item
        value: islandLoader.item ? islandLoader.item.implicitWidth : 160
        restoreMode: Binding.RestoreNone }
    property real adaptiveWidth: measuredCompact
    Behavior on adaptiveWidth {
        enabled: root.resizeTime>0 && root.visible && root.width>0 && !!islandLoader.item
        NumberAnimation { duration: root.resizeTime; easing.type: Easing.InOutCubic }
    }
    readonly property int compactW: vertical ? 66 : prefs.layout===1 ? display.width-32 :
        prefs.layout===2 && !banner ? 350 : Math.min(display.width-32,Math.ceil(Math.max(compactH,adaptiveWidth)))
    readonly property int compactH: vertical ? display.height-100 : prefs.layout===3 ? 52 : prefs.pillHeight
    readonly property int openW: Math.max(compactW,Math.min(860,display.width-32))
    readonly property int panelH: music ? 395 : section===6 ? 512 : section===7 ? 446 : section===8 ? 460 : 395
    readonly property int openH: Math.max(compactH,Math.min(panelH,display.height-84))
    readonly property int targetWidth: Math.round(compactW+(openW-compactW)*reveal)
    readonly property int targetHeight: Math.round(compactH+(openH-compactH)*rise)
    readonly property rect compactBounds: Qt.rect(
        display.virtualX+Math.round(side===2 ? 12 : side===3 ? display.width-compactW-12 : (display.width-compactW)/2),
        display.virtualY+Math.round(side===0 ? 10 : side===1 ? display.height-compactH-58 : (display.height-compactH)/2),
        compactW,compactH)
    readonly property rect bounds: {
        let t=smart.progress
        let w=Math.round(targetWidth+(smart.edgeWidth-targetWidth)*t)
        let h=Math.round(targetHeight+(smart.edgeHeight-targetHeight)*t)
        return Qt.rect(display.virtualX+Math.round(side===2 ? 12*(1-t) : side===3 ? display.width-w-12*(1-t) : (display.width-w)/2),
                       display.virtualY+Math.round(side===0 ? 10*(1-t) : side===1 ? display.height-h-58*(1-t) : (display.height-h)/2),w,h)
    }
    readonly property bool timerVisible: expanded && visible && !music && (section===0 || section===2) && countdown.running
    onTimerVisibleChanged: countdown.display(timerVisible)
    readonly property bool centerOpen: visible && expanded && !music && section===3
    function syncNotices(){ notices.configure(prefs.privateText,prefs.dnd || !prefs.apps,centerOpen) }
    onCenterOpenChanged: syncNotices()
    Connections {
        target: prefs
        function onPrivateTextChanged() { root.syncNotices() }
        function onAppsChanged() { root.syncNotices() }
        function onDndChanged() { root.syncNotices() }
    }
    property int controlPanel: 0
    readonly property bool servicesOpen: powerOpen && (!testing || controlsTest)
    function syncControls() {
        networkService.configure(servicesOpen,controlPanel===1)
        bluetoothService.configure(servicesOpen,controlPanel===2)
        audioMixer.configure(servicesOpen,controlPanel===3)
    }
    onServicesOpenChanged: syncControls()
    onControlPanelChanged: syncControls()
    readonly property bool powerOpen: visible && expanded && !music && section===6
    function powerMonitor() { batteryService.monitor(powerOpen,prefs.profile===2 ? Math.max(prefs.sampleSeconds,15) : prefs.sampleSeconds) }
    onPowerOpenChanged: { if(!powerOpen) controlPanel=0; powerMonitor() }
    readonly property int lockMask: testing || desktop.suspended || expanded ? 0 : (prefs.caps?1:0)+(prefs.num?2:0)+(prefs.scrollLock?4:0)
    onLockMaskChanged: events.watchLocks(lockMask)
    function syncEvents() { events.configure(desktop.suspended || root.expanded || root.phase>0,root.expanded || prefs.deferred,prefs.eventTime,prefs.priority) }

    Connections {
        target: prefs
        function onSampleSecondsChanged() { root.powerMonitor() }
        function onDeferredChanged() { root.syncEvents() }
        function onEventTimeChanged() { root.syncEvents() }
        function onPriorityChanged() { root.syncEvents() }
    }
    readonly property bool live: expanded && visible && (!testing || interaction)
    readonly property bool observeMedia: !smart.peeking && visible && (!testing || interaction)
    readonly property bool progressVisible: live && (music || section===0 || section===1)
    onObserveMediaChanged: if(initialized) mediaService.enable(progressVisible,observeMedia)
    onProgressVisibleChanged: if(initialized) mediaService.enable(progressVisible,observeMedia)
    onExpandedChanged: {
        desktop.configure(expanded,prefs.profile)
        transition()
    }
    Component.onCompleted: {
        desktop.configure(expanded,prefs.profile)
        effectLimit=desktop.effectLimit(prefs.gamingPause)
        desktop.browsers(prefs.browserNames.split(",").filter(Boolean))
        initialized=true
        desktop.scheduleAmbient(ambientMs)
        events.watchLocks(lockMask)
        syncNotices()
        syncEvents()
        characters.observe(watchAvatar,root.tracking,root)
        reactive.rules(prefs.audioInclude,prefs.audioExclude)
        syncAudio()
        updateShape()
        mediaService.enable(progressVisible,observeMedia)
        desktop.configureComposition(root)
        forecast.suspend(testing || desktop.suspended || !prefs.weather)
    }
    Connections {
        target: prefs
        function onWeatherChanged() { forecast.suspend(testing || desktop.suspended || !prefs.weather) }
    }
    Connections {
        target: desktop
        function onChanged() { root.effectLimit=desktop.effectLimit(prefs.gamingPause); root.syncEvents(); forecast.suspend(testing || desktop.suspended || !prefs.weather) }
        function onRestored() { smart.restore() }
        function onPreferences() {
            openTimer.stop()
            closeTimer.stop()
            root.expanded=false
            if (!settings.visible) desktop.position(settings,root)
            if (!settings.visible || settings.visibility===Window.Minimized) settings.showNormal()
            settings.raise()
            settings.requestActivate()
        }
    }
    Loader {
        id: islandLoader
        anchors.fill: parent
        active: (root.visible && !smart.peeking) || !root.initialized
        opacity: (1-root.smooth(smart.progress))*smart.fade
        enabled: !smart.retreat && !smart.passing
        sourceComponent: Island {
            opened: root.reveal>0.01
            columnMode: root.vertical
            onToggle: if (!prefs.autoExpand) root.expanded = !root.expanded
            onConfigure: desktop.preferences()
        }
    }
    MouseArea {
        anchors.fill: parent
        z: 11
        objectName: "updateAction"
        enabled: root.banner && root.notice.type==="update"
        cursorShape: Qt.PointingHandCursor
        onPressed: {
            root.page=6
            desktop.preferences()
            events.clear("update")
        }
    }
    Precipitation {}
    SettingsWindow { id: settings; onVisibleChanged: if(!visible) root.sampleMask=0; visible: testing && !interaction }
}
