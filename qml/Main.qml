import QtQuick
import org.kde.kirigami as Kirigami
import Island
import "logic.js" as L
import "smartbehavior.js" as S

Window {
    id: root

    readonly property bool windowsBackend: Qt.platform.os === "windows"
    readonly property var updater: windowsBackend ? tabletkaUpdater : AppUpdater
    readonly property var searchService: windowsBackend ? tabletkaSearch : null
    property string nativeShortcutStatus: ""
    property bool nativeRecoveryAvailable: true
    readonly property int nativeVisibilityMode: smart.current.mode
    property bool startupProbe: false
    property bool sessionLocked: false
    property bool trayShown: true
    property bool restoreTrayHidden: false
    property bool configured: false
    readonly property bool fullSurface: smart.current.position !== 0
    width: fullSurface ? (screen?.width || 900) : Math.min(900, screen?.width || 900)
    height: fullSurface ? (screen?.height || 760) : Math.min(760, screen?.height || 760, screen?.desktopAvailableHeight || 760)
    visible: configured && (startupProbe || trayShown && (!smart.hidden || island.opacity > 0)
             && !smart.target.protected && (!smart.target.browserUnsafe || island.searchOpen))
    readonly property real classicGap: prefs.shape.topGap < 0 ? 6 * island.pillAmount : Math.max(0, Math.min(72, prefs.shape.topGap))
    readonly property rect outputArea: Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)
    property rect nativeWorkArea
    property real reservedTop: 0
    property bool reservationFailed: false
    readonly property rect availableArea: {
        // Read attached geometry to invalidate this binding after panel/output changes.
        const desktopWidth = screen?.desktopAvailableWidth
        const desktopHeight = screen?.desktopAvailableHeight
        if (windowsBackend)
            return nativeWorkArea.width > 0 ? nativeWorkArea : outputArea
        const f = fullScreen.foreground
        const work = f.areas?.[screen?.name] ?? InputRegion.workArea(root)
        return work.width > 0 && work.height > 0 ? Qt.rect(work.x, work.y, work.width, work.height) : outputArea
    }
    readonly property int zone: trayShown ? smart.exclusiveZone : 0
    function updateReservation() {
        if (configured && windowsBackend) {
            reservationFailed = !InputRegion.reserve(root, zone)
            if (zone === 0 || reservationFailed)
                reservedTop = 0
        }
    }
    onZoneChanged: updateReservation()
    onConfiguredChanged: if (configured) {
        updateReservation()
        updateInputRegion()
    }
    property rect searchArea
    readonly property rect islandPlacement: {
        const area = island.searchOpen ? searchArea : smart.adaptive && !smart.reveal ? availableArea : outputArea
        const at = S.placement(area, smart.current.position, island.width, island.height, smart.prefs.margin)
        const originX = outputArea.x + (fullSurface ? 0 : (outputArea.width - width) / 2)
        return Qt.rect(at.x - originX, at.y - outputArea.y, island.width, island.height)
    }
    color: "transparent"
    flags: Qt.FramelessWindowHint

    // `dynamic-island --trace` logs how long opening the panel takes, step by step.
    readonly property bool trace: Qt.application.arguments.indexOf("--trace") >= 0
    property real traceStart: 0
    function traceStep(what) {
        if (!trace)
            return
        if (what === "click")
            traceStart = Date.now()
        console.log("trace", new Date().toISOString().slice(11, 23), "+" + (traceStart ? Date.now() - traceStart : 0) + " ms", what)
    }
    property bool traceFrame: false
    onFrameSwapped: if (traceFrame) {
        traceFrame = false
        traceStep("first frame drawn")
    }

    function updateInputRegion() {
        if (windowsBackend && !configured)
            return
        if (windowsBackend) {
            InputRegion.setShape(root, smart.hidden ? Qt.rect(0, 0, 0, 0) : island.inputRect,
                                 island.blurRadius, island.inputTopRadius, island.inputEar)
            InputRegion.setPassthrough(root, smart.passthrough && !island.searchOpen)
        } else if (smart.passthrough || smart.hidden)
            InputRegion.setPassthrough(root)
        else
            InputRegion.set(root, island.inputRect)
        updateBlur()
    }
    onScreenChanged: if (windowsBackend) Qt.callLater(updateInputRegion)
    onVisibleChanged: if (windowsBackend) soundSource.suspended = !visible

    function updateBlur() {
        InputRegion.setBlur(root, island.inputRect, island.blurRadius, !smart.passthrough && !smart.hidden && island.blurBehind && island.translucent && island.height > 0.5)
    }

    Prefs {
        id: prefs
        location: AppConfig.url
    }

    BlurSettings { id: blurSettings }

    MprisPlayers { id: mpris }

    SoundSource {
        id: soundSource
        monitorOutput: (!root.windowsBackend || root.visible) && !smart.hidden
            && (island.characterWantsLevel || root.windowsBackend && island.playing
                && (island.musicSummary || island.open) && !island.character?.reducedMotion)
    }

    AudioSpectrum {
        id: outputSpectrum
        active: (!root.windowsBackend || root.visible) && !smart.hidden && island.wantsSpectrum
        output: soundSource.defaultOutput?.name || ""
    }

    ClipboardHistory { id: clipboardHistory }

    NotesStore { id: notesStore }


    NotificationLog { id: notificationLog }

    NotificationHistory {
        id: history
        items: notificationLog.items
        lastSeen: prefs.history.lastSeen
        settings: ({ save: prefs.history.save, system: prefs.history.system, apps: prefs.history.apps, others: prefs.history.others,
                     off: L.toList(prefs.history.off), days: prefs.history.days })
        apps: L.parseKnownApps(prefs.history.known)
        onItemsEdited: items => notificationLog.save(items)
        onAppsEdited: apps => prefs.history.known = JSON.stringify(apps)
        onLastSeenChanged: prefs.history.lastSeen = lastSeen
        Component.onCompleted: prune()
    }

    NotificationWatcher {
        id: notificationWatcher
        onNotified: n => {
            // Saved before the pop-up switch: history keeps notifications even with island pop-ups off.
            history.add(n)
            if (!prefs.show.notifications) {
                if (!fullScreen.active && !SystemStatus.dndActive(false))
                    island.reactToNotification()
                return
            }
            PlasmaSettings.hidePopupsFor(n.desktopEntry)
            if (!island.open && !SystemStatus.dndActive(fullScreen.active))
                root.alert(Object.assign({ kind: "notification" }, n), 5000)
        }
    }

    BluetoothWatcher {
        id: btWatcher
        onDeviceChanged: d => {
            if (prefs.show.devices && !island.open)
                root.alert(Object.assign({ kind: "device" }, d), 4000)
        }
    }

    JobWatcher {
        enabled: prefs.show.jobs
        onUpdated: (key, props) => jobsModel.update(key, props)
        onEnded: (key, code, error) => jobsModel.end(key, code, error)
        onOwnerGone: sender => jobsModel.dropSender(sender)
    }

    JobsModel {
        id: jobsModel
        onFinished: job => {
            if (!SystemStatus.dndActive(fullScreen.active))
                root.queueAlert({ kind: "job", ok: true, title: L.jobDoneTitle(job), body: job.name, folder: job.folder }, 4000)
        }
        onFailed: (job, error) => root.queueAlert({ kind: "job", ok: false, title: L.jobFailTitle(job), body: job.name + (error ? " · " + error : ""), folder: job.folder }, 4000)
    }
    readonly property bool jobsOn: prefs.show.jobs
    onJobsOnChanged: if (!jobsOn) jobsModel.clear()

    // Every alert goes through here. Over a full-screen app only the kinds chosen in Settings show.
    FullScreenWatcher {
        id: fullScreen
        enabled: true
        screenName: root.screen ? root.screen.name : ""
        trackCursor: root.visible && island.tracksCursor
    }
    // Clicking into another app closes the panel; the pointer may never have touched it.
    Connections {
        target: fullScreen
        function onSwitched() {
            if (!island.interactionHeld && !island.hardwareOperationPending
                    && (!root.windowsBackend || (!island.settingsOpen && !island.searchOpen && !island.hovered)))
                island.open = false
        }
    }
    function toggleSearch() {
        if (island.searchOpen)
            island.closeSearch()
        else if (searchService?.options.enabled && !smart.target.protected) {
            restoreTrayHidden = !trayShown
            trayShown = true
            searchArea = smart.adaptive && !smart.reveal ? availableArea : outputArea
            PowerActions.refresh()
            island.showSearch()
        }
    }

    function searchAction(action) {
        if (action.startsWith("kcm:")) {
            island.closeSearch()
            searchService.openSystemModule(action.slice(4))
            return
        }
        if (action === "dnd") {
            SystemStatus.setDnd(!SystemStatus.dnd)
            return
        }
        island.closeSearch()
        if (action === "lock" || action.startsWith("confirmed:"))
            PowerActions.perform(action === "lock" ? action : action.slice(10), true)
        else if (action === "settings" || action === "smart")
            island.showSettings(action === "smart" ? 9 : 0)
        else
            island.openSearchTool(action)
    }

    Connections {
        target: root.searchService
        function onOptionsChanged() {
            if (!root.searchService?.options.enabled && island.searchOpen)
                island.closeSearch()
        }
    }

    SmartBehavior {
        id: smart
        location: prefs.location
        foreground: root.windowsBackend ? fullScreen.foreground : ({ ready: true })
        output: root.screen?.name ?? ""
        area: root.availableArea
        outputArea: root.outputArea
        classicGap: root.classicGap
        naturalWidth: island.sizes[island.activities.length ? "compact" : "idle"].w
        naturalHeight: island.activities.length ? island.compactHeight : island.barHeight
        interacting: island.hovered || island.interactionHeld || island.open || island.menuOpen || island.hardwareOperationPending
        searchOpen: island.searchOpen
        settingsOpen: island.settingsOpen && island.open
        playing: island.playing
        locked: root.sessionLocked
        wayland: root.windowsBackend
        windows: root.windowsBackend
        recoveryAvailable: root.nativeRecoveryAvailable
        reservationFailed: root.reservationFailed
        onOpenSettings: smartPage => island.showSettings(smartPage ? 9 : 0)
        onDismissPanel: island.open = false
        onPassthroughChanged: root.updateInputRegion()
        onHiddenChanged: {
            root.traceStep(hidden ? "Smart Behavior hid the island" : "Smart Behavior revealed the island")
            root.updateInputRegion()
        }
    }
    function desktopCommand(action) {
        if (windowsBackend) {
            if (action.startsWith("visibility-")) {
                trayShown = true
                smart.selectMode(Number(action.slice(11)))
                return
            }
            if (action === "visibilityReset") {
                trayShown = true
                smart.selectMode(0)
                smart.recover()
                return
            }
            if (action === "hide") {
                island.open = false
                trayShown = false
                return
            }
            if (action === "recover" || (action === "search" && (smart.passthrough || !trayShown || smart.hidden))) {
                trayShown = true
                smart.recover()
                return
            }
            if (action === "settings" && !sessionLocked)
                smart.recover()
        }
        if (action === "search") {
            toggleSearch()
            return
        }
        trayShown = true
        if (action === "smart" && !smart.target.protected)
            island.showSettings(9)
        else
            smart.command(action)
    }

    function previewWindowsSurface(surface) {
        if (!windowsBackend || !startupProbe)
            return
        smart.recover()
        island.openedByKeyboard = true
        if (surface === "timer")
            island.openSearchTool("timer")
        else if (["networks", "devices", "sound"].includes(surface))
            island.openWindowsQuickDetail(surface)
    }

    PanelShortcut {
        onActivated: {
            if (smart.target.protected)
                return
            smart.command("launch")
            island.toggleFromKeyboard()
        }
        onClipboardActivated: {
            if (smart.target.protected)
                return
            smart.command("launch")
            island.openTabFromKeyboard("clipboard")
        }
    }

    function alert(a, ms) {
        const f = prefs.fullScreen
        if (fullScreen.active && !L.fullScreenAllowed(a, { levels: f.levels, jobs: f.jobs, privacy: f.privacy, devices: f.devices, power: f.power,
                                                            allNotifications: f.allNotifications, urgent: L.toList(f.urgent) }))
            return false
        if (a.kind === "notification")
            smart.peekNotification(ms)
        island.showAlert(a, ms)
        return true
    }

    // Job and privacy alerts wait while the panel is open or another alert is up, then play one by one.
    property var queuedAlerts: []
    function queueAlert(a, ms) {
        queuedAlerts = queuedAlerts.concat([{ alert: a, ms: ms }])
        flushAlerts()
    }
    function flushAlerts() {
        if (!queuedAlerts.length || island.open || island.alert !== null)
            return
        const next = queuedAlerts[0]
        queuedAlerts = queuedAlerts.slice(1)
        // A dropped one changes nothing that would flush the rest, so move on now.
        if (!root.alert(next.alert, next.ms))
            flushAlerts()
    }
    Connections {
        target: island
        function onOpenChanged() { root.flushAlerts() }
        function onAlertChanged() { root.flushAlerts() }
    }

    // An alert per app that starts using the mic or camera. Before levelsReady, apps already
    // recording at startup are only remembered.
    property var lastMic: []
    property var lastCamera: []
    function privacyAlerts(now, last, device) {
        if (levelsReady && prefs.show.privacy && !island.open)
            for (const app of L.newApps(last, now))
                queueAlert({ kind: "privacy", app: app, device: device }, 3000)
        return now
    }
    Connections {
        target: soundSource
        function onRecordersChanged() { root.lastMic = root.privacyAlerts(soundSource.recorders, root.lastMic, "microphone") }
    }
    Connections {
        target: cameraWatcher
        function onAppsChanged() { root.lastCamera = root.privacyAlerts(cameraWatcher.apps, root.lastCamera, "camera") }
    }

    UpdatesWatcher {
        id: updatesWatcher
        enabled: prefs.idle.mode === "glances" && prefs.idle.updates
    }

    CameraWatcher {
        id: cameraWatcher
        enabled: prefs.show.privacy
    }

    // Plasma's Caps Lock and Num Lock boxes go with its other on-screen boxes when levels are on, so these take their place.
    CapsLockWatcher {
        id: capsLockWatcher
        enabled: prefs.show.levels
        onCapsLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "capslock", on: on }, 1500)
        onNumLockPressed: if (root.levelsReady && !island.open)
            root.alert({ kind: "numlock", on: numLock }, 1500)
    }

    // Plasma's own box and popups go away while the island shows the same thing.
    readonly property bool islandLevels: prefs.show.levels
    readonly property bool islandNotifications: prefs.show.notifications
    onIslandLevelsChanged: PlasmaSettings.setOsdEnabled(!islandLevels)
    onIslandNotificationsChanged: PlasmaSettings.setPopupsEnabled(!islandNotifications)

    // Volume reports a burst of changes while the sound devices load at startup.
    property bool levelsReady: false
    Timer {
        interval: 3000
        running: true
        onTriggered: root.levelsReady = true
    }
    // Not shown for the first reading at startup, only for a real plug or unplug.
    readonly property bool plugged: SystemStatus.charging
    onPluggedChanged: {
        if (!levelsReady)
            return
        if (prefs.show.power && !island.open)
            root.alert({ kind: "power", value: SystemStatus.battery, plugged: plugged }, 3000)
        island.reactToPower(plugged)
    }
    function showLevel(kind, value, muted) {
        if (levelsReady && prefs.show.levels && !island.open)
            root.alert({ kind: kind, value: value, muted: muted }, 1500)
    }
    Connections {
        target: soundSource.defaultOutput
        function onVolumeChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
        function onMutedChanged() { root.showLevel("volume", soundSource.defaultOutput.volume / 65536 * 100, soundSource.defaultOutput.muted) }
    }

    TimerModel {
        id: timerModel
        onFinished: Notifier.timerDone()
        onPhaseFinished: (ended, next) => {
            const m = L.pomodoroMessage(ended, next, next === "work" ? workMinutes : next === "longBreak" ? longBreakMinutes : breakMinutes)
            Notifier.timerDone(m.title, m.body)
        }
    }

    WeatherSource {
        id: weatherSource
        override: prefs.weather.city !== ""
            ? { latitude: prefs.weather.latitude, longitude: prefs.weather.longitude, city: prefs.weather.city }
            : null
        fahrenheit: prefs.weather.fahrenheit
    }

    // Public holidays and festivals, from Google's calendar for the chosen country.
    readonly property string holidayCountry: L.holidayCountry(prefs.calendar.holidays, Qt.locale().name)
    CalendarSource {
        id: holidaySource
        urls: root.holidayCountry ? [L.holidayUrl(root.holidayCountry)] : []
        refreshMinutes: 24 * 60
    }

    CalendarSource {
        id: calendarSource
        urls: L.toList(prefs.calendar.icsUrls).filter(u => !L.toList(prefs.calendar.disabled).includes(u))
        refreshMinutes: prefs.calendar.refreshMinutes
    }

    LyricsSource {
        id: lyricsSource
        enabled: prefs.behaviour.lyrics
        // The pill asks too, while it shows the current line in place of the title.
        wantedPill: island.wantsLyrics
        off: L.toList(prefs.behaviour.lyricSourcesOff)
        artist: source.player ? source.player.artist || "" : ""
        title: source.player ? source.player.track || "" : ""
        album: source.player ? source.player.album || "" : ""
        lengthUs: source.player ? source.player.length || 0 : 0
    }

    CoverColor {
        id: coverColor
        source: prefs.style.coverTint ? source.artUrl : ""
    }

    PlayerSource {
        id: source
        players: mpris.list
        pauseTimeoutMs: prefs.behaviour.pausedMinutes * 60000
        coverLookup: prefs.behaviour.coverLookup
    }

    // A song starting over (repeat one, previous) seeks to 0, which Plasma doesn't pass on when its
    // copy of the position already reads 0; the player's own Seeked signal is taken straight.
    Connections {
        target: MprisSeeks
        function onSeeked(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title)
                island.songClock.moveTo(position)
        }
        // A new song can take a moment to start after it says it's at 0:00, and a player can stall,
        // so the counted time is checked against the player's own while it's shown. Smaller
        // differences are left alone, so the time never twitches.
        function onPositionRead(identity, title, position) {
            if (source.player && source.player.identity === identity && (source.player.track || "") === title && Math.abs(island.songClock.value - position) > 250000)
                island.songClock.moveTo(position)
        }
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: island.songClock.active && island.songClock.player !== null
        onTriggered: if (source.player) MprisSeeks.askPosition(source.player.identity || "", source.player.track || "")
    }

    Connections {
        target: root.updater
        function onUpdateAvailable(version) {
            root.queueAlert({ kind: "notification", app: "TABLETKA", title: qsTr("Update available"),
                              body: qsTr("Version %1 ? Open Settings ? Updates").arg(version) }, 6000)
        }
    }

    Island {
        id: island
        x: root.fullSurface || smart.adaptive ? Math.max(0, Math.min(root.width - width, root.islandPlacement.x)) : (root.width - width) / 2
        y: root.fullSurface || smart.adaptive ? Math.max(0, Math.min(root.height - height, root.islandPlacement.y))
                           : root.classicGap + root.reservedTop
        opacity: smart.hidden ? 0 : smart.dimmed ? 0.35 : smart.passthrough ? Math.max(15, Math.min(100, smart.prefs.clickOpacity)) / 100 : 1
        visible: opacity > 0
        Behavior on opacity {
            enabled: smart.prefs.smooth && !smart.target.browserUnsafe && !prefs.character.reducedMotion
            NumberAnimation { duration: Math.max(0, smart.prefs.duration); easing.type: Easing.OutCubic }
        }
        // Keep a relocation from sliding across an application whose frame it must avoid.
        Behavior on x {
            enabled: smart.adaptive && !fullScreen.foreground?.geometry && smart.prefs.smooth
                     && !prefs.character.reducedMotion && !island.open
            NumberAnimation { duration: smart.prefs.duration; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: smart.adaptive && !fullScreen.foreground?.geometry && smart.prefs.smooth
                     && !prefs.character.reducedMotion && !island.open
            NumberAnimation { duration: smart.prefs.duration; easing.type: Easing.OutCubic }
        }
        pill: (root.fullSurface && smart.current.position !== 0) || prefs.style.look === "pill"
        smartMini: smart.mini
        smartMinimumWidth: smart.adaptive && smart.prefs.resize && !open ? smart.prefs.minWidth : 0
        smartMinimumHeight: smart.adaptive && !open && !alert && !tourActive ? smart.current.height : 0
        compactLayout: prefs.style.compactLayout
        maxExpandedHeight: Math.max(0, root.height - (root.fullSurface ? 0 : y) - 8)
        maxExpandedWidth: root.width - 24
        maxCompactWidth: Math.max(0, Math.min(root.width - 16,
            smart.adaptive && !open && !alert && !menuOpen && !tourActive && !smart.reveal ? smart.current.width : root.width))
        palette.accent: prefs.style.accent
        player: source.player
        playerChoices: source.choices
        onPlayerPicked: p => source.pin(p)
        onVolumeStep: steps => {
            const out = soundSource.defaultOutput
            if (!out)
                return
            const v = L.volumeAfterSteps(out.volume, steps, 65536)
            const muted = L.mutedAfter(v, out.muted, steps > 0)
            out.volume = v
            if (muted !== out.muted)
                out.muted = muted
        }
        artUrl: source.artUrl
        lightTheme: prefs.style.theme === "light" || (prefs.style.theme === "system" && Kirigami.Theme.backgroundColor.hslLightness > 0.5)
        customColor: prefs.style.color || "transparent"
        fillOpacity: L.islandOpacity(prefs.style.opacity, prefs.style.translucent) / 100
        blurBehind: prefs.style.translucent
        onBlurRadiusChanged: if (root.windowsBackend) Qt.callLater(root.updateInputRegion); else root.updateBlur()
        onTranslucentChanged: root.updateBlur()
        onBlurBehindChanged: root.updateBlur()
        liveEdge: prefs.style.liveBars
        audioBands: outputSpectrum.bands
        pillLyrics: prefs.behaviour.pillLyrics
        coverTinted: coverColor.valid
        coverTint: coverColor.valid ? coverColor.color : "transparent"
        timer: timerModel
        weather: weatherSource
        wifiBackend: WifiNetworks
        onCityPicked: place => {
            prefs.weather.latitude = place.latitude
            prefs.weather.longitude = place.longitude
            prefs.weather.city = place.name
        }
        calendar: calendarSource
        sound: soundSource
        micApps: prefs.show.privacy ? soundSource.recorders : []
        jobs: jobsModel.summary
        cameraApps: cameraWatcher.apps
        onNotificationClicked: (entry, origin) => WindowActivator.activate(entry, WindowActivator.originHint(origin), true)
        onNotificationAction: (serverId, key, entry, origin) => {
            notificationWatcher.invokeAction(serverId, key)
            // The app gets the click but can't raise itself on Wayland; bring its window forward
            // once it has switched to the right tab or chat.
            if (key === "default" && entry)
                Qt.callLater(() => activateLater.activateSoon(entry, origin))
        }
        onLinkRequested: url => Qt.openUrlExternally(url)
        clipboard: clipboardHistory
        notes: notesStore
        lyrics: lyricsSource
        holidays: holidaySource
        observances: prefs.calendar.observances
        history: history
        newNotifications: history.newCount
        onNotificationsLeft: history.leave()
        colors: L.toList(prefs.tools.colors)
        onColorPickRequested: SystemStatus.pickColor()
        onCopyRequested: text => clipboardHistory.copyText(text)
        extraTool: prefs.panel.extraTool
        onExtraToolChanged: prefs.panel.extraTool = extraTool
        focus: true
        onWantsKeyboardChanged: InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
        onOpenedByKeyboardChanged: InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
        barHeight: Math.max(24, Math.min(64, prefs.shape.height))
        idleWidth: Math.max(100, Math.min(320, prefs.shape.idleWidth))
        compactWidth: Math.max(160, Math.min(560, prefs.shape.compactWidth))
        musicWidth: Math.max(0, Math.min(660, prefs.shape.musicWidth))
        musicHeight: prefs.shape.musicHeight > 0 ? Math.max(24, Math.min(64, prefs.shape.musicHeight)) : 0
        expandedWidth: Math.max(580, Math.min(860, prefs.shape.panelWidth))
        expandedHeight: Math.max(420, Math.min(720, prefs.shape.panelHeight || 580))
        customExpandedHeight: prefs.shape.panelHeight > 0
        cornerRadius: Math.max(0, Math.min(barHeight / 2, prefs.shape.radius))
        earSize: Math.max(0, Math.min(16, prefs.shape.ears))
        itemSpacing: Math.max(3, Math.min(20, prefs.shape.spacing))
        iconSize: Math.max(10, Math.min(24, prefs.shape.iconSize))
        textSize: Math.max(9, Math.min(20, prefs.shape.textSize))
        openingDelay: Math.max(0, Math.min(1500, prefs.behaviour.openingDelay))
        expandDuration: Math.max(0, Math.min(800, prefs.behaviour.expandDuration))
        shrinkDuration: Math.max(0, Math.min(800, prefs.behaviour.shrinkDuration))
        hoverSensitivity: Math.max(10, Math.min(100, prefs.behaviour.hoverSensitivity))
        motionIntensity: Math.max(0, Math.min(150, prefs.behaviour.motionIntensity))
        edgeEffects: prefs.effects
        cycleInterval: prefs.behaviour.cycleSeconds * 1000
        swipeHold: prefs.behaviour.swipeHoldSeconds * 1000
        openOnHover: prefs.behaviour.openOnHover
                     && !(smart.adaptive && smart.prefs.browsers &&
                          (S.browser(fullScreen.foreground?.app) || S.browser(fullScreen.foreground?.resourceClass)))
        character: prefs.character
        weatherEffects: prefs.weather
        collapseDelay: prefs.behaviour.collapseDelay
        keepWhileInteracting: prefs.behaviour.keepWhileInteracting
        settingsPrefs: prefs
        settingsCalendar: calendarSource
        settingsAppConfig: AppConfig
        settingsBlur: blurSettings
        settingsSmart: smart
        settingsUpdater: root.updater
        searchBackend: root.searchService
        searchShortcut: root.nativeShortcutStatus
        onSearchRequested: root.toggleSearch()
        onSearchSystemAction: action => root.searchAction(action)
        onSearchOpenChanged: {
            InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
            root.updateInputRegion()
            if (searchOpen)
                Qt.callLater(() => { if (island.searchOpen) root.requestActivate() })
            else if (root.restoreTrayHidden) {
                root.restoreTrayHidden = false
                root.trayShown = false
            }
        }
        shortcutStatus: root.nativeShortcutStatus
        onSettingsOpenChanged: {
            InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
            if (settingsOpen)
                Qt.callLater(() => { if (island.settingsOpen) root.requestActivate() })
        }
        desktopCursorAvailable: fullScreen.cursorAvailable
        // Layer shell centers the top-anchored window on its output.
        desktopCursor: root.windowsBackend ? Qt.point(fullScreen.cursor.x - root.x, fullScreen.cursor.y - root.y)
                          : Qt.point(fullScreen.cursor.x - Screen.virtualX - (root.fullSurface ? 0 : (Screen.width - root.width) / 2),
                                fullScreen.cursor.y - Screen.virtualY)
        panelTime: prefs.panel.time
        panelDate: prefs.panel.date
        battery: SystemStatus.battery
        charging: SystemStatus.charging
        batteryState: SystemStatus.batteryState
        batteryMinutes: SystemStatus.batteryMinutes
        hardwareBackend: HardwareControl
        powerBackend: PowerActions
        batteryBackend: SystemStatus
        idleMode: prefs.idle.mode
        glances: ({ events: prefs.idle.events, battery: prefs.idle.battery, time: prefs.idle.time, weather: prefs.idle.weather, updates: prefs.idle.updates, meetings: prefs.show.meetings })
        updates: updatesWatcher.count
        updatePackages: updatesWatcher.packages
        btDevices: btWatcher.devices
        onUpgradeRequested: updatesWatcher.upgrade()
        idleAnimation: prefs.idle.animation || "builtin:aurora"
        animateOnHoverOnly: prefs.idle.animateOnHoverOnly
        userIdle: SystemStatus.userIdle || smart.hidden
        onTourFinished: prefs.behaviour.tourSeen = true
        dnd: SystemStatus.dnd
        onMenuAction: key => {
            if (key === "dnd-hour") {
                SystemStatus.setDnd(true)
                dndHour.restart()
            } else if (key === "dnd-off") {
                dndHour.stop()
                SystemStatus.setDnd(false)
            } else if (key === "hide-hour") {
                island.hiddenByUser = true
                hideHour.restart()
            } else if (key === "show") {
                island.hiddenByUser = false
            } else if (key === "settings") {
                island.showSettings()
            }
        }
        onPressedForTrace: root.traceStep("click")
        onPanelReady: {
            root.traceStep("panel built")
            root.traceFrame = root.trace
        }
        onOpenChanged: if (open) {
            root.traceStep("open")
            // Opening the panel (Meta+N) brings a hidden island back.
            hiddenByUser = false
            SystemStatus.refresh()
            calendarSource.refreshIfStale()
        }
        onInputRectChanged: if (root.windowsBackend) Qt.callLater(root.updateInputRegion); else root.updateInputRegion()
        onInputTopRadiusChanged: if (root.windowsBackend) Qt.callLater(root.updateInputRegion)
        onInputEarChanged: if (root.windowsBackend) Qt.callLater(root.updateInputRegion)
        coveredByFullScreen: fullScreen.active && !smart.prefs.fullscreen
        onWantsFrontChanged: InputRegion.setLayer(root, wantsFront)
    }

    // The tour waits until startup's burst of alerts is over.
    Timer {
        interval: 4000
        running: !smart.hidden && !prefs.behaviour.tourSeen && (!smart.adaptive || !fullScreen.foreground?.app)
        onTriggered: island.startTour()
    }

    Timer {
        id: activateLater
        interval: 200
        property string entry
        property string origin
        function activateSoon(e, o) {
            entry = e
            origin = o
            restart()
        }
        onTriggered: WindowActivator.activate(entry, WindowActivator.originHint(origin))
    }

    // "Pause notifications for 1 hour" and "Hide for 1 hour" from the pill's menu.
    Timer {
        id: dndHour
        interval: 3600000
        onTriggered: SystemStatus.setDnd(false)
    }
    // Turned off elsewhere (Plasma's tray): the hour is over, so it can't end a later pause.
    Connections {
        target: SystemStatus
        function onChanged() { if (!SystemStatus.dnd) dndHour.stop() }
    }
    Timer {
        id: hideHour
        interval: 3600000
        onTriggered: island.hiddenByUser = false
    }

    // A backstop for the charge level; plugging in and pulling the charger arrive from UPower at once.
    Timer {
        interval: 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: SystemStatus.refreshBattery()
    }

    // Plasma's edit mode puts its toolbar where the island sits. It sends no change signal, so ask once a second.
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: SystemStatus.refreshEditMode()
    }

    Connections {
        target: SystemStatus
        function onChanged() {
            if (!root.windowsBackend && root.visible === SystemStatus.editMode) {
                island.open = false
                root.visible = !SystemStatus.editMode
                root.updateInputRegion()
            }
        }
        function onAboutToScreenshot() { island.open = false }
        function onColorPicked(hex) {
            prefs.tools.colors = L.pushColor(L.toList(prefs.tools.colors), hex)
            clipboardHistory.copyText(L.colorFormats(hex).hex)
            root.alert({ kind: "color", value: hex }, 2500)
        }
        function onBrightnessChanged(percent) { root.showLevel("brightness", percent, false) }
    }

    Component.onCompleted: {
        updateInputRegion()
        PlasmaSettings.setOsdEnabled(!islandLevels)
        PlasmaSettings.setPopupsEnabled(!islandNotifications)
    }
}
