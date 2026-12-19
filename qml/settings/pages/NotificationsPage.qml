import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Dialogs
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import QtCore
import org.kde.kirigami as Kirigami
import "../.."
import ".."
import "../components"
import "../../characters.js" as C
import "../../logic.js" as L

SettingsPage {
    id: pageView
    title: "Alerts"
    SettingsCard {
        theme: win.design
        Kirigami.FormLayout {
            Layout.fillWidth: true
            Repeater {
                model: [
                    { key: "levels", label: "Volume and brightness (hides Plasma's box)" },
                    { key: "notifications", label: "Notifications (hides Plasma's popups)" },
                    { key: "privacy", label: "Microphone and camera in use" },
                    { key: "devices", label: "Bluetooth devices connecting" },
                    { key: "meetings", label: "Join button for meetings" },
                    { key: "power", label: "Charger plugged in or out" },
                    { key: "jobs", label: "Downloads and file copies" }
                ]
                delegate: QQC.CheckBox {
                    required property var modelData
                    required property int index
                    Kirigami.FormData.label: index === 0 ? "Show alerts:" : ""
                    text: modelData.label
                    checked: win.prefs.show[modelData.key]
                    onToggled: win.prefs.show[modelData.key] = checked
                }
            }

            // What still comes in front of a full-screen game or film.
            Item { Kirigami.FormData.isSection: true }
            Repeater {
                model: [
                    { key: "levels", label: "Volume and brightness" },
                    { key: "jobs", label: "Downloads and file copies" },
                    { key: "privacy", label: "Microphone and camera in use" },
                    { key: "devices", label: "Bluetooth devices connecting" },
                    { key: "power", label: "Charger plugged in or out" },
                    { key: "allNotifications", label: "Show all notifications" }
                ]
                delegate: QQC.CheckBox {
                    required property var modelData
                    required property int index
                    objectName: "fullScreen-" + modelData.key
                    Kirigami.FormData.label: index === 0 ? "Over full-screen apps:" : ""
                    text: modelData.label
                    checked: win.prefs.fullScreen[modelData.key]
                    onToggled: win.prefs.fullScreen[modelData.key] = checked
                }
            }
            ColumnLayout {
                Kirigami.FormData.label: "Urgent apps:"
                spacing: 0
                QQC.Label {
                    visible: win.knownApps.length === 0
                    text: "Apps show up here once they send a notification."
                    opacity: 0.7
                }
                Repeater {
                    model: win.knownApps
                    delegate: RowLayout {
                        id: urgent
                        required property var modelData
                        QQC.CheckBox {
                            id: urgentBox
                            objectName: "urgentApp-" + urgent.modelData.key
                            enabled: !win.prefs.fullScreen.allNotifications
                            checked: win.urgentApps.includes(urgent.modelData.key)
                            onToggled: win.prefs.fullScreen.urgent = win.toggled(win.urgentApps, urgent.modelData.key, checked)
                        }
                        Kirigami.Icon {
                            enabled: urgentBox.enabled
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: Kirigami.Units.iconSizes.small
                            source: urgent.modelData.icon || "preferences-desktop-notification"
                            fallback: "preferences-desktop-notification"
                        }
                        QQC.Label {
                            enabled: urgentBox.enabled
                            text: urgent.modelData.name
                        }
                    }
                }
            }

            Item { Kirigami.FormData.isSection: true }
            QQC.CheckBox {
                objectName: "historySave"
                Kirigami.FormData.label: "History:"
                text: "Save notifications"
                checked: win.prefs.history.save
                onToggled: win.prefs.history.save = checked
            }
            QQC.ComboBox {
                objectName: "historyDays"
                Kirigami.FormData.label: "Keep them for:"
                enabled: win.prefs.history.save
                textRole: "label"
                valueRole: "days"
                readonly property var choices: [
                    { days: 1, label: "1 day" },
                    { days: 7, label: "7 days" },
                    { days: 30, label: "30 days" }
                ]
                model: choices
                // indexOfValue() gives -1 before the model loads, so the index is found by hand.
                currentIndex: Math.max(0, choices.findIndex(c => c.days === win.prefs.history.days))
                onActivated: win.prefs.history.days = currentValue
            }
            // Switching a kind or an app off only stops new ones; what is saved stays.
            Repeater {
                model: [
                    { key: "system", label: "System" },
                    { key: "apps", label: "Apps" },
                    { key: "others", label: "Others" }
                ]
                delegate: ColumnLayout {
                    id: kind
                    required property var modelData
                    required property int index
                    Kirigami.FormData.label: index === 0 ? "Save from:" : ""
                    spacing: 0
                    QQC.CheckBox {
                        objectName: "historyKind-" + kind.modelData.key
                        text: kind.modelData.label
                        enabled: win.prefs.history.save
                        checked: win.prefs.history[kind.modelData.key]
                        onToggled: win.prefs.history[kind.modelData.key] = checked
                    }
                    Repeater {
                        model: win.knownApps.filter(a => a.kind === kind.modelData.key)
                        delegate: RowLayout {
                            id: app
                            required property var modelData
                            Layout.leftMargin: Kirigami.Units.gridUnit * 1.5
                            QQC.CheckBox {
                                id: appBox
                                objectName: "historyApp-" + app.modelData.key
                                enabled: win.prefs.history.save && win.prefs.history[kind.modelData.key]
                                checked: !win.offApps.includes(app.modelData.key)
                                onToggled: win.prefs.history.off = win.toggled(win.offApps, app.modelData.key, !checked)
                            }
                            Kirigami.Icon {
                                enabled: appBox.enabled
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: Kirigami.Units.iconSizes.small
                                source: app.modelData.icon || "preferences-desktop-notification"
                                fallback: "preferences-desktop-notification"
                            }
                            QQC.Label {
                                enabled: appBox.enabled
                                text: app.modelData.name
                            }
                        }
                    }
                }
            }
        }
    }

}
