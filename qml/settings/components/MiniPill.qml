import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import QtCore
import org.kde.kirigami as Kirigami
import "../.."
import ".."
import "../components"
import "../../characters.js" as C
import "../../logic.js" as L

Rectangle {
    id: mini
    required property var win
    required property string style
    property bool responsive: false
    property bool drawCharacter: true
    property bool music: false
    property bool animated: false
    property bool liveWeather: false
    readonly property string weather: liveWeather && win.prefs.character.weather ? win.weatherKind : ""
    readonly property real characterScale: responsive ? Math.min(win.prefs.character.size / 30, (height - 4) / 22) : 1
    width: responsive ? Math.min(parent.width - 22,
        Math.max(138, (music ? (win.prefs.shape.musicWidth || win.prefs.shape.compactWidth)
                            : win.prefs.shape.idleWidth) + win.prefs.character.size)) : 58
    height: responsive ? (music ? win.prefs.shape.musicHeight || win.prefs.shape.height : win.prefs.shape.height) : 32
    radius: win.prefs.style.look === "pill" ? height / 2 : Math.min(height / 2, win.prefs.shape.radius)
    topLeftRadius: responsive && win.prefs.style.look === "notch" ? 2 : radius
    topRightRadius: topLeftRadius
    color: {
        if (!responsive)
            return "#09090a"
        const background = Qt.color(L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).window)
        return Qt.rgba(background.r, background.g, background.b,
                       L.islandOpacity(win.prefs.style.opacity, win.prefs.style.translucent) / 100)
    }
    border.width: responsive ? 0 : 1
    border.color: "#414148"

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: win.prefs.shape.spacing
        visible: mini.responsive
        QQC.Label {
            Layout.fillWidth: true
            text: mini.music ? qsTr("Music") : Qt.formatTime(new Date(), "HH:mm")
            font.pixelSize: win.prefs.shape.textSize
            color: L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).windowText
        }
        QQC.Label {
            text: Number.isFinite(win.weatherTemperature) ? win.weatherTemperature + "°" : ""
            font.pixelSize: win.prefs.shape.textSize
            color: L.themeColors(win.prefs.style.theme === "light", win.prefs.style.color).windowText
        }
    }

    CharacterEyes {
        id: miniatureEyes
        visible: mini.drawCharacter && mini.style === "eyes" && (!mini.responsive || win.prefs.character.enabled)
        anchors.centerIn: parent
        width: implicitWidth * mini.characterScale
        height: implicitHeight * mini.characterScale
        sizeScale: mini.characterScale
        settings: win.prefs.character
        curious: mini.animated
        motionEnabled: mini.animated
        gaze: mini.animated ? Qt.point(2.4, -1) : Qt.point(0, 0)
        weatherKind: mini.weather
        CharacterWeather {
            anchors.centerIn: parent
            scale: mini.characterScale
            kind: mini.weather
            visible: kind !== ""
            moving: mini.animated
        }
    }
    IslandCharacter {
        visible: mini.drawCharacter && mini.style !== "eyes" && (!mini.responsive || win.prefs.character.enabled)
        anchors.centerIn: parent
        width: implicitWidth * mini.characterScale
        height: implicitHeight * mini.characterScale
        style: mini.style
        moving: mini.animated
        preview: true
        gaze: mini.animated ? Qt.point(3, -1) : Qt.point(0, 0)
        eyeSize: win.prefs.character.eyeSize
        eyeSpacing: win.prefs.character.spacing
        eyeColor: win.prefs.character.alternateEyeColor || "transparent"
        bodyColor: win.prefs.character.bodyColor || "transparent"
        weatherKind: mini.weather
    }
    Loader {
        anchors.fill: parent
        active: mini.liveWeather && mini.visible && mini.drawCharacter
        sourceComponent: PillWeather {
            kind: win.weatherKind
            running: kind !== "" && !win.prefs.character.reducedMotion
                     && win.prefs.character.compactMotion
            edgeRadius: mini.radius
            musicActive: win.audioPlaying && win.prefs.style.liveBars
                         && win.prefs.character.compactMotion && !win.prefs.character.reducedMotion
            bands: win.audioBands
            musicTint: win.prefs.style.accent
            tuning: win.prefs.effects
        }
    }
}
