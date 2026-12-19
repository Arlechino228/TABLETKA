import QtQuick
import QtQuick.Controls as QQC

PillButton {
    id: action
    signal completedHold()
    property color tint: "#ff8d9d"
    readonly property int delay: 1500
    property real progress: 0
    property bool armed: false
    Accessible.description: qsTr("Hold for 1.5 seconds. Release early to cancel.")
    QQC.ToolTip.visible: hovered && !pressed
    QQC.ToolTip.delay: 450
    QQC.ToolTip.text: Accessible.description
    implicitHeight: 36
    function cancelHold() {
        armed = false
        countdown.stop()
        progress = 0
    }
    onPressed: {
        armed = true
        countdown.restart()
    }
    onPressedChanged: if (!pressed) cancelHold()
    onCanceled: cancelHold()
    onVisibleChanged: if (!visible) cancelHold()
    onEnabledChanged: if (!enabled) cancelHold()
    NumberAnimation {
        id: countdown
        target: action
        property: "progress"
        from: 0
        to: 1
        duration: action.delay
        onFinished: {
            if (action.armed && action.visible && action.enabled && action.pressed) {
                action.armed = false
                action.completedHold()
            }
        }
    }
    background: Rectangle {
        radius: 12
        color: Qt.alpha(action.tint, action.hovered ? 0.18 : 0.075)
        border.color: Qt.alpha(action.tint, action.visualFocus || action.pressed ? 1 : 0.23)
        Behavior on color { enabled: !action.reducedMotion; ColorAnimation { duration: 150 } }
        Rectangle {
            width: action.progress * parent.width
            height: parent.height
            radius: parent.radius
            color: Qt.alpha(action.tint,0.44)
        }
    }
}
