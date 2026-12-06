import QtQuick

Item {
    id: edge
    property bool active: false
    property var bands: []
    property color tint
    property real strength: 1
    property real barHeight: 19
    property real thickness: 3
    // Top half-pixel overlaps the pill to keep the bars attached at fractional scaling.
    readonly property real overlap: 0.75
    readonly property int barCount: Math.min(40, Math.floor(width / 4))
    property var displayedBands: []
    property real reveal: active && bands.length > 0 ? 1 : 0
    readonly property bool showing: reveal > .001
    visible: showing
    height: barHeight

    function updateBands() {
        if (active && bands.length > 0)
            displayedBands = bands
    }

    onActiveChanged: updateBands()
    onBandsChanged: updateBands()
    onShowingChanged: if (!showing && reveal === 0 && !active) displayedBands = []

    Behavior on reveal {
        NumberAnimation { duration: edge.active && edge.bands.length ? 95 : 205; easing.type: Easing.OutCubic }
    }

    Repeater {
        model: edge.showing ? edge.barCount : 0
        Rectangle {
            required property int index
            objectName: "spectrumBar" + index
            readonly property real pitch: edge.width / edge.barCount
            readonly property real frequency: (index + .5) * edge.displayedBands.length / edge.barCount - .5
            readonly property int low: Math.max(0, Math.floor(frequency))
            readonly property real blend: Math.max(0, frequency - low)
            readonly property real level: (edge.displayedBands[low] || 0) * (1 - blend)
                + (edge.displayedBands[low + 1] || 0) * blend
            property real smoothedLevel: level
            Behavior on smoothedLevel {
                enabled: edge.active
                NumberAnimation { duration: 42; easing.type: Easing.OutQuad }
            }
            x: (index + .5) * pitch - width / 2
            y: 0
            width: Math.max(0, Math.min(edge.thickness + 0.2, pitch - 1.4))
            height: edge.overlap + edge.reveal * (2 + (edge.barHeight - 3) * Math.min(1, smoothedLevel * edge.strength))
            visible: smoothedLevel * edge.strength > .025
            bottomLeftRadius: .8
            bottomRightRadius: .8
            color: edge.tint
            opacity: Math.min(1, smoothedLevel * edge.strength * 4) * .9
        }
    }
}
