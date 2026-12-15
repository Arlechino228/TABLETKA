import QtQuick
Item {
    id: motion
    required property bool activeMotion
    required property bool sleepPose
    readonly property real pace: prefs.speed*prefs.avatarSpeed
    property real gx: activeMotion && !sleepPose && root.tracking ? characters.gaze.x : 0
    property real gy: activeMotion && !sleepPose && root.tracking ? characters.gaze.y : 0
    Behavior on gx { NumberAnimation { duration: 205; easing.type: Easing.OutCubic } }
    Behavior on gy { NumberAnimation { duration: 205; easing.type: Easing.OutCubic } }
    property real bob: 0
    property bool blink: false
    property real phase: 0
    property real sinceBlink: 0
    Connections {
        target: desktop
        enabled: motion.activeMotion && prefs.profile!==2
        function onPulse() {
            let dt=root.ambientMs*motion.pace
            motion.phase=(motion.phase+Math.PI*dt/1100)%(2*Math.PI)
            motion.bob=.5-.5*Math.cos(motion.phase)
            motion.sinceBlink=(motion.sinceBlink+dt)%4100
            motion.blink=!motion.sleepPose && motion.sinceBlink<Math.max(dt,120)
        }
    }
}
