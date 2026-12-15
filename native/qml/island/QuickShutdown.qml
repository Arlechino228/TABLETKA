import QtQuick

Item {
    id: quick
    objectName: "quickShutdown"
    implicitHeight: 40
    property bool armed: false
    property bool requested: false
    property string failure: ""
    readonly property bool pending: requested && batteryService.canCancelShutdown
    readonly property bool available: root.expanded && root.visible && !board.preview && board.tab===0
    readonly property int duration: moving && prefs.transitions ? 180 : 0
    function cancel() {
        armed=false
        expire.stop()
        guard.stop()
        if(pending) batteryService.cancelShutdown()
    }
    onAvailableChanged: if(!available) cancel()
    Component.onDestruction: cancel()
    Timer { id: guard; interval: 450 }
    Timer { id: expire; interval: 6000; onTriggered: quick.cancel() }
    Timer { id: reset; interval: 4500; onTriggered: quick.failure="" }
    Connections {
        target: batteryService
        function onActionChanged() {
            if(!quick.requested || batteryService.busy) return
            quick.requested=false
            if(batteryService.message) {
                quick.failure="Shutdown failed: "+batteryService.message
                reset.restart()
            }
        }
    }
    Rectangle {
        id: action
        width: quick.width-(quick.armed || quick.pending ? 67 : 0)
        height: parent.height; radius: 13; clip: true
        color: quick.armed || quick.requested ? "#9d3440" : hit.containsMouse ? "#713444" :
               prefs.style===4 ? "#55463c" : "#243340"
        scale: hit.pressed ? .96 : 1
        Behavior on scale { NumberAnimation { duration: quick.duration/2 } }
        Behavior on color { ColorAnimation { duration: quick.duration } }
        Behavior on width { NumberAnimation { duration: quick.duration; easing.type: Easing.OutCubic } }
        Rectangle {
            height: parent.height; radius: parent.radius; color: "#35ff9999"
            width: quick.armed || quick.requested ? parent.width : 0
            Behavior on width { NumberAnimation { duration: quick.duration*2 } }
        }
        Row {
            anchors.centerIn: parent; spacing: 8
            Image {
                visible: !quick.failure && !quick.requested && !quick.armed
                source: "qrc:/assets/icons/island/shutdown.svg"; width: 16; height: 16
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: quick.failure || (quick.requested ? "Shutting down" : quick.armed ? "Confirm shutdown" : "Shut down PC")
                color: "#f0f6fc"; font.pixelSize: quick.armed || quick.failure ? 12 : 13
                width: quick.failure ? 190 : implicitWidth
                wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter
            }
        }
        MouseArea {
            id: hit; objectName: "shutdownAction"
            anchors.fill: parent; hoverEnabled: true
            enabled: quick.available && !batteryService.busy && !quick.failure && !guard.running
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if(!quick.armed) {
                    quick.armed=true
                    guard.restart()
                    expire.restart()
                    return
                }
                expire.stop()
                quick.armed=false
                quick.requested=true
                batteryService.quickShutdown()
            }
        }
    }
    PillButton {
        objectName: "shutdownCancel"
        label: "Cancel"; width: 62; height: parent.height
        anchors.right: parent.right
        enabled: quick.armed || quick.pending
        opacity: enabled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: quick.duration } }
        onClicked: quick.cancel()
    }
}
