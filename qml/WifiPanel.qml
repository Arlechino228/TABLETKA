import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: view
    required property var backend
    property string backLabel: qsTr("Home")
    property var selected: null
    signal backRequested()
    readonly property bool interacting: area.hovered || backend.busy || password.activeFocus || selected !== null || list.moving
    spacing: 8
    Component.onCompleted: backend.refresh(true)
    HoverHandler { id: area; blocking: false }

    RowLayout {
        Layout.fillWidth: true
        PillButton {
            width: 30; height: 30; padding: 0
            icon.name: "go-previous-symbolic"
            Accessible.name: view.backLabel
            QQC.ToolTip.visible: hovered
            QQC.ToolTip.text: view.backLabel
            onClicked: view.backRequested()
        }
        QQC.Label { text: qsTr("Wi-Fi networks"); font.pixelSize: 19; Layout.fillWidth: true }
        PillButton { text: qsTr("Refresh"); enabled: !view.backend.busy; onClicked: view.backend.refresh(true) }
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: view.backend.error || (view.backend.busy ? qsTr("Working with NetworkManager…") : view.backend.networks.length ? "" : qsTr("No Wi-Fi networks found."))
        visible: text.length > 0
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(count * 39, 220)
        model: view.backend.networks
        spacing: 4
        clip: true
        QQC.ScrollBar.vertical: QQC.ScrollBar {}
        delegate: Rectangle {
            required property var modelData
            width: list.width - 12
            height: 35
            radius: 8
            color: palette.base
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 7
                QQC.Label {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: modelData.ssid + (modelData.active ? qsTr(" · Connected") : "")
                }
                QQC.Label { text: modelData.signal + "%" }
                QQC.Label { text: modelData.security === "--" || !modelData.security ? qsTr("Open") : modelData.security }
                PillButton {
                    text: modelData.active ? qsTr("Disconnect") : qsTr("Connect")
                    enabled: !view.backend.busy
                    onClicked: {
                        password.clear()
                        view.selected = null
                        if (modelData.active)
                            view.backend.disconnectNetwork(modelData.device)
                        else if (!modelData.security || modelData.security === "--")
                            view.backend.connectNetwork(modelData.bssid, modelData.device, "")
                        else
                            view.selected = modelData
                    }
                }
            }
        }
    }

    RowLayout {
        visible: view.selected !== null
        Layout.fillWidth: true
        QQC.Label { text: view.selected?.ssid || "" }
        QQC.TextField {
            id: password
            Layout.fillWidth: true
            echoMode: TextInput.Password
            placeholderText: qsTr("Password, or leave empty for a saved connection")
            enabled: !view.backend.busy
            onAccepted: if (enabled && view.selected) view.connectSelected()
        }
        PillButton { text: qsTr("Connect"); enabled: !view.backend.busy; onClicked: view.connectSelected() }
        PillButton { text: qsTr("Cancel"); onClicked: { password.clear(); view.selected = null } }
    }

    function connectSelected() {
        const network = selected
        const secret = password.text
        password.clear()
        selected = null
        backend.connectNetwork(network.bssid, network.device, secret)
    }
}
