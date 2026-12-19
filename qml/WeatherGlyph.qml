import QtQuick
import "weather.js" as W

Item {
    id: glyph
    property var code: -1
    property real temperature: NaN
    property bool fahrenheit: false
    property real wind: NaN
    property bool motion: false
    readonly property string kind: W.glyphKind(code, temperature, fahrenheit, wind)
    readonly property bool moving: motion && visible && (kind === "rain" || kind === "snow")
    implicitWidth: 18
    implicitHeight: implicitWidth

    Image {
        anchors.fill: parent
        source: "weather-icons/" + glyph.kind + ".svg"
        sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
    }

    Rectangle {
        id: flake
        visible: glyph.moving
        width: Math.max(1, glyph.width / 12)
        height: glyph.kind === "rain" ? width * 2 : width
        radius: width / 2
        x: glyph.width * 0.53
        color: glyph.kind === "rain" ? "#8fdaff" : "#ebfaff"
        SequentialAnimation on opacity {
            running: glyph.moving
            loops: Animation.Infinite
            NumberAnimation { from: 0; to: 0.85; duration: 250 }
            NumberAnimation { from: 0.85; to: 0; duration: 600 }
            PauseAnimation { duration: 450 }
        }
        NumberAnimation on y {
            running: glyph.moving
            loops: Animation.Infinite
            from: glyph.height * 0.63
            to: glyph.height * 0.91
            duration: 1300
        }
    }
}
