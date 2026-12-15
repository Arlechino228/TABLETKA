import QtQuick
Item {
    id: avatar
    objectName: "livingAvatar"
    property int choice: prefs.avatar
    property color ink: "#f0f6fc"
    property bool inlineBattery: true
    property bool preview: false
    property bool peekPose: false
    property bool awake: moving && visible
    MouseArea {
        anchors.fill: parent
        z: 8
        objectName: "manualHit"
        enabled: !avatar.preview && !avatar.peekPose && smart.manual && !root.expanded && !root.banner && !smart.retreat
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: {
            smart.overPet=containsMouse
            if(containsMouse) openTimer.stop()
            else if(root.visible && !smart.blocked && prefs.autoExpand && desktop.underPointer(root)) openTimer.restart()
        }
        onClicked: smart.parked=true
    }
    readonly property bool asleep: life.sleeping
    readonly property bool dancing: awake && !asleep && prefs.expressions && life.listening
    readonly property real beat: dancing ? .48*life.level+.52*life.bass : 0
    property string mood: !prefs.expressions ? "" : life.charging ? "charging" : life.low ? "low" : ""
    readonly property bool legacy: [4,6,8,9,10].includes(choice)
    readonly property bool winter: climate.snow && prefs.accessories
    readonly property bool surprised: peekPose ? !!root.notice.type : life.surprise
    width: 32; height: 24
    CharacterAnimationController { id: motion; activeMotion: avatar.awake; sleepPose: avatar.asleep }
    Item {
        id: avatarTilt
        visible: avatar.choice!==11
        width: 28; height: 24
        x: 2+(avatar.peekPose ? 0 : motion.gx)
        readonly property bool audioPose: life.listening || life.level>.01
        y: avatar.peekPose ? 0 : (audioPose ? -1 : avatar.winter ? 2 : 1)-motion.bob*.65-avatar.beat+motion.gy*.5
        scale: avatar.peekPose ? 1 : Math.min(audioPose ? (avatar.winter || climate.rain ? .75 : .84) : avatar.winter || climate.rain ? .94 : 1.15,prefs.avatarSize)*Math.min(1,prefs.pillHeight/40)*(avatar.surprised && !audioPose ? 1.06 : 1)
        rotation: avatar.peekPose ? 0 : (avatar.choice===24 ? 10 : avatar.choice===21 ? 7 : 3)*motion.gx
                  + (avatar.asleep ? -6 : avatar.surprised ? 8 : avatar.beat*(avatar.choice%2?11:-11))
                  + (climate.wind ? motion.bob*6 : 0)
        Behavior on rotation { enabled: moving && !avatarTilt.audioPose && !climate.wind; NumberAnimation { duration: 90 } }
        Behavior on scale { enabled: moving && !avatarTilt.audioPose; NumberAnimation { duration: 130 } }
        Loader {
            active: avatar.visible && avatar.legacy
            width: 28; height: 20; y: 2
            source: active ? characters.component(avatar.choice) : ""
        }
        Loader {
            active: avatar.visible && !avatar.legacy && avatar.choice!==11
            sourceComponent: PixelBody {
                kind: avatar.choice
                lookX: motion.gx; lookY: motion.gy
                blink: !avatar.surprised && (avatar.asleep || motion.blink || avatar.beat>.69)
                happy: !avatar.surprised && prefs.expressions && (climate.kind==="Clear" || avatar.beat>.24 || climate.night)
                startled: avatar.surprised
                shades: climate.hot && prefs.accessories && !lens
                pulse: avatar.beat+motion.bob*.35
            }
        }
        CharacterAccessoryLayer { anchors.fill: parent; visible: !avatar.peekPose }
    }
}