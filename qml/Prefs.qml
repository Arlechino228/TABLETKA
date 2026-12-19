import QtQuick
import QtCore

QtObject {
    id: prefs

    // file: URL of the config file.
    required property string location

    readonly property var defaults: ({
        performance: { profile: 1, detectFullscreen: true, hideFullscreen: false, idleEnabled: true, idleSeconds: 60, suspendHidden: true, reduceHardware: true, exceptions: "" },
        style: { look: "notch", compactLayout: "centered", accent: "#0a84ff", coverTint: true, liveBars: true, theme: "dark", translucent: false, color: "", opacity: -1 },
        shell: { layout: 0, edge: -1, pinned: true, running: true, tray: true, clock: true, notifications: true, wifi: true, bluetooth: true, volume: true, battery: true, media: true, closeOutside: -1, hover: -1, iconSize: 0, spacing: 0, radius: 0, separation: true, weather: false, face: true },
        shape: { musicWidth: 0, musicHeight: 0, panelWidth: 860, panelHeight: 0, topGap: -1, spacing: 6, iconSize: 15, textSize: 12, height: 32, idleWidth: 180, compactWidth: 260, radius: 12, ears: 8 },
        behaviour: { openingDelay: 110, expandDuration: 240, shrinkDuration: 240, hoverSensitivity: 100, motionIntensity: 100, cycleSeconds: 6, swipeHoldSeconds: 15, pausedMinutes: 5, openOnHover: true, collapseDelay: 350, keepWhileInteracting: true, coverLookup: true, lyrics: true, pillLyrics: true, lyricSourcesOff: [] },
        character: { gif: "", size: 30, bodyColor: "", alternateEyeColor: "", enabled: true, style: "eyes", intensity: 100, charging: true, compactMotion: true, reducedMotion: false, eyeSize: 11, spacing: 6, color: "#ffffff", sensitivity: 65, music: true, weather: true, notifications: true, sleep: true, speed: 100 },
        effects: { snowSize: 7, snowDensity: 100, snowSpeed: 100, rainSize: 7, rainFrequency: 100, spectrumIntensity: 100, spectrumHeight: 19, edgeThickness: 3 },
        weather: { city: "", effects: true, rainEffect: true, snowEffect: true, latitude: 0, longitude: 0, fahrenheit: false },
        quickButtons: { hidden: [] },
        panel: { time: true, date: true },
        show: { levels: true, notifications: true, privacy: true, devices: true, meetings: true, power: true, jobs: true },
        idle: { mode: "glances", events: true, battery: true, time: true, weather: true, updates: false, animateOnHoverOnly: true },
        history: { save: true, days: 7, system: true, apps: true, others: true, off: [] },
        fullScreen: { levels: true, jobs: true, privacy: true, devices: true, power: true, allNotifications: false, urgent: [] }
    })

    // look: "notch" (joined to the top edge) or "pill" (floating below it).
    property Settings islandStyle: Settings {
        location: prefs.location
        category: "islandStyle"
        property string selected: "solid"
        property string compactScene: "default"
        property string expandedScene: "default"
        property string overrides: "{}"
        property string background: "{}"
        property string character: "{}"
        property string presets: "[]"
        property bool suspendOnBattery: true
    }

    property Settings style: Settings {
        location: prefs.location
        category: "style"
        property string look: prefs.defaults.style.look
        property string compactLayout: prefs.defaults.style.compactLayout
        property string accent: prefs.defaults.style.accent
        // Music controls take the cover's main colour.
        property bool coverTint: prefs.defaults.style.coverTint
        // The pill's level bars follow the sound instead of a loop.
        property bool liveBars: prefs.defaults.style.liveBars
        // "dark", "light" or "system" (follows Plasma's colour scheme).
        property string theme: prefs.defaults.style.theme
        // Blur what shows through when the island isn't fully opaque.
        property bool translucent: prefs.defaults.style.translucent
        // "" for the theme's colour, else "#rrggbb".
        property string color: prefs.defaults.style.color
        // Percent, 20..100; -1 until first set (see L.islandOpacity).
        property int opacity: prefs.defaults.style.opacity
    }

    property Settings performance: Settings {
        location: prefs.location
        category: "performance"
        property int profile: prefs.defaults.performance.profile
        property int idleSeconds: prefs.defaults.performance.idleSeconds
        property bool detectFullscreen: prefs.defaults.performance.detectFullscreen
        property bool hideFullscreen: prefs.defaults.performance.hideFullscreen
        property bool idleEnabled: prefs.defaults.performance.idleEnabled
        property bool suspendHidden: prefs.defaults.performance.suspendHidden
        property bool reduceHardware: prefs.defaults.performance.reduceHardware
        property string exceptions: prefs.defaults.performance.exceptions
    }

    property Settings shell: Settings {
        location: prefs.location
        category: "islandShell"
        property int layout: prefs.defaults.shell.layout
        property int edge: prefs.defaults.shell.edge
        property int closeOutside: prefs.defaults.shell.closeOutside
        property int hover: prefs.defaults.shell.hover
        property int iconSize: prefs.defaults.shell.iconSize
        property int spacing: prefs.defaults.shell.spacing
        property int radius: prefs.defaults.shell.radius
        property bool separation: prefs.defaults.shell.separation
        property bool weather: prefs.defaults.shell.weather
        property bool face: prefs.defaults.shell.face
        property bool pinned: prefs.defaults.shell.pinned
        property bool running: prefs.defaults.shell.running
        property bool tray: prefs.defaults.shell.tray
        property bool clock: prefs.defaults.shell.clock
        property bool notifications: prefs.defaults.shell.notifications
        property bool wifi: prefs.defaults.shell.wifi
        property bool bluetooth: prefs.defaults.shell.bluetooth
        property bool volume: prefs.defaults.shell.volume
        property bool battery: prefs.defaults.shell.battery
        property bool media: prefs.defaults.shell.media
    }

    property Settings shape: Settings {
        location: prefs.location
        category: "shape"
        property int musicWidth: prefs.defaults.shape.musicWidth
        property int musicHeight: prefs.defaults.shape.musicHeight
        property int panelWidth: prefs.defaults.shape.panelWidth
        property int panelHeight: prefs.defaults.shape.panelHeight
        property int topGap: prefs.defaults.shape.topGap
        property int spacing: prefs.defaults.shape.spacing
        property int iconSize: prefs.defaults.shape.iconSize
        property int textSize: prefs.defaults.shape.textSize
        property int height: prefs.defaults.shape.height
        property int idleWidth: prefs.defaults.shape.idleWidth
        property int compactWidth: prefs.defaults.shape.compactWidth
        property int radius: prefs.defaults.shape.radius
        property int ears: prefs.defaults.shape.ears
    }

    property Settings behaviour: Settings {
        location: prefs.location
        category: "behaviour"
        property int openingDelay: prefs.defaults.behaviour.openingDelay
        property int expandDuration: prefs.defaults.behaviour.expandDuration
        property int shrinkDuration: prefs.defaults.behaviour.shrinkDuration
        property int hoverSensitivity: prefs.defaults.behaviour.hoverSensitivity
        property int motionIntensity: prefs.defaults.behaviour.motionIntensity
        property int collapseDelay: prefs.defaults.behaviour.collapseDelay
        property bool keepWhileInteracting: prefs.defaults.behaviour.keepWhileInteracting
        property int cycleSeconds: prefs.defaults.behaviour.cycleSeconds
        property int swipeHoldSeconds: prefs.defaults.behaviour.swipeHoldSeconds
        property int pausedMinutes: prefs.defaults.behaviour.pausedMinutes
        property bool openOnHover: prefs.defaults.behaviour.openOnHover
        property bool coverLookup: prefs.defaults.behaviour.coverLookup
        property bool lyrics: prefs.defaults.behaviour.lyrics
        // The pill shows the line being sung instead of the title.
        property bool pillLyrics: prefs.defaults.behaviour.pillLyrics
        // Lyrics sources turned off in Settings, by name (L.lyricSources).
        property var lyricSourcesOff: prefs.defaults.behaviour.lyricSourcesOff
        // The first-run tour has been seen or skipped.
        property bool tourSeen: false
    }

    property Settings character: Settings {
        location: prefs.location
        category: "character"
        property string alternateEyeColor: prefs.defaults.character.alternateEyeColor
        property string bodyColor: prefs.defaults.character.bodyColor
        property int size: prefs.defaults.character.size
        property string style: prefs.defaults.character.style
        property string gif: prefs.defaults.character.gif
        property int intensity: prefs.defaults.character.intensity
        property bool charging: prefs.defaults.character.charging
        property bool compactMotion: prefs.defaults.character.compactMotion
        property bool reducedMotion: prefs.defaults.character.reducedMotion
        property bool enabled: prefs.defaults.character.enabled
        property int eyeSize: prefs.defaults.character.eyeSize
        property int spacing: prefs.defaults.character.spacing
        property string color: prefs.defaults.character.color
        property int sensitivity: prefs.defaults.character.sensitivity
        property bool music: prefs.defaults.character.music
        property bool weather: prefs.defaults.character.weather
        property bool notifications: prefs.defaults.character.notifications
        property bool sleep: prefs.defaults.character.sleep
        property int speed: prefs.defaults.character.speed
    }

    // Calendar links are not part of reset: they are the user's data, not a look.
    property Settings calendar: Settings {
        location: prefs.location
        category: "calendar"
        property string plannerJson: "{}"
        property var icsUrls: []
        property var disabled: []
        property int refreshMinutes: 15
        // A country key from L.HOLIDAY_COUNTRIES, "" for none, or "auto" (from the system language).
        property string holidays: "auto"
        // Festivals and religious days, besides public holidays.
        property bool observances: true
    }

    // An empty city means: find the location from the internet connection.
    property Settings weather: Settings {
        location: prefs.location
        category: "weather"
        property bool effects: prefs.defaults.weather.effects
        property bool rainEffect: prefs.defaults.weather.rainEffect
        property bool snowEffect: prefs.defaults.weather.snowEffect
        property string city: prefs.defaults.weather.city
        property real latitude: prefs.defaults.weather.latitude
        property real longitude: prefs.defaults.weather.longitude
        property bool fahrenheit: prefs.defaults.weather.fahrenheit
    }

    property Settings effects: Settings {
        location: prefs.location
        category: "effects"
        property int snowSize: prefs.defaults.effects.snowSize
        property int snowDensity: prefs.defaults.effects.snowDensity
        property int snowSpeed: prefs.defaults.effects.snowSpeed
        property int rainSize: prefs.defaults.effects.rainSize
        property int rainFrequency: prefs.defaults.effects.rainFrequency
        property int spectrumIntensity: prefs.defaults.effects.spectrumIntensity
        property int spectrumHeight: prefs.defaults.effects.spectrumHeight
        property int edgeThickness: prefs.defaults.effects.edgeThickness
    }

    property Settings quickButtons: Settings {
        location: prefs.location
        category: "quickButtons"
        property var hidden: []
    }

    // The animation file is kept on reset, like calendar links: it's the user's own pick.
    property Settings idle: Settings {
        location: prefs.location
        category: "idle"
        property string mode: prefs.defaults.idle.mode
        property bool events: prefs.defaults.idle.events
        property bool battery: prefs.defaults.idle.battery
        property bool time: prefs.defaults.idle.time
        property bool weather: prefs.defaults.idle.weather
        property bool updates: prefs.defaults.idle.updates
        property bool animateOnHoverOnly: prefs.defaults.idle.animateOnHoverOnly
        property string animation: ""
    }

    property Settings show: Settings {
        location: prefs.location
        category: "show"
        property bool levels: prefs.defaults.show.levels
        property bool notifications: prefs.defaults.show.notifications
        property bool privacy: prefs.defaults.show.privacy
        property bool devices: prefs.defaults.show.devices
        property bool meetings: prefs.defaults.show.meetings
        property bool power: prefs.defaults.show.power
        property bool jobs: prefs.defaults.show.jobs
    }

    // Notification history. off holds the keys of apps switched off. known is JSON text of the apps
    // seen so far, [{ key, name, icon, kind }]; it and lastSeen are data, so reset leaves them alone.
    property Settings history: Settings {
        location: prefs.location
        category: "history"
        property bool save: prefs.defaults.history.save
        property int days: prefs.defaults.history.days
        property bool system: prefs.defaults.history.system
        property bool apps: prefs.defaults.history.apps
        property bool others: prefs.defaults.history.others
        property var off: prefs.defaults.history.off
        property string known: "[]"
        property real lastSeen: 0
    }

    // What comes in front of a full-screen app. urgent holds notification keys (L.notifKey).
    property Settings fullScreen: Settings {
        location: prefs.location
        category: "fullScreen"
        property bool levels: prefs.defaults.fullScreen.levels
        property bool jobs: prefs.defaults.fullScreen.jobs
        property bool privacy: prefs.defaults.fullScreen.privacy
        property bool devices: prefs.defaults.fullScreen.devices
        property bool power: prefs.defaults.fullScreen.power
        property bool allNotifications: prefs.defaults.fullScreen.allNotifications
        property var urgent: prefs.defaults.fullScreen.urgent
    }

    // The user's own data, so reset leaves it alone. Links are JSON: [{ name, url }].
    property Settings tools: Settings {
        location: prefs.location
        category: "tools"
        property var colors: []
    }

    property Settings panel: Settings {
        location: prefs.location
        category: "panel"
        property string extraTool: "clipboard"
        // The clock and date at the top of the open panel.
        property bool time: prefs.defaults.panel.time
        property bool date: prefs.defaults.panel.date
    }

    function reset() {
        for (const group in defaults)
            for (const key in defaults[group])
                prefs[group][key] = defaults[group][key]
    }
}
