import QtQuick
Item {
    id: nav
    objectName: "topNavigation"
    property int current
    property color ink
    property color muted
    readonly property int power: chargingService.percent
    property string date: desktop.calendar(0).shortDate
    signal navigate(int index)
    signal configure()
    Connections {
        target: desktop
        function onChanged() { nav.date=desktop.calendar(0).shortDate }
    }
    Rectangle {
        width: tabs.width+8; height: 38; radius: 19; color: "#243340"
        Row {
            id: tabs; anchors.centerIn: parent; spacing: 4
            Repeater {
                model: ["home","music","timer","bell","calendar","weather","more"]
                PillButton {
                    objectName: "nav-"+modelData; icon: modelData; quiet: true; property int targetIndex: index===5 ? 7 : index===6 ? 5 : index
                    selected: nav.current===targetIndex
                    expandedLabel: ["Home","Music","Timer","Notifications","Calendar","Weather","More"][index]
                    label: selected ? expandedLabel : ""
                    onClicked: nav.navigate(targetIndex)
                    Rectangle {
                        visible: index===3 && notices.unread>0
                        anchors.right: parent.right; y: 0; width: 15; height: 15; radius: 8; color: "#ffb647"
                        Text { anchors.centerIn: parent; font.pixelSize: 10; text: notices.unread; color: "#171e28" }
                    }
                }
            }
        }
    }
    Row {
        anchors.centerIn: parent; spacing: 8
        Text { text: desktop.clock; color: nav.ink; font.pixelSize: 15; font.weight: Font.DemiBold }
        Text { anchors.verticalCenter: parent.verticalCenter; text: nav.date; color: nav.muted; font.pixelSize: 13 }
    }
    Row {
        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
        Rectangle {
            objectName: "batteryIndicator"
            visible: nav.power>=0 && prefs.batteryIcon
            anchors.verticalCenter: parent.verticalCenter
            width: readout.implicitWidth+12; height: 30; radius: 15
            color: batteryHit.pressed ? "#435a6d" : batteryHit.containsMouse || nav.current===6 ? "#304353" : "transparent"
            scale: batteryHit.pressed ? .96 : 1
            Behavior on color { enabled: moving; ColorAnimation { duration: 110 } }
            Behavior on scale { enabled: moving; NumberAnimation { duration: 90 } }
            Row {
                id: readout; anchors.centerIn: parent; spacing: 5
                Image { objectName: "batteryIcon"; source: "qrc:/assets/icons/island/battery.svg"; width: 18; height: 18 }
                Text { objectName: "batteryPercent"; text: nav.power+"%"; color: nav.ink; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea {
                id: batteryHit; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: nav.navigate(6)
            }
        }
        PillButton { icon: "search"; quiet: true; onClicked: nav.navigate(8) }
        PillButton { objectName: "gear"; icon: "settings"; quiet: true; onClicked: nav.configure() }
    }
}
