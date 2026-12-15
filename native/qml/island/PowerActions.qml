import QtQuick
import QtQuick.Shapes
Item {
    id: actions
    property int pending: -1
    property real progress: 0
    readonly property var names: ["Shutdown","Restart","Sleep","Hibernate","Lock"]
    readonly property var icons: ["shutdown","restart","sleep","hibernate","lock"]
    function confirm() {
        let action=pending
        pending=-1
        batteryService.execute(action)
    }
    Row {
        visible: actions.pending<0 && !batteryService.busy
        spacing: 9
        Repeater {
            model: actions.names
            Rectangle {
                objectName: "power-"+modelData
                width: (actions.width-36)/5; height: 47; radius: 12; color: hit.containsMouse ? "#405465" : "#304353"
                enabled: index===2 ? !!batteryService.data.sleep : index===3 ? !!batteryService.data.hibernate : true
                opacity: enabled ? 1 : .35
                Image { y: 6; anchors.horizontalCenter: parent.horizontalCenter; width: 16; height: 16; source: "qrc:/assets/icons/island/"+actions.icons[index]+".svg" }
                Text { text: modelData; anchors.horizontalCenter: parent.horizontalCenter; y: 26; color: "white"; font.pixelSize: 11 }
                MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: actions.pending=index }
            }
        }
    }
    Row {
        visible: actions.pending>=0
        spacing: 10; anchors.centerIn: parent
        Text { text: (actions.names[actions.pending] || "")+"?"; color: "white"; anchors.verticalCenter: parent.verticalCenter }
        Item {
            width: 126; height: 36
            Rectangle { anchors.fill: parent; radius: 18; color: actions.pending<2 ? "#b23b45" : "#306c98" }
            Text { text: prefs.holdPower ? "Hold to confirm" : "Confirm"; color: "white"; font.pixelSize: 11; x: 33; anchors.verticalCenter: parent.verticalCenter }
            Shape {
                x: 6; y: 6; width: 24; height: 24
                ShapePath {
                    strokeWidth: 2; strokeColor: "white"; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    startX: 12; startY: 2
                    PathAngleArc { centerX: 12; centerY: 12; radiusX: 10; radiusY: 10; startAngle: -90; sweepAngle: prefs.holdPower ? actions.progress*360 : 360 }
                }
            }
            MouseArea {
                id: hold; anchors.fill: parent
                onPressed: if (prefs.holdPower) ring.restart()
                onReleased: if (prefs.holdPower) { ring.stop(); actions.progress=0 }
                onCanceled: { ring.stop(); actions.progress=0 }
                onExited: if (pressed) { ring.stop(); actions.progress=0 }
                onClicked: if (!prefs.holdPower) actions.confirm()
            }
            NumberAnimation {
                id: ring; target: actions; property: "progress"; from: 0; to: 1; duration: 1200
                onFinished: if (hold.pressed && actions.pending>=0) actions.confirm()
            }
        }
        PillButton { objectName: "cancelPower"; label: "Cancel"; onClicked: actions.pending=-1 }
    }
    Row {
        visible: batteryService.busy; anchors.centerIn: parent; spacing: 10
        Image { width: 22; height: 22; source: "qrc:/assets/icons/island/"+actions.icons[Math.max(0,actions.last)]+".svg" }
        Text { text: batteryService.message; color: "white"; font.pixelSize: 15 }
        NumberAnimation on opacity { running: batteryService.busy && moving; from: 1; to: .4; duration: 400 }
    }
    property int last: 0
    onPendingChanged: { progress=0; if (pending>=0) last=pending }
}
