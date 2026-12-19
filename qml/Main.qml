import "layouts"
import QtQuick
import org.kde.kirigami as Kirigami
import Island
import "island"
import "logic.js" as L
import "smartbehavior.js" as S

Window {
    id: root

    property bool configured: false
    readonly property bool closeShellOutside: prefs.shell.closeOutside < 0
        ? prefs.shell.layout === 0 : prefs.shell.closeOutside === 1
    readonly property bool shellEnabled: prefs.shell.layout !== 0 || prefs.shell.edge >= 0
    readonly property int shellPosition: !shellEnabled ? -1
        : prefs.shell.edge >= 0 ? [0, 3, 6, 7][prefs.shell.edge] ?? 0
        : prefs.shell.layout === 4 ? 6 : smart.prefs.position
    readonly property bool verticalShell: shellPosition >= 6
    readonly property bool shellFace: shellEnabled && (!smart.mini || (verticalShell && !smart.current.browserPeek)) && !island.tucked &&
        (island.mode === "idle" || island.mode === "compact")
    readonly property bool fullSurface: shellEnabled || smart.current.position !== 0
    readonly property int nativeEdge: shellEnabled ? shellPosition : 0
    onNativeEdgeChanged: if (configured) InputRegion.setShellEdge(root, nativeEdge)
    width: fullSurface ? (screen?.width || 900) : Math.min(900, screen?.width || 900)
    height: fullSurface ? (screen?.height || 760) : Math.min(760, screen?.height || 760, screen?.desktopAvailableHeight || 760)
    visible: configured && !SystemStatus.editMode && !performance.hideIsland && (!smart.hidden || island.opacity > 0) && !smart.target.protected && (!smart.target.browserUnsafe || island.searchOpen)
    readonly property real classicGap: prefs.shape.topGap < 0 ? 6 * island.pillAmount : Math.max(0, Math.min(72, prefs.shape.topGap))
    readonly property rect outputArea: Qt.rect(Screen.virtualX, Screen.virtualY, Screen.width, Screen.height)
    readonly property rect availableArea: {
        // Read attached geometry to invalidate this binding after panel/output changes.
        const desktopWidth = screen?.desktopAvailableWidth
        const desktopHeight = screen?.desktopAvailableHeight
        const f = fullScreen.foreground
        const work = f.areas?.[screen?.name] ?? InputRegion.workArea(root)
        return work.width > 0 && work.height > 0 ? Qt.rect(work.x, work.y, work.width, work.height) : outputArea
    }
    readonly property int zone: performance.hideIsland ? 0 : smart.exclusiveZone > 0 && shellEnabled
        ? Math.max(smart.exclusiveZone, Math.ceil(shell.thickness + shell.margin)) : smart.exclusiveZone
    onZoneChanged: if (configured) InputRegion.reserve(root, zone)
    onConfiguredChanged: if (configured) {
        InputRegion.setShellEdge(root, nativeEdge)
        InputRegion.reserve(root, zone)
        updateInputRegion()
    }
    property rect searchArea
    readonly property rect islandPlacement: {
        const area = island.searchOpen ? searchArea : smart.adaptive && !smart.reveal ? availableArea : outputArea
        const at = S.placement(area, shellEnabled ? shellPosition : smart.current.position, island.width, island.height, smart.prefs.margin)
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
        if (!configured)
            return
        if (!visible || smart.passthrough || smart.hidden)
            InputRegion.setPassthrough(root)
        else if (shellEnabled && !island.browserFace)
            InputRegion.setRegions(root, shell.inputRects.concat(island.visible ? [island.inputRect] : []))
        else
            InputRegion.set(root, island.inputRect)
        updateBlur()
    }
    function updateBlur() {
        const blur = visible && performance.effectsAllowed && !smart.passthrough && !smart.hidden && !island.browserFace && island.blurBehind && island.translucent
        if (shell.visible)
            InputRegion.setBlurRegions(root, blur ? shell.inputRects.concat(island.visible ? [island.inputRect] : []) : [],
                                       shell.thickness / 2)
        else
            InputRegion.setBlur(root, island.inputRect, island.blurRadius, blur && island.height > 0.5)
    }

    Prefs {
        id: prefs
        location: "file://" + AppConfig.path
    }

    readonly property int performanceIdleDelay: prefs.performance.idleEnabled ? prefs.performance.idleSeconds : 0
    onPerformanceIdleDelayChanged: SystemStatus.setPerformanceIdleDelay(performanceIdleDelay)
    onVisibleChanged: updateInputRegion()

    PerformanceManager {
        id: performance
        prefs: prefs.performance
        windowIdle: SystemStatus.performanceIdle
        hidden: smart.hidden || smart.target.protected || (smart.target.browserUnsafe && !island.searchOpen)
            || island.tucked || SystemStatus.editMode || !root.configured
        engaged: island.searchOpen || (!hidden && (island.open || island.interactionHeld || island.hovered))
        foreground: fullScreen.foreground
        output: root.screen?.name ?? ""
        onStateChanged: root.traceStep("performance " + ["active", "idle", "hidden", "gaming", "recovery"][state])
        onEffectsAllowedChanged: root.updateBlur()
        onSuspendHardwareChanged: HardwareControl.setMonitoringSuspended(suspendHardware)
        readonly property bool suspendScan: state === PerformanceManager.Gaming || state === PerformanceManager.Hidden
        onSuspendScanChanged: WifiNetworks.setScanSuspended(suspendScan)
    }

    BlurSettings { id: blurSettings }

    IslandGifs { id: gifLibrary }
    IslandTheme {
        id: islandTheme
        store: prefs.islandStyle
        legacy: prefs.style
        systemLight: Kirigami.Theme.backgroundColor.hslLightness > 0.5
        library: gifLibrary
        motionAllowed: performance.effectsAllowed && !prefs.character.reducedMotion
            && (!prefs.islandStyle.suspendOnBattery || SystemStatus.batteryState !== "Discharging")
    }

    MprisPlayers { id: mpris }

    SoundSource {
        id: soundSource
        monitorOutput: root.visible && performance.animationsAllowed && island.characterWantsLevel
    }

    AudioSpectrum {
        id: outputSpectrum
        active: root.visible && performance.effectsAllowed && island.wantsSpectrum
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
        trackCursor: root.visible && (performance.animationsAllowed && island.tracksCursor || (root.shellEnabled && prefs.shell.tray))
    }
    // Clicking into another app closes the panel; the pointer may never have touched it.
    Connections {
        target: fullScreen
        function onSwitched() {
            if (root.closeShellOutside && !island.interactionHeld && !island.hardwareOperationPending)
                island.open = false
        }
    }
    function toggleSearch() {
        if (island.searchOpen)
            island.closeSearch()
        else if (tabletkaSearch.options.enabled && !smart.target.protected) {
            searchArea = smart.adaptive && !smart.reveal ? availableArea : outputArea
            PowerActions.refresh()
            island.showSearch()
        }
    }

    function searchAction(action) {
        if (action.startsWith("kcm:")) {
            island.closeSearch()
            tabletkaSearch.openSystemModule(action.slice(4))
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
        target: tabletkaSearch
        function onOptionsChanged() {
            if (!tabletkaSearch.options.enabled && island.searchOpen)
                island.closeSearch()
        }
    }

    SmartBehavior {
        id: smart
        characterPeek: true
        location: prefs.location
        foreground: fullScreen.foreground
        output: root.screen?.name ?? ""
        area: root.availableArea
        outputArea: root.outputArea
        shellPosition: root.shellPosition
        classicGap: root.shellEnabled ? smart.prefs.margin : root.classicGap
        naturalWidth: root.shellEnabled ? (root.verticalShell ? shell.thickness : shell.naturalLength)
                                        : island.sizes[island.activities.length ? "compact" : "idle"].w
        naturalHeight: root.shellEnabled ? (root.verticalShell ? shell.naturalLength : shell.thickness)
                                         : island.activities.length ? island.compactHeight : island.barHeight
        interacting: shell.hovered || island.hovered || island.interactionHeld || island.open || island.menuOpen || island.hardwareOperationPending
        searchOpen: island.searchOpen
        settingsOpen: island.settingsOpen && island.open
        playing: island.playing
        locked: linuxDesktop.locked
        wayland: linuxDesktop.wayland
        onOpenSettings: smartPage => island.showSettings(smartPage ? 9 : 0)
        onDismissPanel: island.open = false
        onPassthroughChanged: root.updateInputRegion()
        onHiddenChanged: {
            root.traceStep(hidden ? "Smart Behavior hid the island" : "Smart Behavior revealed the island")
            root.updateInputRegion()
        }
    }
    Connections {
        target: linuxDesktop
        function onCommand(action) {
            const recovering = performance.hideIsland
            if (["search", "settings", "toggle", "launch"].includes(action))
                performance.reveal()
            if (recovering && action === "toggle") {
                smart.command("launch")
                return
            }
            if (action === "search")
                root.toggleSearch()
            else
                smart.command(action)
        }
    }
    PanelShortcut {
        onActivated: {
            performance.reveal()
            if (smart.target.protected)
                return
            smart.command("launch")
            island.toggleFromKeyboard()
        }
        onClipboardActivated: {
            performance.reveal()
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
        plannerStore: prefs.calendar
        statsReader: () => SystemStatus.homeStats()
        onAlarmDue: (day, note) => {
            const body = note || day
            Notifier.timerDone(qsTr("Alarm"), body.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"))
            root.alert({kind:"notification",title:qsTr("Alarm"),body:body,icon:"alarm-clock",desktopEntry:""}, 15000)
        }
        onFinished: Notifier.timerDone()
        onPhaseFinished: (ended, next) => {
            const m = L.pomodoroMessage(ended, next, next === "work" ? workMinutes : next === "longBreak" ? longBreakMinutes : breakMinutes)
            Notifier.timerDone(m.title, m.body)
        }
    }

    WeatherSource {
        id: weatherSource
        suspended: performance.deferWeather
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

    ShellTray {
        id: shellTray
        active: root.shellEnabled && prefs.shell.tray
    }

    property string shellClock: Qt.formatTime(new Date(), "hh:mm")
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && shell.visible && prefs.shell.clock
        triggeredOnStart: true
        onTriggered: root.shellClock = Qt.formatTime(new Date(), "hh:mm")
    }

    ShellLayout {
        id: shell
        prefs: root.shellSettings
        visible: root.shellFace && opacity > 0
        opacity: island.opacity
        position: Math.max(0, root.shellPosition)
        area: {
            const a = smart.adaptive && !smart.reveal ? root.availableArea : root.outputArea
            return Qt.rect(a.x - root.outputArea.x, a.y - root.outputArea.y, a.width, a.height)
        }
        margin: smart.prefs.margin
        coreWidth: Math.min(Math.max(100, root.width * 0.52),
                       island.sizes[island.activities.length ? "compact" : "idle"].w)
        coreHeight: island.activities.length ? island.compactHeight : island.barHeight
        visualTheme: islandTheme
        material: island.material
        fill: Qt.alpha(island.theme.window, island.fillOpacity)
        foreground: island.theme.windowText
        reducedMotion: root.reduceShellMotion
        mini: smart.mini
        character: prefs.shell.face ? prefs.character : null
        accent: island.material?.accent ?? prefs.style.accent
        characterMoving: performance.animationsAllowed && !prefs.character.reducedMotion && prefs.character.compactMotion && shell.visible
        characterAsleep: SystemStatus.userIdle && prefs.character.sleep
        apps: {
            if (!root.shellEnabled) return []
            const pinned = root.shellSettings.pinned ? tabletkaSearch.pinnedApps : []
            const running = root.shellSettings.running || pinned.length ? tabletkaSearch.desktopApps(fullScreen.runningApps) : []
            const pinnedIds = pinned.map(app => app.id)
            const result = pinned.map(app => {
                const window = running.find(item => item.id === app.id)
                return Object.assign({}, app, {action: "pinned", colorIcon: true, running: !!window,
                    windowId: window?.windowId ?? "", indicator: root.shellSettings.running})
            })
            if (root.shellSettings.running)
                result.push(...running.filter(app => !pinnedIds.includes(app.id))
                    .map(app => Object.assign({action: "running", colorIcon: true, running: true, indicator: true}, app)))
            return result
        }
        status: {
            const p = root.shellSettings
            const player = source.player
            const entries = []
            if (p.clock) entries.push({name: qsTr("Clock"), text: root.shellClock, action: "home"})
            if (p.weather) entries.push({name: qsTr("Weather"), icon: "weather-few-clouds", action: "weather"})
            if (p.notifications) entries.push({name: qsTr("Notifications (%1)").arg(history.newCount),
                icon: history.newCount ? "notification-active" : "notifications", action: "notifications"})
            if (p.wifi) entries.push({name: qsTr("Wi-Fi"), icon: SystemStatus.wifi ? "network-wireless-connected-100-symbolic" : "network-wireless-disconnected-symbolic", action: "wifi"})
            if (p.bluetooth) entries.push({name: qsTr("Bluetooth"), icon: SystemStatus.bluetooth ? "network-bluetooth-activated-symbolic" : "network-bluetooth-inactive-symbolic", action: "bluetooth"})
            if (p.volume) entries.push({name: qsTr("Volume"), icon: soundSource.defaultOutput?.muted ? "audio-volume-muted" : "audio-volume-high", action: "mixer"})
            if (p.battery && SystemStatus.battery >= 0) entries.push({name: qsTr("Battery (%1%)").arg(SystemStatus.battery),
                icon: "battery-" + String(Math.round(SystemStatus.battery / 10) * 10).padStart(3, "0")
                    + (SystemStatus.charging ? "-charging-symbolic" : "-symbolic"), action: "power"})
            if (p.media && player) {
                if (player.canGoPrevious !== false) entries.push({name: qsTr("Previous track"), icon: "media-skip-backward", action: "previous"})
                entries.push({name: qsTr("Play or pause"), icon: island.playing ? "media-playback-pause" : "media-playback-start", action: "play"})
                if (player.canGoNext !== false) entries.push({name: qsTr("Next track"), icon: "media-skip-forward", action: "next"})
            }
            if (p.tray) entries.push(...shellTray.items.map(item => Object.assign({action: "tray", colorIcon: true}, item)))
            return entries
        }
        onInputRectsChanged: root.updateInputRegion()
        onInvoked: (entry, menu) => {
            switch (entry.action) {
            case "home":
                if (menu) island.showSettings(12)
                else island.openSearchTool("home")
                break
            case "pinned":
                if (menu) tabletkaSearch.toggleFavorite(entry.id)
                else if (entry.running) WindowActivator.activate(entry.windowId)
                else tabletkaSearch.activate(entry)
                break
            case "running":
                if (menu && entry.kind === "Apps") tabletkaSearch.toggleFavorite(entry.id)
                else WindowActivator.activate(entry.windowId)
                break
            case "tray": {
                const cursor = fullScreen.cursorAvailable ? fullScreen.cursor
                    : Qt.point(root.outputArea.x + shell.x + shell.width / 2, root.outputArea.y + shell.y + shell.height / 2)
                shellTray.activate(entry.id, Math.round(cursor.x), Math.round(cursor.y), menu)
                break
            }
            case "bluetooth": tabletkaSearch.openSystemModule("kcm_bluetooth"); break
            case "play": source.player?.PlayPause(); break
            case "previous": source.player?.Previous(); break
            case "next": source.player?.Next(); break
            default: island.openSearchTool(entry.action)
            }
        }
    }

    readonly property var shellSettings: prefs.shell
    readonly property bool reduceShellMotion: prefs.character.reducedMotion

    Island {
        id: island
        visualTheme: islandTheme
        settingsPerformanceState: [qsTr("Active"), qsTr("Idle"), qsTr("Hidden"), qsTr("Gaming"), qsTr("Recovery")][performance.state]
        effectsAllowed: performance.effectsAllowed
        animationsAllowed: performance.animationsAllowed
        updatesAllowed: root.visible
        x: root.shellFace && !root.verticalShell ? shell.x + (shell.width - width) / 2
            : root.verticalShell && !root.shellFace
                ? (root.shellPosition === 6 ? Math.min(root.width - width, shell.x + shell.thickness + shell.margin)
                                           : Math.max(0, shell.x - shell.margin - width))
            : root.fullSurface || smart.adaptive ? Math.max(0, Math.min(root.width - width, root.islandPlacement.x)) : (root.width - width) / 2
        y: root.shellFace && !root.verticalShell ? shell.y + (shell.height - height) / 2
            : root.fullSurface || smart.adaptive ? Math.max(0, Math.min(root.height - height, root.islandPlacement.y))
                           : root.classicGap
        opacity: smart.hidden ? 0 : smart.passthrough ? Math.max(15, Math.min(100, smart.prefs.clickOpacity)) / 100 : 1
        visible: opacity > 0 && !(root.verticalShell && root.shellFace)
        onVisibleChanged: root.updateInputRegion()
        Behavior on opacity {
            enabled: smart.prefs.smooth && !smart.target.browserUnsafe && !prefs.character.reducedMotion
            NumberAnimation { duration: Math.max(0, smart.prefs.duration); easing.type: Easing.OutCubic }
        }
        // Keep a relocation from sliding across an application whose frame it must avoid.
        Behavior on x {
            enabled: smart.adaptive && !fullScreen.foreground.geometry && smart.prefs.smooth
                     && !prefs.character.reducedMotion && !island.open
            NumberAnimation { duration: smart.prefs.duration; easing.type: Easing.OutCubic }
        }
        Behavior on y {
            enabled: smart.adaptive && !fullScreen.foreground.geometry && smart.prefs.smooth
                     && !prefs.character.reducedMotion && !island.open
            NumberAnimation { duration: smart.prefs.duration; easing.type: Easing.OutCubic }
        }
        pill: root.shellEnabled || (root.fullSurface && smart.current.position !== 0) || prefs.style.look === "pill"
        browserSession: !!smart.current.browserPeek
        smartMini: smart.mini
        smartMinimumWidth: smart.adaptive && smart.prefs.resize && !open ? smart.prefs.minWidth : 0
        smartMinimumHeight: smart.adaptive && !open && !alert && !tourActive ? smart.current.height : 0
        compactLayout: prefs.style.compactLayout
        maxExpandedHeight: Math.max(0, root.height - (root.fullSurface ? 0 : y) - 8)
        maxExpandedWidth: Math.max(0, root.width - 24 - (root.verticalShell ? shell.thickness : 0))
        maxCompactWidth: Math.max(0, Math.min(root.width - 16,
            root.shellFace && !root.verticalShell ? shell.coreWidth :
            smart.adaptive && !browserSession && !open && !alert && !menuOpen && !tourActive && !smart.reveal ? smart.current.width : root.width))
        palette.accent: island.material?.accent ?? prefs.style.accent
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
        fillOpacity: island.material ? (island.material.blur && !blurSettings.effect ? Math.max(78, island.material.opacity) : island.material.opacity) / 100
            : L.islandOpacity(prefs.style.opacity, prefs.style.translucent) / 100
        blurBehind: island.material?.blur ?? prefs.style.translucent
        onBlurRadiusChanged: root.updateBlur()
        onTranslucentChanged: root.updateBlur()
        onBlurBehindChanged: root.updateBlur()
        liveEdge: performance.effectsAllowed && prefs.style.liveBars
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
        newNotifications: prefs.shell.notifications ? history.newCount : 0
        showCompactMedia: prefs.shell.media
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
        autoCollapse: prefs.shell.layout === 0
        openOnHover: !browserSession && !root.verticalShell && (prefs.shell.hover < 0
                     ? prefs.shell.layout === 0 && prefs.behaviour.openOnHover : prefs.shell.hover === 1)
                     && !(smart.adaptive && smart.prefs.browsers &&
                          (S.browser(fullScreen.foreground.app) || S.browser(fullScreen.foreground.resourceClass)))
        character: prefs.character
        weatherEffects: prefs.weather
        collapseDelay: prefs.behaviour.collapseDelay
        keepWhileInteracting: prefs.behaviour.keepWhileInteracting
        settingsPrefs: prefs
        settingsCalendar: calendarSource
        settingsAppConfig: AppConfig
        settingsBlur: blurSettings
        settingsSmart: smart
        settingsUpdater: tabletkaUpdater
        searchBackend: tabletkaSearch
        searchShortcut: linuxDesktop.searchShortcut
        onSearchRequested: root.toggleSearch()
        onSearchSystemAction: action => root.searchAction(action)
        onSearchOpenChanged: {
            InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
            root.updateInputRegion()
            if (searchOpen)
                Qt.callLater(() => { if (island.searchOpen) root.requestActivate() })
        }
        shortcutStatus: linuxDesktop.shortcutStatus
        onSettingsOpenChanged: {
            InputRegion.setKeyboard(root, wantsKeyboard, openedByKeyboard || settingsOpen || searchOpen)
            if (settingsOpen)
                Qt.callLater(() => { if (island.settingsOpen) root.requestActivate() })
        }
        desktopCursorAvailable: fullScreen.cursorAvailable
        // Layer shell centers the top-anchored window on its output.
        desktopCursor: Qt.point(fullScreen.cursor.x - Screen.virtualX - (root.fullSurface ? 0 : (Screen.width - root.width) / 2),
                                fullScreen.cursor.y - Screen.virtualY)
        panelTime: prefs.panel.time && prefs.shell.clock
        panelDate: prefs.panel.date
        battery: SystemStatus.battery
        charging: SystemStatus.charging
        batteryState: SystemStatus.batteryState
        batteryMinutes: SystemStatus.batteryMinutes
        hardwareBackend: HardwareControl
        powerBackend: PowerActions
        batteryBackend: SystemStatus
        idleMode: prefs.idle.mode
        glances: ({ events: prefs.idle.events, battery: prefs.idle.battery && prefs.shell.battery, time: prefs.idle.time && prefs.shell.clock, weather: prefs.idle.weather, updates: prefs.idle.updates, meetings: prefs.show.meetings })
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
        onInputRectChanged: root.updateInputRegion()
        coveredByFullScreen: fullScreen.active && !smart.prefs.fullscreen
        onWantsFrontChanged: InputRegion.setLayer(root, wantsFront)
    }

    // The tour waits until startup's burst of alerts is over.
    Timer {
        interval: 4000
        running: root.visible && !smart.hidden && !prefs.behaviour.tourSeen && (!smart.adaptive || !fullScreen.foreground.app)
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
        interval: performance.prioritizeGaming ? 300000 : performance.suspendHardware ? 120000 : 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: SystemStatus.refreshBattery()
    }

    // Plasma's edit mode puts its toolbar where the island sits. It sends no change signal, so ask once a second.
    Timer {
        interval: SystemStatus.editMode ? 1000 : performance.prioritizeGaming ? 30000 : !root.visible ? 15000 : 1000
        repeat: true
        running: true
        onTriggered: SystemStatus.refreshEditMode()
    }

    Connections {
        target: SystemStatus
        function onChanged() {
            if (SystemStatus.editMode)
                island.open = false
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
        SystemStatus.setPerformanceIdleDelay(performanceIdleDelay)
        PowerActions.refresh()
        updateInputRegion()
        PlasmaSettings.setOsdEnabled(!islandLevels)
        PlasmaSettings.setPopupsEnabled(!islandNotifications)
    }
}
