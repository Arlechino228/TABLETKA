import QtQuick

Item {
    id: view
    property var config: null
    property var library: null
    property string asset: config?.asset ?? ""
    property bool moving: true
    property bool display: true
    readonly property bool ready: movie.status === AnimatedImage.Ready
    readonly property bool failed: movie.status === AnimatedImage.Error
    clip: true

    AnimatedImage {
        id: movie
        source: view.asset && view.library ? view.library.source(view.asset) : ""
        width: view.width * (view.config?.size ?? 100) / 100
        height: view.height * (view.config?.size ?? 100) / 100
        x: (view.width - width) / 2 + view.width * (view.config?.x ?? 0) / 100
        y: (view.height - height) / 2 + view.height * (view.config?.y ?? 0) / 100
        fillMode: [Image.PreserveAspectCrop, Image.PreserveAspectFit, Image.Stretch][view.config?.fit ?? 0]
        clip: true
        opacity: (view.config?.opacity ?? 100) / 100
        speed: (view.config?.speed ?? 100) / 100
        cache: false
        asynchronous: true
        // Pausing preserves the current frame and avoids decoding when offscreen.
        playing: true
        paused: !view.display || !view.moving || (view.config?.loop === false
            && frameCount > 0 && currentFrame >= frameCount - 1)
        onPlayingChanged: if (!playing && view.config?.loop !== false
                              && view.display && view.moving && frameCount > 1)
            restart.start()
    }
    Timer {
        id: restart
        interval: 16
        onTriggered: if (view.display && view.moving && view.config?.loop !== false) movie.playing = true
    }
    onDisplayChanged: if (display && config?.loop !== false && !movie.playing) movie.playing = true
    onMovingChanged: if (moving && config?.loop !== false && !movie.playing) movie.playing = true
    Connections {
        target: view.config?.loop !== undefined ? view : null
        function onConfigChanged() {
            if (view.config?.loop === true && !movie.playing && movie.frameCount > 1)
                movie.playing = true
        }
    }
}
