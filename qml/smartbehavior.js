.pragma library

var modes = ["Always Visible", "Smart Auto-Hide", "Reserved Space", "Click-Through", "Adaptive Position"]
var positions = ["Top Center", "Top Left", "Top Right", "Bottom Center", "Bottom Left", "Bottom Right", "Left", "Right"]
var descriptions = [
    "Keep the island at its configured top-center position.",
    "Hide when the island overlaps a maximized window. The tray or global shortcut can reveal it.",
    "Keep a strip above maximized windows on KDE Wayland.",
    "Let the application underneath receive pointer input. Restore interaction from the tray or shortcut.",
    "Find room around the active window. Shrink or hide when there is no safe placement."
]

var adaptiveDefaults = {
    position: 0, minWidth: 120, maxWidth: 660, minHeight: 28, margin: 8,
    duration: 180, repositionDelay: 180, returnDelay: 420, sensitivity: 10,
    resize: true, mini: true, browsers: true, restore: true, shrinkFirst: false
}
var defaults = Object.assign({}, adaptiveDefaults, {
    mode: 4, reservedHeight: 38, clickOpacity: 65, fullscreen: true, locked: true,
    notifications: false, media: false, smooth: true, preventMove: true,
    hideDelay: 220, showDelay: 150, rulesJson: "{}"
})

function appId(id) {
    return (id || "").trim().toLowerCase().replace(/\.desktop$/, "")
}

function browser(id) {
    return /(^|[.\-_])(firefox|chrome|chromium|brave|microsoft-edge|msedge|vivaldi|opera|opera_gx|zen|zen-browser|waterfox|librewolf|floorp|falkon|epiphany|qutebrowser|torbrowser|yandex|yandex_browser|chromiumbrowser|ungoogled-chromium|thorium|mullvadbrowser|midori|konqueror|browser)([.\-_]|$)/.test(appId(id))
}

function rules(json) {
    try { return JSON.parse(json) || {} } catch (e) { return {} }
}

function intersects(a, b, padding) {
    return !!b && a.x < b.x + b.width + padding && a.x + a.width > b.x - padding
        && a.y < b.y + b.height + padding && a.y + a.height > b.y - padding
}

function placement(area, position, width, height, margin) {
    const x = position === 1 || position === 4 || position === 6 ? area.x + margin
            : position === 2 || position === 5 || position === 7 ? area.x + area.width - margin - width
            : area.x + (area.width - width) / 2
    const y = position < 3 ? area.y + margin
            : position < 6 ? area.y + area.height - margin - height
            : area.y + (area.height - height) / 2
    return { x: x, y: y, width: width, height: height, position: position }
}

function decide(p, f, output, area, width, height, previous, context) {
    const sameOutput = !f.output || f.output === output
    const ruleSet = rules(p.rulesJson)
    const rule = sameOutput ? (ruleSet[appId(f.app)] || ruleSet[appId(f.resourceClass)] || {}) : {}
    const mode = rule.mode >= 0 ? rule.mode : p.mode
    const configured = rule.position >= 0 ? rule.position : (mode === 4 ? p.position : 0)
    const fixed = (context.shellPosition ?? -1) >= 0
    const preferred = fixed ? context.shellPosition : mode === 2 ? configured % 3 : configured
    const result = { mode: mode, position: preferred, width: width, height: height, hidden: false, mini: !!rule.mini }
    if ((p.locked && context.locked) || (p.fullscreen && sameOutput && f.fullscreen)) {
        result.hidden = true
        result.protected = true
        return result
    }
    if (context.settings || context.reveal)
        return result
    if (rule.disabled || context.manualHide) {
        result.hidden = true
        return result
    }
    if (context.characterPeek && p.browsers && sameOutput && f.ready &&
            (f.desktopBrowser || browser(f.app) || browser(f.resourceClass))) {
        return Object.assign(result, { mini: true, browserPeek: true, width: 48, height: 30 })
    }
    const geometry = sameOutput ? f.geometry : null
    const normalArea = mode === 4 ? area : (context.outputArea || area)
    const normal = placement(normalArea, preferred, width, height, p.margin)
    if (mode !== 4 && preferred === 0)
        normal.y = normalArea.y + (context.classicGap ?? 0)
    const conflict = intersects(normal, geometry, mode === 4 ? p.sensitivity : 0)
    const fillsWork = geometry && f.work && geometry.width >= f.work.width - 4 && geometry.height >= f.work.height - 4
    if (conflict && (rule.autoHide || mode === 1 && (f.maximized || fillsWork))) {
        result.hidden = !(p.media && context.playing)
        return result
    }
    if (mode !== 4)
        return result
    if (!f.ready) {
        result.hidden = true
        return result
    }

    const isBrowser = p.browsers && (browser(f.app) || browser(f.resourceClass))
    const blocked = sameOutput && f.app && !geometry
    const positions = fixed ? [preferred] : [preferred, 0, 3, 6, 7, 1, 2, 4, 5].filter((v, i, a) => a.indexOf(v) === i)
    if (!fixed && !p.restore && previous >= 0 && previous !== preferred)
        positions.unshift(previous)
    const large = p.resize && !fixed ? Math.min(Math.max(p.minWidth, width), p.maxWidth) : width
    const small = p.resize && !fixed ? Math.min(large, p.minWidth) : large
    const h = Math.max(height, p.minHeight)
    const candidates = positions.map(v => [v, large, h, false])
    if (small < large) {
        const reduced = positions.map(v => [v, small, h, false])
        if (p.shrinkFirst)
            candidates.splice(1, 0, ...reduced)
        else
            candidates.push(...reduced)
    }
    if (!fixed && (p.mini || rule.mini))
        candidates.push(...positions.map(v => [v, 88, Math.min(h, 30), true]))

    for (const [pos, w, candidateHeight, mini] of candidates) {
        if (blocked || w + 2 * p.margin > area.width || candidateHeight + 2 * p.margin > area.height)
            continue
        const rect = placement(area, pos, w, candidateHeight, p.margin)
        // The entire active frame is excluded. Browser internals are private to the browser.
        if (!intersects(rect, geometry, p.sensitivity + (isBrowser ? 6 : 0)))
            return Object.assign(result, { position: pos, width: w, height: candidateHeight, mini: mini || result.mini })
    }
    result.hidden = true
    result.browserUnsafe = isBrowser && sameOutput
    result.position = previous >= 0 ? previous : preferred
    return result
}
