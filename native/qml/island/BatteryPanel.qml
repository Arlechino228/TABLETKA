import QtQuick
Rectangle {
    id: panel
    radius: 17; color: "#243340"
    property var status: desktop.power()
    readonly property var d: batteryService.data
    readonly property color muted: "#adbdcc"
    Connections { target: chargingService; function onChanged() { panel.status=desktop.power() } }
    Connections { target: batteryService; function onChanged() { panel.status=desktop.power() } }
    Text { x: 14; y: 10; text: "Battery & power"; color: "white"; font.pixelSize: 16 }
    BatteryGlyph { x: 14; y: 42; width: 100; height: 36 }
    Text { x: 126; y: 38; text: chargingService.percent>=0 ? chargingService.percent+"%" : "N/A"; font.pixelSize: 24; color: "white" }
    Text { x: 126; y: 67; text: panel.status.state; color: panel.muted; font.pixelSize: 11 }
    Column {
        x: 218; y: 39; spacing: 2
        Text { text: panel.d.rateLabel || "Battery rate"; color: panel.muted }
        Text { text: panel.d.rate || "N/A"; color: "white"; font.pixelSize: 18 }
    }
    Grid {
        x: 14; y: 90; columns: 2; columnSpacing: 21; rowSpacing: 4
        Repeater {
            model: [["Remaining",panel.status.left],["Full in",panel.d.eta],["Charger",panel.status.ac],["Health",panel.d.health],["Current",panel.d.capacity],["Full",panel.d.full],["Design",panel.d.design],["Cycles",panel.d.cycles],["Voltage",panel.d.voltage],["Battery temp",panel.d.temperature]]
            Item {
                width: 174; height: 15
                Text { text: modelData[0]; font.pixelSize: 11; color: panel.muted }
                Text { anchors.right: parent.right; font.pixelSize: 11; text: modelData[1] || "N/A"; color: "white" }
            }
        }
    }
    Text { x: 14; y: 194; text: "Power plan"; color: panel.muted; font.pixelSize: 12 }
    Rectangle {
        id: selector; x: 14; y: 215; width: 370; height: 32; color: "#304353"; radius: 11
        property bool opened: false
        property var plans: audioMixer.data.plans || []
        property var current: plans.find(p=>p.key===audioMixer.data.plan)
        Text {
            x: 10; width: parent.width-38; anchors.verticalCenter: parent.verticalCenter
            color: "white"; elide: Text.ElideRight
            text: selector.current?.name || panel.d.plan || "Unavailable"
        }
        Text { visible: selector.plans.length>0; anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; color: prefs.accent; text: selector.opened ? "-" : "+" }
        MouseArea { anchors.fill: parent; enabled: selector.plans.length>0; onClicked: selector.opened=!selector.opened }
    }
    ListView {
        x: 14; y: 249; width: 370; height: 97; z: 2; visible: selector.opened; clip: true
        model: selector.plans
        delegate: Rectangle {
            required property var modelData
            width: 370; height: 32; color: "#192938"; radius: 8
            Text { x: 10; anchors.verticalCenter: parent.verticalCenter; color: modelData.key===audioMixer.data.plan ? prefs.accent : "white"; text: modelData.name; textFormat: Text.PlainText; width: 349; elide: Text.ElideRight }
            MouseArea { anchors.fill: parent; enabled: !audioMixer.busy; onClicked: { audioMixer.act("plan",{key:modelData.key}); selector.opened=false } }
        }
    }
    Text { x: 14; y: 258; visible: !selector.opened; text: "Battery flow (W)   ·   charge / discharge"; color: panel.muted; font.pixelSize: 11 }
    Item {
        x: 14; y: 280; visible: !selector.opened; height: 36; width: 370; clip: true
        Rectangle { y: 18; height: 1; width: parent.width; color: "#537086" }
        Repeater {
            model: batteryService.history
            Rectangle {
                x: index*7.7; width: 6; radius: 2
                height: Math.min(18,Math.abs(modelData)*.45)
                y: modelData>0 ? 18-height : 18; color: modelData>0 ? "#65d599" : prefs.accent
            }
        }
        Text { visible: !batteryService.history.length; anchors.centerIn: parent; text: "N/A"; color: panel.muted }
    }
    Text { x: 14; y: 324; visible: !selector.opened; width: 370; elide: Text.ElideRight; color: "#ff9d98"; text: audioMixer.message || (batteryService.busy ? "" : batteryService.message); font.pixelSize: 11 }
}
