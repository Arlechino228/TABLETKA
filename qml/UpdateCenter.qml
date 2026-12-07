import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts

ColumnLayout {
    id: view
    property var updater: null
    property string confirmation: ""
    enabled: updater !== null
    spacing: 8

    Repeater {
        model: [
            [qsTr("Installed version"), view.updater?.currentVersion],
            [qsTr("Available version"), view.updater?.availableVersion],
            [qsTr("Operating system"), view.updater?.platform],
            [qsTr("Architecture"), view.updater?.architecture],
            [qsTr("Installation"), view.updater?.installation],
            [qsTr("Last check"), view.updater?.checkedAt],
            [qsTr("Package size"), view.updater?.packageSize > 0
                ? qsTr("%1 MiB").arg((view.updater.packageSize / 1048576).toFixed(2)) : ""],
            [qsTr("Verification"), view.updater?.ready ? qsTr("Ed25519 and SHA-256 verified")
                : view.updater?.manifestVerified ? qsTr("Ed25519 manifest verified") : qsTr("No verified offer")]
        ]
        delegate: QQC.Label {
            required property var modelData
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: qsTr("%1: %2").arg(modelData[0]).arg(modelData[1] || "—")
        }
    }

    QQC.Label { text: qsTr("Update channel") }
    QQC.ComboBox {
        Layout.fillWidth: true
        enabled: !!view.updater && !view.updater.busy
        model: [qsTr("Stable"), qsTr("Beta"), qsTr("Development")]
        currentIndex: view.updater?.channel ?? 0
        onActivated: index => view.updater.channel = index
    }

    Repeater {
        model: [["automaticCheck", qsTr("Automatically check for updates")],
                ["automaticDownload", qsTr("Automatically download updates")],
                ["notifications", qsTr("Notify when an update is available")]]
        delegate: QQC.Switch {
            required property var modelData
            text: modelData[1]
            checked: !!view.updater?.[modelData[0]]
            onToggled: view.updater[modelData[0]] = checked
        }
    }

    RowLayout {
        QQC.Label { text: qsTr("Check interval (hours)") }
        QQC.SpinBox {
            from: 1
            to: 168
            value: view.updater?.interval ?? 24
            editable: true
            onValueModified: view.updater.interval = value
        }
    }

    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: view.updater?.status ?? ""
        visible: text.length > 0
    }

    QQC.ProgressBar {
        Layout.fillWidth: true
        visible: !!view.updater?.busy || !!view.updater?.ready
        indeterminate: !!view.updater?.busy && view.updater.progress === 0
        value: view.updater?.progress ?? 0
    }

    Flow {
        Layout.fillWidth: true
        spacing: 5
        PillButton { text: qsTr("Check now"); enabled: !!view.updater && !view.updater.busy; onClicked: view.updater.check() }
        PillButton { text: qsTr("Download"); enabled: !!view.updater?.canDownload; onClicked: view.updater.download() }
        PillButton { text: qsTr("Cancel"); enabled: !!view.updater?.busy; onClicked: view.updater.cancel() }
        PillButton {
            text: qsTr("Install update")
            enabled: !!view.updater?.canInstall && view.updater.ready && !view.updater.busy
            onClicked: view.confirmation = "install"
        }
        PillButton {
            text: qsTr("Restore previous version")
            enabled: !!view.updater?.canRollback
            onClicked: view.confirmation = "rollback"
        }
        PillButton { text: qsTr("Restart TABLETKA"); enabled: !!view.updater && !view.updater.busy; onClicked: view.updater.restart() }
    }

    QQC.Label {
        Layout.fillWidth: true
        visible: view.confirmation !== ""
        wrapMode: Text.Wrap
        text: view.confirmation === "install" ? qsTr("Install the verified package and restart TABLETKA?")
              : qsTr("Restore the previous executable and restart TABLETKA?")
    }
    RowLayout {
        visible: view.confirmation !== ""
        PillButton { text: qsTr("Cancel"); onClicked: view.confirmation = "" }
        PillButton {
            text: qsTr("Confirm")
            onClicked: {
                const action = view.confirmation
                view.confirmation = ""
                if (action === "install")
                    view.updater.install()
                else
                    view.updater.rollback()
            }
        }
    }

    QQC.Label {
        visible: text.length > 0 && !!view.updater?.notes
        text: qsTr("Changelog")
        font.bold: true
    }
    QQC.Label {
        Layout.fillWidth: true
        visible: text.length > 0
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: view.updater?.notes ?? ""
    }

    QQC.Label { text: qsTr("Update history"); font.bold: true }
    QQC.Label {
        visible: !view.updater?.history?.length
        text: qsTr("No updates recorded.")
    }
    Repeater {
        model: (view.updater?.history ?? []).slice().reverse()
        delegate: QQC.Label {
            required property var modelData
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: [modelData.date, modelData.version, modelData.status, modelData.details].filter(Boolean).join(" · ")
        }
    }
    PillButton { text: qsTr("Reset update settings"); enabled: !!view.updater && !view.updater.busy; onClicked: view.updater.reset() }
}
