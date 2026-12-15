import QtQuick
import "../components"

Column {
    id: updatesPage
    spacing: 14
    readonly property var service: updateService
    Card {
        Label { text: "TABLETKA   ·   "+Qt.application.version; font.bold: true }
        Label { text: updatesPage.service ? updatesPage.service.installation : "Local build. Install Setup or Portable for signed updates."; color: theme.muted }
    }
    Loader {
        width: parent.width; active: !!updatesPage.service
        sourceComponent: Card {
            property var client: updatesPage.service
            Label { text: client.status || "Check for updates"; textFormat: Text.PlainText }
            Label { visible: !!client.notes; text: client.notes; textFormat: Text.PlainText; color: theme.muted }
            Choice {
                current: -1
                options: [client.busy ? "Cancel" : client.ready ? "Install and restart" : client.canDownload ? "Download" : "Check for updates"]
                onPick: {
                    if(client.busy)client.cancel()
                    else if(client.ready)client.install()
                    else if(client.canDownload)client.download()
                    else client.check()
                }
            }
            Label { text: "Update channel" }
            Choice { enabled: !client.busy; options: ["Stable","Beta","Development"]; current: client.channel; onPick: v=>client.channel=v }
            SwitchRow { title: "Check automatically"; checked: client.automaticCheck; onToggle: client.automaticCheck=!client.automaticCheck }
            SwitchRow { title: "Download automatically"; checked: client.automaticDownload; onToggle: client.automaticDownload=!client.automaticDownload }
            SwitchRow { title: "Notify me about updates"; checked: client.notifications; onToggle: client.notifications=!client.notifications }
        }
    }
}
