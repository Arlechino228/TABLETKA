import QtQuick

QtObject {
    id: timer

    property var statsReader: null
    property var plannerStore: null
    readonly property var entries: {
        try { return JSON.parse(plannerStore?.plannerJson || "{}") || {} }
        catch (e) { return {} }
    }
    signal alarmDue(string day, string note)
    function saveDay(key, note, alarm) {
        if (!plannerStore || !key) return
        const copy = Object.assign({}, entries)
        if (note || alarm) copy[key] = { note:note, alarm:alarm }
        else delete copy[key]
        plannerStore.plannerJson = JSON.stringify(copy)
        plannerStore.sync()
    }
    function setAlarm(day, time) {
        if (!day || !/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(time)) return false
        const key = Qt.formatDate(day,"yyyy-MM-dd")
        const date = new Date(day.getFullYear(),day.getMonth(),day.getDate(),Number(time.slice(0,2)),Number(time.slice(3)))
        if (date.getTime() <= now() || Qt.formatTime(date,"HH:mm") !== time) return false
        saveDay(key, entries[key]?.note || "", date.getTime())
        return true
    }
    readonly property real nextAlarm: Object.values(entries).reduce((v,e) => e.alarm && (!v || e.alarm < v) ? e.alarm : v, 0)
    function checkAlarms() {
        const instant = now()
        for (const key of Object.keys(entries)) {
            const e = entries[key]
            if (!e?.alarm || e.alarm > instant) continue
            saveDay(key,e.note,0)
            if (instant - e.alarm < 86400000) alarmDue(key,e.note)
        }
    }
    property Timer alarmWatcher: Timer {
        running: timer.nextAlarm > 0
        interval: 1000
        repeat: true
        onTriggered: timer.checkAlarms()
    }

    property var now: () => Date.now()
    readonly property real remainingMs: remaining
    readonly property bool running: endMs > 0
    readonly property bool paused: pausedRemainingMs > 0
    signal finished()

    // Pomodoro: focus and break phases follow each other on their own; every longEvery-th
    // break is a long one. phaseFinished replaces finished while it runs.
    property bool pomodoro: false
    property string phase: ""
    property int round: 0
    property int workMinutes: 25
    property int breakMinutes: 5
    property int longBreakMinutes: 15
    property int longEvery: 4
    signal phaseFinished(string ended, string next)

    // Remaining time comes from an end timestamp, so sleep or a closed panel can't skew it.
    property real endMs: 0
    property real pausedRemainingMs: 0
    property real remaining: 0
    // The full length including added minutes, for progress bars.
    property real durationMs: 0

    // A plain timer; leaves Pomodoro mode.
    function start(minutes) {
        pomodoro = false
        phase = ""
        round = 0
        begin(minutes)
    }

    function startPomodoro() {
        pomodoro = true
        round = 1
        phase = "work"
        begin(workMinutes)
    }

    // Ends the current phase now and moves to the next one.
    function skipPhase() {
        if (!pomodoro)
            return
        const ended = phase
        advance()
        phaseFinished(ended, phase)
    }

    function advance() {
        if (phase === "work") {
            phase = round % longEvery === 0 ? "longBreak" : "break"
            begin(phase === "longBreak" ? longBreakMinutes : breakMinutes)
        } else {
            round++
            phase = "work"
            begin(workMinutes)
        }
    }

    function begin(minutes) {
        pausedRemainingMs = 0
        endMs = now() + minutes * 60000
        durationMs = minutes * 60000
        tick()
    }

    function pause() {
        if (!running)
            return
        tick()
        pausedRemainingMs = remaining
        endMs = 0
    }

    function resume() {
        if (!paused)
            return
        endMs = now() + pausedRemainingMs
        pausedRemainingMs = 0
        tick()
    }

    function addMinutes(minutes) {
        if (running)
            endMs += minutes * 60000
        else if (paused)
            pausedRemainingMs += minutes * 60000
        else
            return
        durationMs += minutes * 60000
        tick()
    }

    function reset() {
        pomodoro = false
        phase = ""
        round = 0
        durationMs = 0
        endMs = 0
        pausedRemainingMs = 0
        remaining = 0
    }

    function tick() {
        if (!running)
            return
        remaining = Math.max(0, endMs - now())
        if (remaining === 0) {
            endMs = 0
            if (pomodoro) {
                const ended = phase
                advance()
                phaseFinished(ended, phase)
            } else {
                finished()
            }
        }
    }

    property Timer ticker: Timer {
        interval: 1000
        repeat: true
        running: timer.running
        onTriggered: timer.tick()
    }
}
