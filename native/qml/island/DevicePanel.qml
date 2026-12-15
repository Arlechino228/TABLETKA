import QtQuick
Rectangle {
    id: view
    radius: 16; color: "#243340"
    readonly property bool wifi: root.controlPanel===1
    readonly property var service: wifi ? networkService : bluetoothService
    readonly property var info: service.data
    readonly property bool working: service.busy || !!info.scanning || !!info.connecting
    property var selected: null
    function closePrompt() {
        secret.clear()
        selected=null
        root.dialogOpen=false
    }
    function join(row) {
        if(row.connected) service.act("disconnect")
        else if(row.secure && !row.saved) {
            selected=row
            root.dialogOpen=true
            secret.forceActiveFocus()
        } else service.act("join",{key:row.key})
    }
    function confirm() {
        if(!secret.text || !selected || service.busy)return
        service.act("join",{key:selected.key,password:secret.text})
        closePrompt()
    }
    Component.onDestruction: if(selected) root.dialogOpen=false
    PillButton { objectName: "panelBack"; x: 10; y: 10; icon: "back"; onClicked: {view.closePrompt();root.controlPanel=0} }
    Text { x: 47; y: 16; color: "white"; font.pixelSize: 15; font.bold: true; text: view.wifi ? "Wi-Fi networks" : "Bluetooth devices" }
    PillButton {
        anchors.right: parent.right; anchors.rightMargin: 12; y: 10
        enabled: !view.working && !!view.info.on && !view.selected
        label: view.info.connecting ? "Connecting" : view.info.scanning ? "Scanning" : view.service.busy ? "Working..." : "Scan"
        onClicked: view.service.act("scan")
    }
    Rectangle {
        y: 44; height: 2; radius: 1; width: 84; color: prefs.accent
        visible: view.working
        NumberAnimation on x { from: 12; to: 316; duration: 980; loops: Animation.Infinite; running: view.working && moving && view.visible }
    }
    PillButton {
        visible: view.wifi && !!view.info.connected && !view.info.name && !view.selected
        label: "Disconnect"
        anchors.right: parent.right; anchors.rightMargin: 86; y: 10
        enabled: !view.service.busy && !view.info.connecting
        onClicked: view.service.act("disconnect")
    }
    Text {
        id: message
        x: 14; y: 49; width: parent.width-28; color: "#ffcb99"; font.pixelSize: 12
        wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText
        text: view.service.message || (!view.info.on && !view.service.busy ? "Check the adapter and Windows radio settings." : "")
    }
    ListView {
        id: list
        x: 10; y: 54+message.implicitHeight; width: parent.width-20; height: parent.height-y-50
        model: view.info.rows || []
        spacing: 5; clip: true; boundsBehavior: Flickable.StopAtBounds
        delegate: Column {
            required property var modelData
            required property int index
            id: row
            width: list.width
            Text {
                visible: !view.wifi && (row.index===0 || list.model[row.index-1]?.group!==row.modelData.group)
                height: 25; verticalAlignment: Text.AlignVCenter
                text: row.modelData.group || ""; color: prefs.accent; font.bold: true; font.pixelSize: 12
            }
            Rectangle {
                height: 57; width: parent.width; radius: 11; color: "#192938"
                Image {
                    x: 10; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18
                    source: "qrc:/assets/icons/island/"+(view.wifi ? (row.modelData.secure ? "lock" : "wifi") : row.modelData.icon || "bluetooth")+".svg"
                }
                Text {
                    x: 36; y: 8; width: buttons.x-42; font.pixelSize: 13; font.weight: Font.DemiBold
                    color: "white"; text: row.modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight
                }
                Text {
                    x: 36; y: 30; width: buttons.x-42; font.pixelSize: 11; color: "#b1c2d1"; elide: Text.ElideRight
                    text: row.modelData.profileOnly ? "Saved profile   /   Range unknown" : view.wifi ? (row.modelData.connected ? "Connected   " : row.modelData.saved ? "Saved   " : "")+row.modelData.signal+"%   "+row.modelData.security :
                          (row.modelData.le ? "Bluetooth LE" : "Bluetooth")+(row.modelData.percent!==undefined ? "   "+row.modelData.percent+"%" : "")
                }
                Row {
                    id: buttons
                    anchors.right: parent.right; anchors.rightMargin: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 5
                    PillButton {
                        visible: !view.wifi && !!row.modelData.le && row.modelData.group==="Connected"
                        icon: "battery"; enabled: !view.service.busy
                        onClicked: view.service.act("battery",{key:row.modelData.key})
                    }
                    PillButton {
                        readonly property bool pair: row.modelData.group==="Available"
                        readonly property bool nativeJoin: !!row.modelData.connected || !!row.modelData.supported
                        readonly property bool canLink: !!row.modelData.le && (row.modelData.group==="Paired" || !!row.modelData.held)
                        enabled: !view.service.busy && !view.info.connecting
                        label: view.wifi ? (row.modelData.connected ? "Disconnect" : nativeJoin ? "Connect" : "Windows")
                              : pair && row.modelData.canPair ? "Pair" : canLink ? (row.modelData.held ? "Release GATT" : "Connect LE") : "Windows"
                        onClicked: {
                            if(view.wifi && nativeJoin)view.join(row.modelData)
                            else if(!view.wifi && pair && row.modelData.canPair)view.service.act("pair",{key:row.modelData.key})
                            else if(!view.wifi && canLink)view.service.act(row.modelData.held?"release":"link",{key:row.modelData.key})
                            else Qt.openUrlExternally(view.wifi ? "ms-settings:network-wifi" : "ms-settings:bluetooth")
                        }
                    }
                }
            }
        }
        Text {
            visible: !list.count && !view.working
            anchors.centerIn: parent; color: "#b1c2d1"; text: view.wifi ? "No networks listed" : "No devices listed"
        }
    }
    Row {
        x: 12; y: parent.height-41; spacing: 6
        PillButton { label: "Windows settings"; onClicked: Qt.openUrlExternally(view.wifi ? "ms-settings:network-wifi" : "ms-settings:bluetooth") }
        PillButton { visible: view.wifi && !!view.info.denied; label: "Allow location"; onClicked: view.service.permission("location") }
        PillButton { label: "Privacy"; onClicked: Qt.openUrlExternally(view.wifi ? "ms-settings:privacy-location" : "ms-settings:privacy-radios") }
    }
    Rectangle {
        visible: !!view.selected; anchors.fill: parent; radius: 16; color: "#243340"
        MouseArea { anchors.fill: parent }
        Column {
            anchors.centerIn: parent; width: parent.width-40; spacing: 14
            Text { text: view.selected?.name || ""; textFormat: Text.PlainText; color: "white"; width: parent.width; elide: Text.ElideRight; font.pixelSize: 17 }
            Text { text: "Windows will save this network for your account."; color: "#b1c2d1"; width: parent.width; wrapMode: Text.Wrap }
            Rectangle {
                width: parent.width; height: 40; radius: 10; color: "#162634"; border.color: prefs.accent
                TextInput {
                    id: secret
                    anchors.fill: parent; anchors.margins: 10; color: "white"; clip: true
                    maximumLength: 64; echoMode: TextInput.Password; passwordMaskDelay: 0
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                    onAccepted: view.confirm()
                    Keys.onEscapePressed: view.closePrompt()
                    Text { visible: !secret.text; text: "Wi-Fi password"; color: "#b1c2d1" }
                }
            }
            Row {
                spacing: 8
                PillButton { label: "Cancel"; onClicked: view.closePrompt() }
                PillButton { label: "Connect"; primary: true; enabled: !!secret.text && !view.service.busy; onClicked: view.confirm() }
            }
        }
    }
}
