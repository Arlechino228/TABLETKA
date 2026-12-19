import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Shapes
import QtQuick.Layouts
import "settings" as SettingsUI
import org.kde.kirigami as Kirigami
import "logic.js" as L
import "weather.js" as W

Item {
    id: island

    property var player: null
    // The position to show, counted on between the player's own updates.
    readonly property real livePosition: clock.value
    property bool animationsAllowed: true
    property bool effectsAllowed: true
    property bool updatesAllowed: true
    onUpdatesAllowedChanged: if (updatesAllowed) refreshGlance()
    readonly property LivePosition songClock: clock
    LivePosition { id: clock; player: island.player; active: island.updatesAllowed && (island.mode === "peek" || island.mode === "open" || island.wantsLyrics) }
    // Players to pick from in the Music tab (PlayerSource.choices), and the pick.
    property var playerChoices: []
    signal playerPicked(var p)
    // The player's cover as PlayerSource holds it; player.artUrl itself can blink out.
    property string artUrl: ""
    // The cover's colour (CoverColor), when there is one; music controls use musicTint.
    // Theme: light or dark colours for everything inside, and a see-through fill KWin blurs behind.
    property bool lightTheme: false
    // A background colour of the user's own (transparent for the theme's), how opaque the island
    // is (0..1), and whether KWin blurs what shows through.
    property color customColor: "transparent"
    property real fillOpacity: 1
    property bool blurBehind: false
    readonly property bool translucent: fillOpacity < 0.999
    property var visualTheme: null
    readonly property string skyScene: (open ? visualTheme?.store?.expandedScene : visualTheme?.store?.compactScene) || "default"
    property string settingsPerformanceState: ""
    readonly property var material: visualTheme && (visualTheme.key !== "solid" || visualTheme.overrides.solid)
        ? visualTheme.material : null
    readonly property var theme: {
        const colors = L.themeColors(lightTheme, material?.background ?? (customColor.a > 0 ? customColor : ""))
        return material ? Object.assign({}, colors, {
            windowText: material.ink, text: material.ink, brightText: material.ink
        }) : colors
    }
    // Dark text on a custom colour counts as the light look (it gets the faint edge too).
    readonly property bool lightLook: customColor.a > 0 ? theme.light === true : lightTheme
    palette.window: theme.window
    palette.windowText: theme.windowText
    palette.text: theme.text
    palette.placeholderText: theme.placeholderText
    palette.mid: theme.mid
    palette.base: theme.base
    palette.alternateBase: theme.alternateBase
    palette.button: theme.button
    palette.dark: theme.dark
    palette.brightText: theme.brightText
    // What the window's blur should cover: the island's shape while it's visible.
    readonly property real blurRadius: notch.r
    property var audioBands: []
    property var edgeEffects: null
    property bool liveEdge: true
    readonly property bool compactSpectrum: liveEdge && edgeMusicEnabled && effectsVisible
    readonly property bool wantsSpectrum: compactSpectrum || (liveEdge && playing
        && !character?.reducedMotion && character?.compactMotion !== false
        && settingsOpen && !!settingsLoader.item?.effectsPreviewVisible)
    // The current lyric line takes the title's place on the pill. wantsLyrics says when lyrics
    // are worth asking for; LyricsSource does the asking (and only then).
    property bool pillLyrics: true
    readonly property bool wantsLyrics: pillLyrics && playing && mode === "compact" && activity === "music"
    readonly property bool showsLyricLine: wantsLyrics && lyrics !== null && lyrics.state === "synced"
    readonly property string pillLyric: showsLyricLine ? L.lyricTextAt(lyrics.lines, clock.value / 1000) : ""
    // The line's own width, so the pill can grow to fit it rather than scroll it.
    readonly property real compactPillWidth: {
        if (!musicSummary)
            return compactWidth + indicatorWidth + characterWidth
        const left = musicRow.implicitWidth + musicRow.anchors.leftMargin + (leftSummary.visible ? 12 + leftSummary.implicitWidth : 0)
        const available = parent?.width > 0 ? parent.width - 20 : 880
        return Math.max(0, Math.min(Math.max(musicWidth, left + compactRightWidth + characterWidth + (hasCharacter ? 12 : 0)), available))
    }
    property bool coverTinted: false
    property color coverTint: "transparent"
    readonly property color musicTint: coverTinted ? coverTint : palette.accent
    Behavior on coverTint { ColorAnimation { duration: 400 } }
    property var timer: null
    property var weather: null
    property var wifiBackend: null
    signal cityPicked(var place)
    property var calendar: null
    property var sound: null
    property var clipboard: null
    property var notes: null
    property var lyrics: null
    // Holiday calendar (CalendarSource) for the panel's calendar and Up next.
    property var holidays: null
    property bool observances: true
    // NotificationHistory for the Notifications tab, and its new count for the tab's badge.
    property var history: null
    property int newNotifications: 0
    readonly property bool musicSummary: mode === "compact" && activity === "music" && player !== null
    readonly property bool showHistoryChip: (musicSummary || mode === "idle" && idleMode === "glances") && newNotifications > 0
    readonly property bool compactSummary: musicSummary
        || mode === "idle" && idleMode === "glances" && (glance.kind === "clock" || glance.kind === "none")
    readonly property bool minimalFace: compactLayout === "minimal"
    readonly property bool fitClock: compactSummary && !musicSummary && leftSummary.visible && hasCharacter
    readonly property real clockEdge: leftSummary.anchors.leftMargin + leftSummary.implicitWidth
    readonly property real fittedWidth: Math.max(idleWidth, clockEdge + characterWidth + compactRightWidth + 2 * Math.max(5, itemSpacing))
    readonly property real faceCenter: miniCollapsed ? width / 2 : musicSummary ? width - compactRightWidth - 10 - (characterWidth - 8) / 2
        : fitClock ? (clockEdge + width - compactRightWidth) / 2
        : compactSummary ? width / 2 : width - 8 - characterWidth / 2 + 4
    readonly property real compactRightWidth: 12
        + (historyChip.visible ? historyChip.width + (weatherSummary.visible || showIndicators ? 6 : 0) : 0)
        + (weatherSummary.visible ? weatherSummary.implicitWidth + (showIndicators ? 6 : 0) : 0)
        + (showIndicators ? indicators.implicitWidth : 0)
    readonly property real historyChipWidth: showHistoryChip ? historyChip.width + 8 : 0
    signal notificationsLeft()
    property string extraTool: "clipboard"
    // The clipboard and notes tabs need typing; the rest of the time the island never takes the keyboard.
    readonly property bool wantsKeyboard: open && (searchOpen || settingsOpen || (panelLoader.item !== null && (panelLoader.item.wantsKeyboard || openedByKeyboard)))
    property bool systemControls: true
    property real maxExpandedHeight: Infinity
    property real maxExpandedWidth: 860
    property real maxCompactWidth: Infinity
    property string compactLayout: "centered"
    property bool open: false
    property bool settingsOpen: false
    property var searchBackend: null
    property string searchShortcut: ""
    property bool searchOpen: false
    property bool searchPreviousOpen: false
    signal searchRequested()
    signal searchSystemAction(string action)

    function showSearch() {
        searchPreviousOpen = open
        searchOpen = true
        open = true
    }

    function closeSearch() {
        if (!searchOpen)
            return
        searchOpen = false
        open = searchPreviousOpen
        if (settingsOpen && settingsLoader.item)
            settingsLoader.item.forceActiveFocus()
        else if (open && panelLoader.item)
            panelLoader.item.focusTab()
    }

    function openSearchTool(tool) {
        settingsOpen = false
        requestedTab = tool === "calendar" || tool === "hardware" || tool === "power" ? "home" : tool
        open = true
        if (panelLoader.item) {
            panelLoader.item.tab = requestedTab
            if (tool === "hardware" && !panelLoader.item.hardwareActive)
                panelLoader.item.toggleHardware()
            else if (tool === "power" && !panelLoader.item.powerActive)
                panelLoader.item.togglePower()
            else
                panelLoader.item.focusTab()
        }
    }

    readonly property int searchWidth: searchBackend?.options.size === 3 ? searchBackend.options.width
                                       : [520, 680, 840][searchBackend?.options.size ?? 1]
    readonly property int searchHeight: searchBackend?.options.size === 3 ? searchBackend.options.height
                                        : [340, 470, 620][searchBackend?.options.size ?? 1]
    property var settingsPrefs: null
    property var settingsCalendar: null
    property var settingsAppConfig: null
    property var settingsBlur: null
    property var settingsSmart: null
    property var settingsUpdater: null
    property string shortcutStatus: ""
    property bool browserSession: false
    readonly property bool browserFace: browserSession && miniCollapsed
    property bool smartMini: false
    property real smartMinimumHeight: 0
    property real smartMinimumWidth: 0

    property int settingsStartPage: 0

    function showSettings(page = 0) {
        if (!settingsPrefs)
            return
        settingsStartPage = page
        settingsOpen = true
        open = true
    }

    function backFromSettings() {
        settingsOpen = false
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    readonly property bool hovered: hover.hovered
    // Not named `state`: Item already has a `state` property.
    readonly property bool timerActive: timer !== null && (timer.running || timer.paused)
    property bool showCompactMedia: true
    readonly property var activities: L.activities(showCompactMedia && island.playing, timerActive, jobs.count > 0)
    property int current: 0
    readonly property string activity: activities.length > 0 ? activities[current % activities.length] : ""
    property int cycleInterval: 6000
    property int swipeHold: 15000
    property int idleWidth: 180
    property int compactWidth: 260
    property int barHeight: 32
    property int musicWidth: 0
    property int musicHeight: 0
    property int expandedWidth: 860
    property int expandedHeight: 580
    property bool customExpandedHeight: false
    property int itemSpacing: 6
    property int iconSize: 15
    property int textSize: 12
    property int openingDelay: 110
    property int expandDuration: 240
    property int shrinkDuration: 240
    property int hoverSensitivity: 100
    property int motionIntensity: 100
    readonly property int morphDuration: character?.reducedMotion || motionIntensity === 0 ? 0
        : searchOpen ? searchBackend.options.animation : (open ? expandDuration : shrinkDuration)
    readonly property var morphCurve: [0.20, Math.min(1, motionIntensity / 100), 0.30, 1, 1, 1]
    property int cornerRadius: 12
    property int earSize: 8
    // Floating capsule instead of a notch joined to the top edge.
    property bool pill: false
    // Follows the notch/pill morph, so the gap from the screen edge opens with it.
    readonly property real pillAmount: notch.p
    property bool openOnHover: false
    property bool openedByHover: false
    property bool hoverBlocked: false
    property var weatherEffects: null
    readonly property string weatherKind: {
        if (!weatherEffects?.effects)
            return ""
        const kind = W.effectKind(weather)
        if ((kind === "snow" && !weatherEffects.snowEffect)
                || (kind === "rain" && !weatherEffects.rainEffect))
            return ""
        return kind
    }
    readonly property bool compactWeather: mode === "idle" || mode === "compact"
    property bool keepWhileInteracting: true
    property bool autoCollapse: true
    property int collapseDelay: -1
    readonly property bool interactionHeld: searchOpen || settingsOpen || !!panelLoader.item?.systemInteracting
                                            || !!panelLoader.item?.hardwareInteracting
                                            || !!panelLoader.item?.pointerHeld
                                            || keepWhileInteracting && !!panelLoader.item?.typing
    readonly property bool hardwareOperationPending: !!(panelLoader.item && panelLoader.item.hardwareActive && island.hardwareBackend?.busy)
    readonly property string characterStyle: character?.style || "eyes"
    readonly property bool characterAnimationAllowed: animationsAllowed && characterShown && !character?.reducedMotion
                                                      && (open || character?.compactMotion !== false)
    readonly property bool characterMotion: characterAnimationAllowed && !userIdle
    property var character: null
    property point desktopCursor: Qt.point(0, 0)
    property bool desktopCursorAvailable: false
    readonly property bool hasCharacter: character !== null && character.enabled
    readonly property real characterScale: Math.min(
        (Math.max(20, Math.min(54, character?.size ?? 30))) / 30,
        (compactHeight - 4) / 22)
    readonly property real characterWidth: hasCharacter
        ? (characterStyle === "eyes" ? eyes.width : alternateFace.width) + 8 : 0
    readonly property bool characterShown: hasCharacter && visible && !tucked && !hiddenByUser
        && (mode === "idle" || mode === "compact" || mode === "alert")
    readonly property bool tracksCursor: characterMotion && character.sensitivity > 0
    readonly property bool characterWantsLevel: characterMotion && playing && !!character.music
    property real musicMotion: characterWantsLevel && sound ? Math.max(0, Math.min(1, sound.outputLevel ?? 0)) : 0
    Behavior on musicMotion {
        enabled: island.characterWantsLevel
        NumberAnimation { duration: 85; easing.type: Easing.OutQuad }
    }
    readonly property bool edgeMusicEnabled: playing && activity === "music" && !tucked && !userIdle
        && !character?.reducedMotion && character?.compactMotion !== false
    readonly property int compactHeight: activity === "music" && musicHeight > 0 ? musicHeight : barHeight
    readonly property bool effectsVisible: (mode === "idle" || mode === "compact" || height < compactHeight + 14)
                                              && !tucked && !tourActive && !alert && !menuOpen


    function reactToNotification() {
        if (characterShown && character.notifications)
            (characterStyle === "eyes" ? eyes : alternateFace).react("surprised")
    }
    function reactToPower(plugged) {
        if (characterShown)
            (characterStyle === "eyes" ? eyes : alternateFace).react(plugged ? "happy" : "surprised")
    }
    // Running jobs as JobsModel.summary gives them: { shown, count, percent }.
    property var jobs: ({ shown: [], count: 0, percent: 0 })
    // At most 4 rows when pointed at; past that, 3 rows and a "+N more" row.
    readonly property int jobRows: Math.min(jobs.count, 4)
    property bool panelTime: true
    property bool panelDate: true
    property var now: () => new Date()
    property int battery: -1
    property bool charging: false
    // For the battery ring's tooltip.
    property string batteryState: ""
    property int batteryMinutes: -1
    property var hardwareBackend: null
    property var powerBackend: null
    property var batteryBackend: null
    // "glances", "animation" or "nothing".
    property string idleMode: "glances"
    property var glances: ({ events: true, battery: true, time: true, weather: true, updates: false })
    // Repo packages waiting for an update; -1 while unknown. updatePackages lists them.
    property int updates: -1
    property var updatePackages: []
    // Connected Bluetooth devices (BluetoothWatcher.devices).
    property var btDevices: []
    signal upgradeRequested()
    // A file URL, or "builtin:<name>" for one of IdleArt's animations.
    property string idleAnimation: "builtin:aurora"
    property bool animateOnHoverOnly: true
    // Nobody is using the computer, so nobody is watching the animation.
    property bool userIdle: false
    property int glanceTick: 0
    readonly property var glance: {
        // Read only so refreshGlance() re-evaluates this binding.
        glanceTick
        const next = calendar && calendar.upNext ? calendar.upNext(1) : []
        return L.idleGlance({
            now: now(), show: glances, event: next.length ? next[0] : null,
            battery: battery, charging: charging,
            temperature: weather ? weather.temperature : NaN, updates: updates, devices: btDevices
        })
    }
    function refreshGlance() { glanceTick++ }
    // Bring the app forward (its window showing the site, for a browser), starting it if it isn't open.
    signal notificationClicked(string desktopEntry, string origin)
    // First-run tour: a card per step of L.TOUR, until finished or skipped.
    property bool tourActive: false
    property int tourStep: 0
    signal tourFinished()
    function startTour() {
        open = false
        menuOpen = false
        tourStep = 0
        tourActive = true
    }
    function nextTourStep() {
        if (tourStep + 1 < L.TOUR.length) {
            tourStep++
        } else {
            tourActive = false
            tourFinished()
        }
    }
    function skipTour() {
        tourActive = false
        tourFinished()
    }

    // Right-click menu. Its timer rows start the timer here; the rest go out as menuAction(key).
    property bool menuOpen: false
    property bool dnd: false
    // Folded into a sliver at the top edge, like behind a full-screen app, until shown again.
    property bool hiddenByUser: false
    readonly property var menuRows: L.pillMenu({ dnd: dnd, hidden: hiddenByUser })
    signal menuAction(string key)
    // For `--trace`: a press on the pill, and the panel finished building.
    signal pressedForTrace()
    signal panelReady()
    function pickMenu(key, minutes) {
        menuOpen = false
        if (key === "timers") {
            if (timer)
                timer.start(minutes)
            return
        }
        menuAction(key)
    }
    // One of a notification's own actions: a button on its alert, or "default" for a click on it.
    signal notificationAction(int serverId, string key, string desktopEntry, string origin)
    // Scrolling up or down over the closed pill: steps of 5% speaker volume, positive is louder.
    signal volumeStep(int steps)
    signal linkRequested(string url)

    // A short alert (volume, notification, device, charger, colour) that takes over the closed pill.
    property var alert: null
    function showAlert(a, ms) {
        sliverWidth = L.alertSize(a.kind, barHeight, cornerRadius, a).w * 0.4
        alert = a
        if (a.kind === "notification")
            reactToNotification()
        alertTimer.interval = ms
        alertTimer.restart()
    }
    // Opened with Meta+N: the pointer is usually elsewhere, so hover-out only closes it once
    // the pointer has been on the panel (touched).
    property bool openedByKeyboard: false
    property bool touched: false
    // Opens straight to a tab from a shortcut (clipboard history), or closes when it's showing.
    function openTabFromKeyboard(tab) {
        if (open && !settingsOpen && panelLoader.item && panelLoader.item.tab === tab) {
            open = false
            return
        }
        settingsOpen = false
        openedByKeyboard = true
        requestedTab = tab
        if (open && panelLoader.item)
            panelLoader.item.tab = tab
        open = true
        if (panelLoader.item)
            panelLoader.item.focusTab()
    }
    function toggleFromKeyboard() {
        if (open) {
            open = false
            return
        }
        openedByKeyboard = true
        open = true
    }
    function greet(expression) {
        if (characterMotion && (character?.intensity ?? 100) > 0)
            (characterStyle === "eyes" ? eyes : alternateFace).react(expression)
    }
    onPlayingChanged: if (playing && character?.music) greet("happy")
    onTimerActiveChanged: if (timerActive) greet("surprised")
    onWeatherKindChanged: if (weatherKind && character?.weather) greet("surprised")
    onHoveredChanged: {
        if (hovered) greet("happy")
        if (!hovered)
            hoverBlocked = false
        else if (open)
            touched = true
    }
    onOpenChanged: {
        if (!open) {
            searchOpen = false
            settingsOpen = false
            openedByKeyboard = false
            openedByHover = false
            hoverBlocked = hovered
            touched = false
        }
        if (open) {
            alert = null
            menuOpen = false
        } else {
            requestedTab = ""
            if (flyer.visible)
                landCover()
        }
    }
    Timer {
        id: alertTimer
        // A notification stays while the pointer is on it.
        onTriggered: island.hovered && island.alert && island.alert.kind === "notification" ? restart() : island.alert = null
    }

    property var micApps: []
    property var cameraApps: []
    // File URLs dropped on the island, held until dragged out or removed.
    property var shelf: []
    property var colors: []
    signal colorPickRequested()
    signal copyRequested(string text)
    property string requestedTab: ""
    function addToShelf(urls) {
        shelf = shelf.concat(urls.filter(u => !shelf.includes(u)))
        extraTool = "shelf"
        requestedTab = "shelf"
        open = true
        if (panelLoader.item)
            panelLoader.item.tab = "shelf"
    }
    readonly property bool showIndicators: micApps.length > 0 || cameraApps.length > 0 || shelf.length > 0
    readonly property real indicatorWidth: showIndicators ? indicators.implicitWidth + 10 : 0
    readonly property bool cyclePaused: swipePause.running
    property int wheelAccum: 0
    property bool swipeUsed: false
    readonly property string mode: L.islandState(activities.length > 0, hovered && !browserSession && !openOnHover, open, alert !== null, menuOpen, tourActive)
    readonly property bool playing: player !== null && player.playbackStatus === L.Status.Playing

    readonly property var sizes: ({
        idle: { w: fitClock ? fittedWidth : Math.max((idleMode !== "glances" ? idleWidth
                    : glance.kind === "event" ? Math.max(idleWidth, glance.link ? 290 : 230)
                    : glance.kind === "deviceLow" ? Math.max(idleWidth, 230) : idleWidth)
                    + indicatorWidth + historyChipWidth + characterWidth,
                    compactSummary && !musicSummary
                        ? 2 * Math.max(leftSummary.visible ? leftSummary.implicitWidth + 18 : 0, compactRightWidth)
                          + characterWidth : 0), h: barHeight, r: cornerRadius },
        compact: { w: compactPillWidth, h: compactHeight, r: cornerRadius },
        // Music is wider for its previous / play-pause / next buttons.
        peek: activity === "jobs" ? { w: 360, h: 22 + jobRows * 42, r: 20 } : { w: activity === "music" ? 390 : 330, h: 60, r: 20 },
        // 14 + 18: panelLoader's top and bottom margins.
        tour: { w: 420, h: 116, r: 26 },
        menu: { w: 290, h: 16 + menuRows.length * 36, r: 22 },
        open: searchOpen ? { w: Math.min(searchWidth, maxExpandedWidth), h: Math.min(searchHeight, maxExpandedHeight), r: 30 }
                         : { w: Math.min(settingsOpen ? Math.max(580, expandedWidth) : expandedWidth, maxExpandedWidth),
            h: Math.min(maxExpandedHeight, settingsOpen ? Math.max(420, expandedHeight)
                : customExpandedHeight ? expandedHeight
                : panelLoader.item && panelLoader.item.fitHeight > 0 ? panelLoader.item.fitHeight + 32 : 420), r: 30 }
    })
    // Behind a full-screen app the pill folds into a sliver at the top edge; an alert grows out of it.
    property bool coveredByFullScreen: false
    property real sliverWidth: 120
    readonly property bool tucked: (coveredByFullScreen || hiddenByUser) && (mode === "idle" || mode === "compact" || mode === "peek")
    readonly property var size: {
        if (mode === "alert") {
            if (!alert) return sizes.idle
            const base = L.alertSize(alert.kind, barHeight, cornerRadius, alert)
            return { w: base.w + (characterShown ? characterWidth : 0), h: base.h, r: base.r }
        }
        return tucked ? { w: sliverWidth, h: 0, r: 6 } : sizes[mode]
    }
    // In front of the full-screen app while it has something to show, until it has folded away.
    readonly property bool wantsFront: coveredByFullScreen && (open || alert !== null || height > 0.5)
    // Where the island sits in its parent; the window's input region must track position too, not just size.
    readonly property rect inputRect: Qt.rect(x, y, width, height)

    readonly property bool miniCollapsed: smartMini && (mode === "idle" || mode === "compact" || mode === "peek")
    width: Math.min(browserFace ? Math.max(30, characterWidth) : miniCollapsed ? 88 : Math.max(size.w, smartMinimumWidth), maxCompactWidth)
    height: tucked ? 0 : miniCollapsed ? Math.min(30, size.h) : Math.max(size.h, smartMinimumHeight)
    // Tucked behind a full-screen app the pill is a zero-height sliver; its contents mustn't spill out.
    clip: tucked || miniCollapsed

    // Keep both axes in step so hit targets are settled when the morph finishes.
    Behavior on width {
        enabled: island.updatesAllowed
        NumberAnimation {
            duration: island.morphDuration
            easing.type: island.tucked ? Easing.InCubic : Easing.BezierSpline
            easing.bezierCurve: island.morphCurve
        }
    }
    Behavior on height {
        enabled: island.updatesAllowed
        NumberAnimation {
            duration: island.morphDuration
            easing.type: island.tucked ? Easing.InCubic : Easing.BezierSpline
            easing.bezierCurve: island.morphCurve
        }
    }

    // The position timer only runs while playing, so fetch once on open.
    onModeChanged: {
        if (updatesAllowed && (mode === "open" || mode === "peek") && player && player.updatePosition)
            player.updatePosition()
        // Whether the cover was on the pill just before the panel opened, for its flight in.
        if (mode !== "open" && mode !== "alert") {
            musicWasShown = musicShown
            musicCoverWasCompact = mode === "compact"
        }
    }

    function step(dir) {
        if (activities.length > 1)
            current = ((current + dir) % activities.length + activities.length) % activities.length
    }

    HoverHandler { id: hover; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad | PointerDevice.Stylus }

    CharacterEyes {
        id: eyes
        objectName: "characterEyes"
        z: 1
        settings: island.character ?? ({ eyeSize: 11, spacing: 6, speed: 100, color: "#ffffff" })
        visible: island.characterShown && !managedFace.ready && characterGif.status !== AnimatedImage.Ready && island.characterStyle === "eyes"
        sizeScale: island.characterScale
        motionEnabled: island.characterAnimationAllowed
        intensity: (island.character?.intensity ?? 100) / 100
        x: island.faceCenter - width / 2
        y: (island.height - height) / 2 + island.musicMotion * 1.8
        width: implicitWidth * island.characterScale
        height: implicitHeight * island.characterScale
        awake: !island.userIdle
        curious: island.hovered
        charging: island.charging && island.character?.charging !== false
        weatherKind: island.weatherKind
        weatherCode: island.weather?.ok === false ? -1 : (island.weather?.code ?? -1)
        level: island.characterWantsLevel && island.sound ? island.sound.outputLevel : -1
        gaze: island.characterGaze
    }

    IslandGif {
        id: managedFace
        z: 2
        width: Math.max(0, island.characterWidth - 8)
        height: Math.max(0, island.compactHeight - 4)
        x: island.faceCenter - width / 2
        y: (island.height - height) / 2
        config: island.visualTheme?.character ?? null
        library: island.visualTheme?.library ?? null
        display: island.characterShown && island.updatesAllowed
        moving: island.characterMotion && island.visualTheme?.motionAllowed === true
        visible: display && ready
    }

    AnimatedImage {
        id: characterGif
        z: 2
        width: island.characterWidth - 8
        height: Math.max(0, island.compactHeight - 4)
        x: island.faceCenter - width / 2
        y: (island.height - height) / 2
        fillMode: Image.PreserveAspectFit
        source: !managedFace.ready && island.characterShown && island.updatesAllowed ? (island.character?.gif ?? "") : ""
        visible: status === AnimatedImage.Ready
        cache: false
        playing: visible && island.characterMotion
    }

    readonly property point characterGaze: {
            if (!island.tracksCursor)
                return Qt.point(0, 0)
            const strength = Math.min(1, island.character.sensitivity / 100) * (island.character.intensity ?? 100) / 100
            if (island.hovered) {
                const point = hover.point.position
                return Qt.point(Math.max(-4, Math.min(4, (point.x - island.faceCenter) / 14)) * strength,
                                Math.max(-3, Math.min(3, (point.y - island.height / 2) / 5)) * strength)
            }
            if (!island.desktopCursorAvailable)
                return Qt.point(0, 0)
            const point = island.desktopCursor
            return Qt.point(Math.max(-4, Math.min(4, (point.x - island.x - island.faceCenter) / 130)) * strength,
                            Math.max(-3, Math.min(3, (point.y - island.y - island.height / 2) / 110)) * strength)
    }

    Text {
        anchors.centerIn: parent
        visible: island.browserFace && !island.hasCharacter
        text: "••"
        font.bold: true
        color: "#ffffff"
        style: Text.Outline
        styleColor: "#354057"
    }

    // Sub-pixel ambient motion shares a clock. Gestures and audio keep native timing.
    Timer {
        id: ambient
        interval: 33
        repeat: true
        running: island.visible && island.updatesAllowed && !island.userIdle
            && (airFx.moving || (alternateFace.visible && alternateFace.moving && alternateFace.intensity > 0))
        property double elapsed: 0
        property double lastTick: 0
        onRunningChanged: lastTick = Date.now()
        onTriggered: {
            const now = Date.now()
            elapsed += Math.max(0, Math.min(100, now - lastTick))
            lastTick = now
        }
    }

    IslandCharacter {
        id: alternateFace
        ambientMs: ambient.elapsed
        objectName: "islandCharacter"
        z: 1
        visible: island.characterShown && !managedFace.ready && characterGif.status !== AnimatedImage.Ready && island.characterStyle !== "eyes"
        style: island.characterStyle
        gaze: island.characterGaze
        asleep: island.userIdle && !!island.character?.sleep
        moving: island.characterAnimationAllowed && (!island.userIdle || asleep)
        speed: Math.max(.5, (island.character?.speed ?? 100) / 100)
        intensity: (island.character?.intensity ?? 100) / 100
        level: island.musicMotion
        eyeSize: island.character?.eyeSize ?? 11
        eyeSpacing: island.character?.spacing ?? 6
        eyeColor: island.character?.alternateEyeColor || "transparent"
        bodyColor: island.character?.bodyColor || "transparent"
        weatherKind: island.compactWeather && island.character?.weather !== false ? island.weatherKind : ""
        wet: weatherKind !== ""
        charging: island.charging && island.character?.charging !== false
        width: implicitWidth * island.characterScale
        height: implicitHeight * island.characterScale
        x: island.faceCenter - width / 2
        y: (island.height - height) / 2
    }

    CharacterWeather {
        objectName: "characterWeather"
        parent: eyes
        z: 2
        anchors.centerIn: parent
        scale: island.characterScale
        kind: island.effectsAllowed && !island.browserFace ? island.weatherKind : ""
        visible: eyes.visible && island.compactWeather && kind !== ""
                 && island.character?.weather !== false
        moving: island.characterMotion
    }

    Rectangle {
        id: auraBand
        z: 0.3
        visible: island.compactSummary && island.effectsVisible && island.effectsAllowed
                 && !island.browserFace && island.width > 80
        anchors.fill: parent
        anchors.margins: 2
        radius: height / 2
        property color tone: island.charging ? "#50efc6" : island.playing ? "#ec8cc6" : "#81baff"
        Behavior on tone { enabled: island.characterMotion; ColorAnimation { duration: 400 } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#228e83ff" }
            GradientStop { position: 0.5; color: Qt.alpha(auraBand.tone,0.22) }
            GradientStop { position: 1; color: "#124cbfff" }
        }
        Rectangle {
            visible: island.characterShown
            anchors.verticalCenter: parent.verticalCenter
            x: island.faceCenter - width / 2 - 2
            width: Math.min(parent.height * 1.24, island.characterWidth)
            height: parent.height - 2
            radius: height / 2
            color: Qt.alpha(auraBand.tone,0.15)
            scale: island.hovered ? 1.09 : 1
            Behavior on scale { enabled: island.characterMotion; NumberAnimation { duration: 240; easing.type: Easing.OutBack } }
        }
    }

    Item {
        id: airFx
        objectName: "compactAtmosphere"
        anchors.fill: parent
        clip: true
        z: 0.5
        readonly property int code: island.weather?.code ?? -1
        readonly property bool fog: code === 45 || code === 48
        readonly property bool wind: (island.weather?.wind ?? 0) >= 20
        readonly property bool sun: code >= 0 && code <= 2 && !!island.weather?.daylight
        readonly property bool frost: (island.weather?.temperature ?? 99) <= (island.weather?.fahrenheit ? 41 : 5)
        visible: island.compactWeather && !island.browserFace && !island.tucked && !island.hiddenByUser
            && island.effectsAllowed && !!island.weatherEffects?.effects && island.weather?.ok !== false
            && (fog || wind || sun) && island.width > 80
        readonly property bool moving: visible && island.animationsAllowed && !island.userIdle
            && !island.character?.reducedMotion && island.character?.compactMotion !== false
        readonly property real phase: moving ? (ambient.elapsed / (wind ? 3200 : 9000)) % 1 : 0
        Repeater {
            model: airFx.visible && (airFx.wind || airFx.fog) ? 5 : 0
            Rectangle {
                required property int index
                readonly property real u: (airFx.phase + index * 0.37) % 1
                width: airFx.fog ? parent.width * 0.24 : 17 + index * 4
                height: airFx.fog ? 3 : 1.4
                radius: height / 2
                color: "#c4e9ff"
                opacity: Math.sin(u * Math.PI) * (airFx.fog ? 0.10 : 0.36)
                x: u * (parent.width + width) - width
                y: (index + 1) * parent.height / 6 - height / 2 + Math.sin(u * 6.28)
            }
        }
        Item {
            visible: airFx.sun
            x: island.faceCenter - island.characterWidth / 2 - 9
            y: 9
            rotation: airFx.phase * 360
            Rectangle {
                anchors.centerIn: parent
                width: 6; height: 6; radius: 3; color: "#ffd574"
            }
            Repeater {
                model: airFx.sun && airFx.visible ? 8 : 0
                Rectangle {
                    required property int index
                    id: solarRay; width: 1.4; height: 2.8; radius: 0.7
                    color: airFx.frost && index % 2 ? "#adf0ff" : "#ffe19b"
                    x: -width / 2; y: -7
                    transform: Rotation { origin.x: 0.7; origin.y: 7; angle: solarRay.index * 45 }
                }
            }
        }
    }

    PillWeather {
        id: weatherLayer
        objectName: "pillWeather"
        anchors.fill: parent
        z: 1
        edgeRadius: Math.min(island.width / 2, notch.r)
        kind: island.effectsAllowed && !island.browserFace ? island.weatherKind : ""
        running: kind !== "" && island.compactWeather && island.visible
                 && !island.tucked && !island.hiddenByUser && !island.userIdle
                 && !island.character?.reducedMotion && island.character?.compactMotion !== false
        musicActive: !island.browserFace && island.compactSpectrum
        bands: island.audioBands
        tuning: island.edgeEffects
        musicTint: island.coverTinted ? island.coverTint : island.palette.brightText
    }

    // Keeps the clock and "in N min" current; cheap enough not to align to the minute.
    Timer {
        interval: 15000
        repeat: true
        running: island.updatesAllowed && (island.mode === "idle" || island.musicSummary) && island.idleMode === "glances"
        onTriggered: island.refreshGlance()
    }
    Connections {
        target: island.calendar && island.calendar.changed ? island.calendar : null
        ignoreUnknownSignals: true
        function onChanged() { if (island.updatesAllowed) island.refreshGlance() }
    }

    Timer {
        interval: island.cycleInterval
        repeat: true
        running: island.updatesAllowed && island.activities.length > 1 && island.mode === "compact" && !island.cyclePaused
        onTriggered: island.step(1)
    }

    // A swipe holds the chosen activity on screen for a while before cycling resumes.
    Timer {
        id: swipePause
        interval: island.swipeHold
    }

    // A swipe ends once wheel events stop for a moment; until then it can step only once.
    Timer {
        id: swipeEnd
        interval: 250
        onTriggered: {
            island.swipeUsed = false
            island.wheelAccum = 0
        }
    }

    // Layer-shell surfaces get no clicks outside their input region, so the open
    // island closes when the pointer stays away for a moment instead.
    Timer {
        interval: island.openingDelay
        readonly property real inset: Math.min(island.height / 3, (100 - island.hoverSensitivity) * 0.12)
        running: island.openOnHover && island.hovered
                 && hover.point.position.y >= inset && hover.point.position.y <= island.height - inset
                 && hover.point.position.x >= inset && hover.point.position.x <= island.width - inset && !island.hoverBlocked
                 && !island.open && !island.menuOpen && !island.alert && !island.tourActive && !island.tucked
                 && !pillArea.pressed && !joinArea.containsMouse
                 && !historyArea.containsMouse
        onTriggered: {
            island.openedByHover = true
            island.open = true
        }
    }

    // The menu closes once the pointer has left it for a moment.
    Timer {
        interval: 500
        running: island.menuOpen && !island.hovered
        onTriggered: island.menuOpen = false
    }

    Timer {
        id: closeTimer
        interval: island.collapseDelay >= 0 ? island.collapseDelay
                  : panelLoader.item && panelLoader.item.hardwareActive ? 350 : island.openedByHover ? 200 : 600
        // Editors and pending hardware actions keep the island open after pointer exit.
        running: island.autoCollapse && island.open && !island.hovered && !island.interactionHeld && !island.hardwareOperationPending
                 && (!island.openedByKeyboard || island.touched)
        onTriggered: island.open = false
    }

    Timer {
        interval: 1000
        repeat: true
        // The music peek has a seek bar too.
        running: island.updatesAllowed && (island.mode === "open" || island.musicShown && island.mode === "peek") && island.playing
        onTriggered: island.player.updatePosition()
    }

    // Notch: flush with the screen top, with small curves into the panel. Pill: four rounded corners.
    // Switching shrinks the curves away first, then rounds the top corners.
    Shape {
        id: notch
        objectName: "islandShape"
        visible: !island.browserFace && ((!island.material && island.skyScene === "default") || island.settingsOpen)
        // 0 is notch, 1 is pill.
        property real p: island.pill ? 1 : 0
        Behavior on p { NumberAnimation { duration: 450; easing.type: Easing.InOutCubic } }
        property real notchR: island.material?.radius >= 0 ? island.material.radius : island.size.r
        property real pillR: Math.min(island.size.h / 2, Math.max(island.size.r, island.barHeight / 2))
        Behavior on notchR { NumberAnimation { duration: 350 } }
        Behavior on pillR { NumberAnimation { duration: 350 } }
        readonly property real r: notchR + (pillR - notchR) * p
        readonly property real ear: island.earSize * Math.max(0, 1 - 2 * p)
        readonly property real topR: r * Math.max(0, 2 * p - 1)
        // Only one of the two is ever non-zero, so one arc serves both.
        readonly property real corner: ear + topR
        readonly property int turn: topR > 0 ? PathArc.Clockwise : PathArc.Counterclockwise
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            objectName: "islandFill"
            fillColor: island.settingsOpen ? "#080809"
                : Qt.rgba(island.palette.window.r, island.palette.window.g, island.palette.window.b, island.fillOpacity)
            // A thin edge in the cover's colour while the music turn shows; a faint one in the light theme.
            readonly property bool tintEdge: island.coverTinted && island.musicShown
            strokeWidth: tintEdge || island.lightLook ? 1 : -1
            strokeColor: tintEdge ? Qt.rgba(island.coverTint.r, island.coverTint.g, island.coverTint.b, 0.55) : Qt.rgba(0, 0, 0, 0.14)
            startX: notch.topR - notch.ear; startY: 0
            PathLine { x: island.width + notch.ear - notch.topR; y: 0 }
            PathArc { x: island.width; y: notch.corner; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
            PathLine { x: island.width; y: island.height - notch.r }
            PathArc { x: island.width - notch.r; y: island.height; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: notch.r; y: island.height }
            PathArc { x: 0; y: island.height - notch.r; radiusX: notch.r; radiusY: notch.r }
            PathLine { x: 0; y: notch.corner }
            PathArc { x: notch.topR - notch.ear; y: 0; radiusX: notch.corner; radiusY: notch.corner; direction: notch.turn }
        }
    }

    Loader {
        anchors.fill: parent
        active: !island.browserFace && (island.material !== null || island.skyScene !== "default") && !island.settingsOpen && island.visible
        sourceComponent: IslandSurface {
            material: island.material
            scene: island.skyScene
            darkInk: island.palette.windowText.hslLightness < 0.5
            background: island.visualTheme.key === "animated" ? island.visualTheme.background : null
            library: island.visualTheme.library
            moving: island.updatesAllowed && island.visualTheme.motionAllowed && !island.userIdle
                    && !island.tucked && !island.hiddenByUser
            ambientMs: ambient.running ? Math.floor(ambient.elapsed / 100) * 100 : -1
            pill: island.pill
            morph: island.animationsAllowed && !island.character?.reducedMotion
            baseRadius: island.size.r
            pillRadius: Math.max(island.size.r, island.barHeight / 2)
            earSize: island.earSize
            fill: Qt.alpha(island.theme.window, island.fillOpacity)
        }
    }

    readonly property bool musicShown: !miniCollapsed && activity === "music" && player !== null && (mode === "compact" || mode === "peek")
    property real verticalAccum: 0
    MouseArea {
        id: pillArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: island.pressedForTrace()
        onClicked: mouse => {
            if (island.mode === "tour")
                return
            if (mouse.button === Qt.RightButton) {
                if (!island.open || (island.openedByHover && island.autoCollapse)) {
                    island.open = false
                    island.menuOpen = !island.menuOpen
                }
                return
            }
            if (island.mode === "menu") {
                island.menuOpen = false
                return
            }
            if (mouse.button === Qt.MiddleButton) {
                if (island.player && (!island.open || island.openedByHover))
                    island.player.PlayPause()
                return
            }
            if (island.mode === "alert" && island.alert.kind === "notification") {
                // The app's own default action opens the right chat or page; otherwise just the app.
                if (island.alert.hasDefault && island.alert.serverId > 0)
                    island.notificationAction(island.alert.serverId, "default", island.alert.desktopEntry || "", island.alert.origin || "")
                else
                    island.notificationClicked(island.alert.desktopEntry || "", island.alert.origin || "")
                island.alert = null
                return
            }
            if (island.mode === "alert" && island.alert.kind === "job") {
                if (island.alert.ok && island.alert.folder)
                    island.linkRequested(island.alert.folder)
                island.alert = null
                return
            }
            island.open = true
        }
        onWheel: wheel => {
            if (island.open) {
                wheel.accepted = false
                return
            }
            // Up and down: volume, or minutes on the timer's turn. Sideways: switch turns.
            if (Math.abs(wheel.angleDelta.y) > Math.abs(wheel.angleDelta.x)) {
                const v = L.wheelSteps(island.verticalAccum, L.scrollAmount(wheel.angleDelta.y, wheel.inverted))
                island.verticalAccum = v.accum
                if (v.steps === 0)
                    return
                if (island.activity === "timer" && island.timerActive && (island.mode === "compact" || island.mode === "peek")) {
                    const t = island.timer
                    const add = L.timerStepMinutes(t.paused ? t.pausedRemainingMs : t.remainingMs, v.steps)
                    if (add !== 0)
                        t.addMinutes(add)
                } else {
                    island.volumeStep(v.steps)
                }
                return
            }
            swipeEnd.restart()
            if (island.swipeUsed)
                return
            const r = L.wheelSteps(island.wheelAccum, -wheel.angleDelta.x)
            island.wheelAccum = r.accum
            if (r.steps !== 0) {
                island.swipeUsed = true
                island.step(r.steps > 0 ? 1 : -1)
                swipePause.restart()
            }
        }
    }

    Slide {
        id: idleSlide
        shown: !island.miniCollapsed && island.mode === "idle" && island.idleMode !== "nothing"

        Row {
            objectName: "glanceRow"
            visible: island.idleMode === "glances" && island.glance.kind !== "none" && island.glance.kind !== "clock"
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -(island.indicatorWidth + island.historyChipWidth + island.characterWidth) / 2
            spacing: 7
            readonly property string kind: island.glance.kind
            readonly property color tint: kind === "event" ? palette.accent : kind === "batteryLow" || kind === "deviceLow" ? "#ff6b6b" : palette.windowText

            Kirigami.Icon {
                visible: parent.kind !== "clock"
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                source: parent.kind === "event" ? "view-calendar"
                      : parent.kind === "deviceLow" ? island.glance.icon
                      : "battery-010"
                color: parent.tint
                isMask: true
            }
            Text {
                objectName: "glanceTitle"
                visible: parent.kind !== "clock"
                width: Math.min(implicitWidth, island.width - 110 - island.historyChipWidth - island.characterWidth)
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.title || ""
                color: parent.kind === "batteryLow" || parent.kind === "deviceLow" ? "#ff8a8a" : palette.windowText
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                elide: Text.ElideRight
            }
            Text {
                objectName: "glanceDetail"
                visible: parent.kind !== "clock"
                anchors.verticalCenter: parent.verticalCenter
                text: island.glance.detail || ""
                color: palette.placeholderText
                font.pixelSize: 12
            }

            Rectangle {
                objectName: "glanceJoin"
                visible: parent.kind === "event" && !!island.glance.link && island.glances.meetings !== false
                anchors.verticalCenter: parent.verticalCenter
                width: joinText.implicitWidth + 20
                height: 20
                radius: 10
                color: joinArea.containsMouse ? Qt.lighter(palette.accent, 1.15) : palette.accent
                Text {
                    id: joinText
                    anchors.centerIn: parent
                    text: "Join"
                    color: "#ffffff"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: joinArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    onClicked: island.linkRequested(island.glance.link)
                }
            }

        }

        IdleArt {
            objectName: "idleArt"
            visible: island.mode === "idle" && island.idleMode === "animation" && island.idleAnimation.startsWith("builtin:")
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10 + island.characterWidth
            name: visible && island.effectsAllowed ? island.idleAnimation.slice(8) : ""
            playing: island.animationsAllowed && visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
        }

        AnimatedImage {
            objectName: "idleAnimation"
            visible: island.mode === "idle" && island.idleMode === "animation" && !island.idleAnimation.startsWith("builtin:")
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -island.characterWidth / 2
            width: island.width - 24 - island.characterWidth
            height: island.height - 8
            fillMode: Image.PreserveAspectFit
            source: visible ? island.idleAnimation : ""
            // Playing all day keeps the GPU awake, so by default it only plays under the pointer.
            playing: island.animationsAllowed && visible && !island.userIdle && (!island.animateOnHoverOnly || island.hovered)
            asynchronous: true
        }
    }

    readonly property bool showMusic: activity === "music" && (mode === "compact" || mode === "peek")
    readonly property bool showTimer: !miniCollapsed && activity === "timer" && (mode === "compact" || mode === "peek")
    readonly property bool showJobs: !miniCollapsed && activity === "jobs" && (mode === "compact" || mode === "peek")
    readonly property color jobInk: Qt.lighter(palette.accent, 1.45)
    readonly property color jobTile: Qt.rgba(palette.accent.r, palette.accent.g, palette.accent.b, 0.22)
    // Pomodoro phases colour the countdown: tomato while focusing, green on a break.
    readonly property color timerTint: timer && timer.pomodoro ? (timer.phase === "work" ? "#ff6b5a" : "#30d158") : palette.brightText
    readonly property string timerText: timerActive ? L.countdownText(timer.paused ? timer.pausedRemainingMs : timer.remainingMs) : ""

    // Summary items keep their parent and anchors across playback and expansion.
    Row {
        id: leftSummary
        opacity: island.musicSummary ? musicSlide.opacity : idleSlide.opacity
        visible: island.browserFace ? false : island.musicSummary ? island.glances.time
            : island.compactSummary && island.glance.kind === "clock" && !!island.glance.showTime
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: island.itemSpacing
        Text {
            objectName: "glanceTime"
            visible: island.musicSummary ? island.glances.time : !!island.glance.showTime
            anchors.verticalCenter: parent.verticalCenter
            text: {
                island.glanceTick
                return island.glance.time || Qt.formatTime(island.now(), "HH:mm")
            }
            color: palette.windowText
            font.pixelSize: Math.min(island.textSize + 1, island.compactHeight - 7)
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    Row {
        id: weatherSummary
        opacity: island.musicSummary ? musicSlide.opacity : idleSlide.opacity
        objectName: "compactWeatherSummary"
        readonly property bool hasWeather: island.musicSummary
            ? !!island.glances.weather && Number.isFinite(island.weather?.temperature)
            : !!island.glance.showWeather
        visible: !island.browserFace && island.compactSummary && (hasWeather || (!island.musicSummary && island.glance.updates > 0))
        anchors.right: historyChip.visible ? historyChip.left : parent.right
        anchors.rightMargin: historyChip.visible ? 6 : 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.max(2, island.itemSpacing - 1)
        WeatherGlyph {
            visible: weatherSummary.hasWeather
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(island.iconSize - 1, island.compactHeight - 8)
            height: width
            code: island.weather?.code ?? -1
            temperature: island.weather?.temperature ?? NaN
            fahrenheit: island.weather?.fahrenheit ?? false
            wind: island.weather?.wind ?? NaN
            motion: island.effectsAllowed && island.updatesAllowed && !island.userIdle && !island.character?.reducedMotion
        }
        Text {
            objectName: "glanceWeather"
            visible: weatherSummary.hasWeather
            anchors.verticalCenter: parent.verticalCenter
            text: island.weather ? island.weather.temperature + "°" : ""
            color: palette.windowText
            font.pixelSize: Math.min(island.textSize, island.compactHeight - 7)
            font.features: { "tnum": 1 }
        }
        Rectangle {
            visible: !island.musicSummary && island.glance.updates > 0 && (island.glance.showTime || island.glance.showWeather)
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 12
            color: palette.dark
        }
        Kirigami.Icon {
            visible: !island.musicSummary && island.glance.updates > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(island.iconSize - 1, island.compactHeight - 8)
            height: width
            source: "update-none"
            fallback: "view-refresh"
            color: palette.windowText
            isMask: true
        }
        Item {
            visible: !island.musicSummary && island.glance.updates > 0
            anchors.verticalCenter: parent.verticalCenter
            width: updatesCount.implicitWidth
            height: updatesCount.implicitHeight
            Text {
                id: updatesCount
                objectName: "glanceUpdates"
                text: island.glance.updates || ""
                color: palette.windowText
                font.pixelSize: Math.min(island.textSize, island.compactHeight - 7)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            // Opens the list of updates; covers the icon before the count too.
            MouseArea {
                objectName: "glanceUpdatesArea"
                anchors.fill: parent
                anchors.margins: -8
                anchors.leftMargin: -26
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    island.requestedTab = "updates"
                    island.open = true
                }
            }
        }
    }

    // Same shape as the jobs chip, in amber, so new notifications never read as a download or the battery.
    Rectangle {
        id: historyChip
        opacity: island.musicSummary ? musicSlide.opacity : idleSlide.opacity
        objectName: "historyChip"
        visible: !island.browserFace && island.showHistoryChip
        anchors.verticalCenter: parent.verticalCenter
        readonly property bool small: island.compactLayout !== "classic"
        anchors.right: parent.right
        anchors.rightMargin: 12 + (island.compactSummary ? 0 : island.indicatorWidth + island.characterWidth)
        width: small ? 6 : historyRow.implicitWidth + 12
        height: small ? 6 : 18
        radius: height / 2
        color: small ? "#ffb340" : historyArea.containsMouse ? "#4a3815" : "#33270f"
        // Opens the Notifications tab.
        MouseArea {
            id: historyArea
            objectName: "historyChipArea"
            anchors.fill: parent
            anchors.margins: -5
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                island.requestedTab = "notifications"
                island.open = true
            }
        }
        Row {
            id: historyRow
            visible: !historyChip.small
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 11
                height: 11
                source: "notifications"
                color: "#ffb340"
                isMask: true
            }
            Text {
                objectName: "historyChipText"
                anchors.verticalCenter: parent.verticalCenter
                text: island.newNotifications
                color: "#ffb340"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    component JobTile: Rectangle {
        width: 18
        height: 18
        radius: 6
        color: island.jobTile
        Kirigami.Icon {
            anchors.centerIn: parent
            width: 12
            height: 12
            source: "download-symbolic"
            color: island.jobInk
            isMask: true
        }
    }

    // Shown on the music and timer turns while jobs run.
    component JobChip: Rectangle {
        objectName: "jobChip"
        visible: island.jobs.count > 0 && island.mode === "compact"
        anchors.verticalCenter: parent.verticalCenter
        width: chipRow.implicitWidth + 12
        height: 18
        radius: 9
        color: island.jobTile
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                source: "download-symbolic"
                color: island.jobInk
                isMask: true
            }
            Text {
                objectName: "jobChipText"
                anchors.verticalCenter: parent.verticalCenter
                text: (island.jobs.count > 1 ? island.jobs.count + " · " : "") + island.jobs.percent + "%"
                color: island.jobInk
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }


    RowLayout {
        id: musicRow
        objectName: "compactMusicRow"
        visible: !island.browserFace && island.musicSummary
        opacity: musicSlide.opacity
        clip: true
        anchors.left: leftSummary.visible ? leftSummary.right : parent.left
        anchors.leftMargin: leftSummary.visible ? 10 : 12
        anchors.right: parent.right
        anchors.rightMargin: island.compactRightWidth + island.characterWidth + (island.hasCharacter ? 12 : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: island.itemSpacing

        CoverArt {
            id: compactArt
            objectName: "compactMusicArt"
            Layout.preferredWidth: Math.min(island.iconSize + 3, island.compactHeight - 6)
            Layout.preferredHeight: Layout.preferredWidth
            radius: 6
            source: island.artUrl
            fallbackIcon: art.fallbackIcon
        }
        Item {
            id: titleSlot
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: Math.min(compactTitle.lyric ? island.compactWidth * 2 : island.compactWidth,
                                            compactTitleText.implicitWidth)
            implicitHeight: compactTitleText.implicitHeight
        }
        Item {
            visible: island.jobs.count > 0
            implicitWidth: musicJobChip.width
            implicitHeight: musicJobChip.height
            JobChip { id: musicJobChip }
        }

    }

    Slide {
        id: musicSlide
        shown: island.showMusic

        CoverArt {
            id: art
            visible: island.mode === "peek"
            width: 34
            height: width
            radius: 12
            x: 12
            y: (island.height - height) / 2
            source: island.artUrl
            fallbackIcon: island.player?.iconName || island.player?.desktopEntry || ""
        }

        // The song title after the cover, or the lyric line being sung when there
        // is one. A line too long for the gap scrolls slowly right to left, pausing at the start
        // of each pass.
        Item {
            id: compactTitle
            objectName: "compactTitle"
            parent: titleSlot
            visible: island.musicSummary
            anchors.fill: parent
            clip: true

            readonly property bool lyric: island.showsLyricLine && island.pillLyric !== ""
            readonly property string title: lyric ? island.pillLyric : (island.player ? island.player.track || "" : "")
            readonly property int gap: 40
            readonly property bool scrolls: width > 0 && compactTitleText.implicitWidth > width + 1
            readonly property real distance: compactTitleText.implicitWidth + gap
            // 0 at the start of a pass; the marquee moves it left while a line scrolls.
            property real scrollX: 0
            onTitleChanged: {
                restartScroll()
                lineFade.restart()
            }
            onScrollsChanged: restartScroll()
            onVisibleChanged: restartScroll()

            function restartScroll() {
                marqueeScroll.stop()
                scrollX = 0
                if (scrolls && visible && !island.character?.reducedMotion)
                    marqueeScroll.start()
            }

            Row {
                id: marquee
                // A lyric line sits in the middle of the gap between the cover and the bars.
                x: compactTitle.scrolls ? compactTitle.scrollX
                   : compactTitle.lyric ? (compactTitle.width - compactTitleText.implicitWidth) / 2
                   : 0
                spacing: compactTitle.gap
                Text {
                    id: compactTitleText
                    objectName: "compactTitleText"
                    text: compactTitle.title
                    color: palette.windowText
                    font.pixelSize: Math.min(island.textSize, island.compactHeight - 7)
                    font.weight: Font.DemiBold
                }
                // A second copy follows the first, so the loop has no jump.
                Text {
                    visible: compactTitle.scrolls
                    text: compactTitle.title
                    color: palette.windowText
                    font: compactTitleText.font
                }
            }

            // Each new lyric line comes in softly instead of snapping over the old one.
            NumberAnimation {
                id: lineFade
                target: marquee
                property: "opacity"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                id: marqueeScroll
                loops: Animation.Infinite
                PauseAnimation { duration: 1500 }
                NumberAnimation {
                    target: compactTitle
                    property: "scrollX"
                    from: 0
                    to: -compactTitle.distance
                    // About 30 pixels a second, or 80 for a lyric line, which won't stay long.
                    duration: compactTitle.distance / (compactTitle.lyric ? 80 : 30) * 1000
                }
            }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: art.right
            anchors.leftMargin: 10
            anchors.right: peekPrevious.left
            anchors.rightMargin: 6
            anchors.verticalCenter: art.verticalCenter

            Text {
                objectName: "title"
                width: parent.width
                text: island.player ? island.player.track : ""
                color: palette.windowText
                font.pixelSize: 13
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                objectName: "artist"
                width: parent.width
                text: island.player ? island.player.artist : ""
                color: palette.placeholderText
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        PeekSeekBar {
            island: island
            visible: island.mode === "peek" && island.player !== null && island.player.length > 0
            anchors.left: art.left
            anchors.right: peekNext.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 1
            height: 10
        }

        ControlButton {
            id: peekPrevious
            objectName: "peekPrevious"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoPrevious !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: peekPlayPause.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-backward"
            onClicked: island.player.Previous()
        }

        ControlButton {
            id: peekPlayPause
            objectName: "peekPlayPause"
            visible: island.mode === "peek"
            anchors.right: peekNext.left
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.playing ? "media-playback-pause" : "media-playback-start"
            onClicked: island.player.PlayPause()
        }

        ControlButton {
            id: peekNext
            objectName: "peekNext"
            visible: island.mode === "peek"
            enabled: island.player !== null && island.player.canGoNext !== false
            opacity: enabled ? 1 : 0.4
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: "media-skip-forward"
            onClicked: island.player.Next()
        }

    }

    Slide {
        shown: island.showTimer

        Kirigami.Icon {
            id: timerIcon
            readonly property int side: island.mode === "peek" ? 24 : 16
            x: island.mode === "peek" ? 16 : 10
            anchors.verticalCenter: parent.verticalCenter
            width: side
            height: side
            source: "chronometer"
            color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
            isMask: true
        }

        Text {
            id: timerCountdown
            objectName: "timerText"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth + island.characterWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.timerText
            color: island.timerTint
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        Column {
            visible: island.mode === "peek"
            anchors.left: timerIcon.right
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            Text {
                text: island.timerActive && island.timer.paused ? "Timer paused" : "Timer"
                color: palette.placeholderText
                font.pixelSize: 12
            }
            Text {
                objectName: "peekTimerText"
                text: island.timerText
                color: island.timer && island.timer.pomodoro ? island.timerTint : palette.windowText
                font.pixelSize: 15
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }

        ControlButton {
            objectName: "peekTimerToggle"
            visible: island.mode === "peek"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            iconName: island.timerActive && island.timer.running ? "media-playback-pause" : "media-playback-start"
            onClicked: island.timer.running ? island.timer.pause() : island.timer.resume()
        }

        JobChip {
            anchors.right: timerCountdown.left
            anchors.rightMargin: 8
        }
    }

    Slide {
        shown: island.showJobs

        JobTile {
            id: jobsTile
            visible: island.mode === "compact"
            x: 8
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            objectName: "jobsTitle"
            visible: island.mode === "compact"
            anchors.left: jobsTile.right
            anchors.leftMargin: 8
            anchors.right: jobsPercent.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.count === 1 ? L.jobName(island.jobs.shown[0]) : island.jobs.count + " jobs"
            color: palette.windowText
            font.pixelSize: 12
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            id: jobsPercent
            objectName: "jobsPercent"
            visible: island.mode === "compact"
            anchors.right: parent.right
            anchors.rightMargin: 12 + island.indicatorWidth + island.characterWidth
            anchors.verticalCenter: parent.verticalCenter
            text: island.jobs.percent + "%"
            color: palette.placeholderText
            font.pixelSize: 12
            font.features: { "tnum": 1 }
        }
        // Combined progress along the bottom edge.
        Rectangle {
            visible: island.mode === "compact"
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 1
            height: 2
            radius: 1
            color: palette.button
            Rectangle {
                objectName: "jobsLine"
                width: parent.width * island.jobs.percent / 100
                height: parent.height
                radius: 1
                color: palette.accent
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
        }

        Column {
            objectName: "jobsList"
            visible: island.mode === "peek"
            anchors.fill: parent
            anchors.topMargin: 12
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            Repeater {
                model: island.mode === "peek" ? island.jobs.shown.slice(0, island.jobs.count > 4 ? 3 : 4) : []
                delegate: Item {
                    id: row
                    required property var modelData
                    width: parent.width
                    height: 42
                    JobTile { id: rowTile; y: 2 }
                    Column {
                        anchors.left: rowTile.right
                        anchors.leftMargin: 10
                        anchors.right: rowPercent.left
                        anchors.rightMargin: 10
                        spacing: 3
                        Text {
                            width: parent.width
                            text: L.jobName(row.modelData)
                            color: palette.windowText
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            readonly property string timeLeft: L.jobTimeLeft(row.modelData)
                            width: parent.width
                            text: island.jobs.count === 1 && row.modelData.totalBytes > 0
                                  ? L.formatSize(row.modelData.processedBytes || 0) + " of " + L.formatSize(row.modelData.totalBytes)
                                    + (row.modelData.speed > 0 ? " · " + L.formatSize(row.modelData.speed) + "/s" : "") + (timeLeft ? " · " + timeLeft + " left" : "")
                                  : L.jobVerb(row.modelData) + (timeLeft ? " · " + timeLeft + " left" : "")
                            color: palette.placeholderText
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Rectangle {
                            width: parent.width
                            height: 3
                            radius: 1.5
                            color: palette.button
                            Rectangle {
                                width: parent.width * (row.modelData.percent || 0) / 100
                                height: parent.height
                                radius: 1.5
                                color: palette.accent
                            }
                        }
                    }
                    Text {
                        id: rowPercent
                        anchors.right: parent.right
                        y: 4
                        text: (row.modelData.percent || 0) + "%"
                        color: palette.placeholderText
                        font.pixelSize: 12
                        font.features: { "tnum": 1 }
                    }
                }
            }
            Text {
                objectName: "jobsMore"
                visible: island.jobs.count > 4
                height: 30
                verticalAlignment: Text.AlignVCenter
                leftPadding: 28
                text: "+" + (island.jobs.count - 3) + " more"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
    }

    Row {
        objectName: "dots"
        visible: island.activities.length > 1 && island.mode === "compact"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        spacing: 4
        Repeater {
            model: island.activities.length
            delegate: Rectangle {
                id: dot
                required property int index
                width: 4
                height: 4
                radius: 2
                color: dot.index === island.current % island.activities.length ? palette.windowText : palette.mid
            }
        }
    }

    TourCard { island: island }


    PillMenu { island: island }

    AlertView {
        anchors.rightMargin: island.characterShown ? island.characterWidth : 0
        alert: island.alert
        shown: island.mode === "alert"
        onButtonClicked: key => {
            if (island.alert && island.alert.serverId > 0)
                island.notificationAction(island.alert.serverId, key, island.alert.desktopEntry || "", island.alert.origin || "")
            island.alert = null
        }
    }

    // Mic and camera dots, plus the shelf count; they sit at the right end of the closed pill.
    Row {
        id: indicators
        objectName: "indicators"
        visible: !island.browserFace && island.showIndicators && (island.mode === "idle" || island.mode === "compact")
        anchors.right: island.compactSummary && weatherSummary.visible ? weatherSummary.left
            : island.compactSummary && historyChip.visible ? historyChip.left : parent.right
        anchors.rightMargin: island.compactSummary && (weatherSummary.visible || historyChip.visible) ? 6 : 12 + (island.compactSummary ? 0 : island.characterWidth)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        HoverHandler { id: indicatorHover }
        QQC.ToolTip.visible: indicatorHover.hovered && L.privacyText(island.micApps, island.cameraApps) !== ""
        QQC.ToolTip.text: L.privacyText(island.micApps, island.cameraApps)
        QQC.ToolTip.delay: 300

        Row {
            visible: island.shelf.length > 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                source: "folder-download-symbolic"
                color: palette.placeholderText
                isMask: true
            }
            Text {
                objectName: "shelfCount"
                anchors.verticalCenter: parent.verticalCenter
                text: island.shelf.length
                color: palette.placeholderText
                font.pixelSize: 11
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            objectName: "micDot"
            visible: island.micApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#ff9f0a"
        }
        Rectangle {
            objectName: "cameraDot"
            visible: island.cameraApps.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: "#30d158"
        }
    }

    DropArea {
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls && !island.open
        onDropped: drop => island.addToShelf(drop.urls.map(u => String(u)))
    }

    // Opening from the music turn: the pill's cover flies to its place in the panel while the
    // island grows.
    property bool animateOpen: true
    CoverFlyer {
        id: flyer
        island: island
    }
    function landCover() { flyer.land() }
    property bool musicCoverWasCompact: false
    property bool musicWasShown: false
    onMusicShownChanged: if (musicShown) musicWasShown = true
    function flyCoverIn() {
        if (searchOpen || settingsOpen || !animateOpen || !musicWasShown || !panelLoader.item || !island.parent)
            return
        const target = panelLoader.item.coverTarget()
        if (target)
            flyer.fly(musicCoverWasCompact ? compactArt : art, target, panelLoader.item)
    }

    Loader {
        id: panelLoader
        active: island.open && (!island.searchOpen || island.searchPreviousOpen)
        visible: opacity > 0
        enabled: !island.settingsOpen && !island.searchOpen
        opacity: enabled ? 1 : 0
        Behavior on opacity {
            enabled: !island.character?.reducedMotion
            NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
        }
        onLoaded: {
            island.panelReady()
            island.flyCoverIn()
        }
        focus: true
        anchors.fill: parent
        anchors.margins: 18
        anchors.topMargin: 14
        sourceComponent: HomePanel {
            tab: island.requestedTab || "home"
            availablePanelHeight: island.maxExpandedHeight - 32
            hardwareBackend: island.hardwareBackend
            powerBackend: island.powerBackend
            batteryBackend: island.batteryBackend
            songClock: island.songClock
            onCloseRequested: island.open = false
            showJoin: island.glances.meetings !== false
            onLinkRequested: url => {
                if (island.autoCollapse) island.open = false
                island.linkRequested(url)
            }
            shelf: island.shelf
            onShelfChanged: island.shelf = shelf
            colors: island.colors
            onColorPickRequested: {
                island.open = false
                island.colorPickRequested()
            }
            onCopyRequested: text => island.copyRequested(text)
            clipboard: island.clipboard
            notes: island.notes
            updatePackages: island.updatePackages
            btDevices: island.btDevices
            onUpgradeRequested: {
                island.open = false
                island.upgradeRequested()
            }
            lyrics: island.lyrics
            holidays: island.holidays
            observances: island.observances
            history: island.history
            newNotifications: island.newNotifications
            onNotificationsLeft: island.notificationsLeft()
            onNotificationClicked: (entry, origin) => {
                if (island.autoCollapse) island.open = false
                island.notificationClicked(entry, origin)
            }
            extraTool: island.extraTool
            onExtraToolChanged: island.extraTool = extraTool
            player: island.player
            playerChoices: island.playerChoices
            onPlayerPicked: p => island.playerPicked(p)
            artUrl: island.artUrl
            musicTint: island.coverTinted ? island.coverTint : palette.brightText
            accentTint: island.musicTint
            timer: island.timer
            weather: island.weather
            weatherMotion: island.updatesAllowed && island.effectsAllowed && !island.userIdle
            reducedMotion: !!island.character?.reducedMotion
            wifiBackend: island.wifiBackend
            onCityPicked: place => island.cityPicked(place)
            calendar: island.calendar
            showQuickButtons: island.systemControls
            showTime: island.panelTime
            showDate: island.panelDate
            sound: island.sound
            searchEnabled: !!island.searchBackend?.options.enabled
            onSearchRequested: island.searchRequested()
            onSettingsRequested: island.showSettings()
        }
    }

    Loader {
        id: settingsLoader
        objectName: "integratedSettings"
        active: island.open && (island.settingsOpen || opacity > 0) && island.settingsPrefs !== null
        enabled: island.settingsOpen && !island.searchOpen
        anchors.fill: panelLoader
        clip: true
        focus: enabled
        opacity: enabled ? 1 : 0
        Behavior on opacity {
            enabled: !island.character?.reducedMotion
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }
        onLoaded: item.forceActiveFocus()
        sourceComponent: SettingsUI.SettingsWindow {
            prefs: island.settingsPrefs
            islandTheme: island.visualTheme
            performanceState: island.settingsPerformanceState
            calendar: island.settingsCalendar
            appConfig: island.settingsAppConfig
            blur: island.settingsBlur
            page: island.settingsStartPage
            smart: island.settingsSmart
            updater: island.settingsUpdater
            shortcutStatus: island.shortcutStatus
            searchBackend: island.searchBackend
            searchShortcut: island.searchShortcut
            weatherKind: island.weatherKind
            weatherCode: island.weather?.code ?? -1
            weatherTemperature: island.weather?.temperature ?? NaN
            audioBands: island.audioBands
            audioPlaying: island.playing
            onBackRequested: island.backFromSettings()
            onWidgetRequested: name => { island.backFromSettings(); island.openTabFromKeyboard(name) }
            onCloseRequested: island.open = false
            onTourRequested: {
                island.open = false
                island.startTour()
            }
        }
    }

    Loader {
        id: searchLoader
        objectName: "integratedSearch"
        anchors.fill: panelLoader
        active: island.searchOpen
        focus: active
        clip: true
        sourceComponent: SearchPanel {
            backend: island.searchBackend
            reducedMotion: !!island.character?.reducedMotion
            onCloseRequested: island.closeSearch()
            onCopied: text => island.copyRequested(text)
            onSystemAction: action => island.searchSystemAction(action)
        }
    }
}
