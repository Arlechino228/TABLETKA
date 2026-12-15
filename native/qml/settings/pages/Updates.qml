import QtQuick
import "../components"

Column {
    id: page
    spacing: 14
    readonly property var client: updateService
    readonly property var channels: ["Stable", "Beta", "Development"]
    readonly property bool downloading: !!client && client.status === "Downloading"
    function size(bytes) { return (bytes / 1048576).toFixed(2) + " MB" }

    component Detail: Row {
        property string title
        property string value
        width: parent.width
        Label { width: parent.width * .48; text: parent.title; color: theme.muted }
        Label {
            width: parent.width * .52; text: parent.value
            horizontalAlignment: Text.AlignRight; textFormat: Text.PlainText
        }
    }

    Card {
        Row {
            spacing: 12
            Image { source: "qrc:/src/app/tabletka.ico"; width: 52; height: 52; currentFrame: 5; mipmap: true }
            Column {
                width: 220; spacing: 2; anchors.verticalCenter: parent.verticalCenter
                Label { text: "TABLETKA"; font.pixelSize: 19; font.bold: true }
                Label { text: "Windows Edition"; color: theme.muted }
            }
        }
        Rectangle { width: parent.width; height: 1; color: theme.line }
        Detail { title: "Installed version"; value: Qt.application.version }
        Detail { title: "Latest available version"; value: client?.availableVersion || "\u2014" }
        Detail { title: "Update channel"; value: channels[client?.channel ?? 2] }
        Detail { title: "Architecture"; value: "Windows x64" }
        Detail { title: "Installation type"; value: client?.installation || "Local Development" }
        Detail {
            title: "Last checked"
            value: client?.checkedAt ? Qt.formatDateTime(new Date(client.checkedAt), "dd MMM yyyy, HH:mm") : "Never"
        }
        Rectangle { width: parent.width; height: 1; color: theme.line }
        Label {
            text: client?.status || "Ready to check"; font.weight: Font.DemiBold
            textFormat: Text.PlainText
            onTextChanged: if (prefs.transitions) fade.restart()
            NumberAnimation { id: fade; target: parent; property: "opacity"; from: .55; to: 1; duration: 160 }
        }
        Choice {
            enabled: !!client && (!client.busy || page.downloading || client.status.startsWith("Checking"))
            opacity: enabled ? 1 : .5
            current: 0
            options: [client?.busy ? (enabled ? "Cancel" : client.status) : "Check for updates"]
            onPick: client.busy ? client.cancel() : client.check()
        }
        Label {
            visible: !!client && !client.canInstall
            text: "Installation requires a registered Setup or a marked Portable copy with the update helper. You can check and verify downloads here."
            color: theme.muted; font.pixelSize: 13
        }
    }
    Card {
        visible: !!client?.manifestVerified
        Label { text: "TABLETKA " + (client?.availableVersion || ""); font.bold: true }
        Label {
            text: (client?.published || "") + "   /   " + page.size(client?.packageSize || 0)
            color: theme.muted
        }
        Rectangle {
            visible: page.downloading
            width: parent.width; height: 5; radius: 3; color: theme.line
            Rectangle {
                height: 5; radius: 3; color: prefs.accent
                width: parent.width * (client?.progress || 0)
                Behavior on width { NumberAnimation { duration: 100 } }
            }
        }
        Label {
            visible: page.downloading
            text: Math.floor((client?.progress || 0)*100) + "%    " + page.size(client?.speed || 0) + "/s"
        }
        Choice {
            visible: !!client?.newer && !client.busy
            enabled: !!client && (client.ready ? client.canInstall : client.canDownload)
            opacity: enabled ? 1 : .45
            options: [client?.ready ? "Install update" : "Download update"]
            current: 0
            onPick: client.ready ? client.install() : client.download()
        }
        Label { visible: !!client?.ready && client.canInstall; text: "TABLETKA will close and restart after installation."; color: theme.muted }
        Label { text: "Release notes"; font.bold: true }
        Label { text: client?.notes || "No release notes provided."; textFormat: Text.PlainText; wrapMode: Text.Wrap; color: theme.muted }
    }
    Card {
        enabled: !!client
        Label { text: "Automatic Updates"; font.bold: true }
        SwitchRow { title: "Automatically check for updates"; checked: client?.automaticCheck ?? false; onToggle: client.automaticCheck = !checked }
        SwitchRow { title: "Notify when updates are available"; checked: client?.notifications ?? false; onToggle: client.notifications = !checked }
        SwitchRow { title: "Automatically download updates"; checked: client?.automaticDownload ?? false; onToggle: client.automaticDownload = !checked }
        Label { text: "Update channel" }
        Choice { enabled: !client?.busy; options: page.channels; current: client?.channel ?? 2; onPick: v => client.channel = v }
    }
}
