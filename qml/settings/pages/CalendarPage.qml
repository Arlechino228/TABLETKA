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
    title: "Calendar"
    SettingsCard {
        theme: win.design
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.ComboBox {
                objectName: "holidayCountry"
                Kirigami.FormData.label: "Holidays and festivals:"
                textRole: "label"
                valueRole: "key"
                readonly property string autoKey: L.holidayCountry("auto", Qt.locale().name)
                model: [{ key: "auto", label: "Automatic" + (autoKey ? " (" + L.holidayLabel(autoKey) + ")" : "") }, { key: "", label: "None" }]
                       .concat(L.HOLIDAY_COUNTRIES.map(c => ({ key: c.key, label: c.label })))
                currentIndex: Math.max(0, model.findIndex(m => m.key === win.prefs.calendar.holidays))
                onActivated: win.prefs.calendar.holidays = currentValue
            }
            SettingCheck {
                objectName: "observances"
                text: "Include festivals and religious days, not only public holidays"
                enabled: L.holidayCountry(win.prefs.calendar.holidays, Qt.locale().name) !== ""
                checked: win.prefs.calendar.observances
                onToggled: win.prefs.calendar.observances = checked
            }
            SliderRow {
                Kirigami.FormData.label: "Check for changes every:"
                from: 5; to: 120; suffix: " min"
                value: win.prefs.calendar.refreshMinutes
                onMoved: v => win.prefs.calendar.refreshMinutes = v
            }
            // One child for the whole list: rows added later would otherwise land at the end of the form.
            ColumnLayout {
                Kirigami.FormData.label: "Calendars:"
                Kirigami.FormData.labelAlignment: Qt.AlignTop
                QQC.Label {
                    visible: win.calendarUrls.length === 0
                    text: "None yet"
                    opacity: 0.7
                }
                Repeater {
                    model: win.calendarUrls
                    delegate: RowLayout {
                        required property string modelData
                        QQC.Switch {
                            text: L.calendarLabel(modelData)
                            checked: !win.disabledUrls.includes(modelData)
                            onToggled: win.prefs.calendar.disabled = win.toggled(win.disabledUrls, modelData, !checked)
                        }
                        QQC.ToolButton {
                            icon.name: "edit-delete-remove"
                            text: "Remove"
                            display: QQC.AbstractButton.IconOnly
                            QQC.ToolTip.text: text
                            QQC.ToolTip.visible: hovered
                            onClicked: {
                                win.prefs.calendar.icsUrls = win.calendarUrls.filter(u => u !== modelData)
                                win.prefs.calendar.disabled = win.disabledUrls.filter(u => u !== modelData)
                            }
                        }
                    }
                }
            }
            RowLayout {
                Kirigami.FormData.label: "Add a calendar:"
                QQC.TextField {
                    id: newUrl
                    Layout.preferredWidth: 240
                    // It's a secret link, so keep it off the screen.
                    echoMode: TextInput.Password
                    placeholderText: "Secret address in iCal format"
                    onAccepted: addButton.clicked()
                }
                PillButton {
                    id: addButton
                    text: "Add"
                    enabled: /^https?:\/\//.test(newUrl.text.trim()) && !win.calendarUrls.includes(newUrl.text.trim())
                    onClicked: {
                        win.prefs.calendar.icsUrls = win.calendarUrls.concat([newUrl.text.trim()])
                        newUrl.clear()
                    }
                }
            }
            QQC.Label {
                text: "Google Calendar → Settings → your calendar → Integrate calendar → Secret address in iCal format."
                wrapMode: Text.Wrap
                Layout.maximumWidth: 300
                opacity: 0.7
                font: Kirigami.Theme.smallFont
            }
            RowLayout {
                visible: win.calendar !== null && win.calendarUrls.length > 0
                PillButton {
                    text: "Refresh now"
                    icon.name: "view-refresh"
                    onClicked: win.calendar.refresh()
                }
                QQC.Label {
                    opacity: 0.7
                    text: !win.calendar || !win.calendar.loaded ? ""
                        : win.calendar.ok ? "Updated " + Qt.formatTime(win.calendar.lastSuccess, "HH:mm")
                        : "Couldn't reach the calendar"
                }
            }
        }
    }

}
