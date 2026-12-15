import QtQuick
AnimatedImage {
    source: characters.gif
    fillMode: Image.PreserveAspectFit
    playing: avatar.awake && !avatar.asleep
    cache: false
}
