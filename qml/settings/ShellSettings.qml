import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: view
    required property var prefs
    property var smart: null
    property bool showPresetSelectors: true
    spacing: 10

    component Section: ColumnLayout {
        id: section
        property string title
        property string iconName
        Layout.fillWidth: true
        spacing: 6
        RowLayout {
            spacing: 8
            Kirigami.Icon {
                source: section.iconName
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
            }
            QQC.Label {
                text: section.title
                font.bold: true
                font.pixelSize: 14
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.alpha(Kirigami.Theme.textColor, 0.13)
        }
    }

    Section {
        visible: view.showPresetSelectors
        title: qsTr("Style")
        iconName: "preferences-desktop-theme"
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.ComboBox {
                Kirigami.FormData.label: qsTr("Preset")
                model: [qsTr("Classic Island"), qsTr("Full Bar Island"), qsTr("Split Island"),
                        qsTr("Dock Island"), qsTr("Sidebar Island")]
                currentIndex: view.prefs.layout
                onActivated: view.prefs.layout = currentIndex
            }
            QQC.ComboBox {
                Kirigami.FormData.label: qsTr("Position")
                model: [qsTr("Preset default"), qsTr("Top"), qsTr("Bottom"), qsTr("Left"), qsTr("Right")]
                currentIndex: view.prefs.edge + 1
                onActivated: view.prefs.edge = currentIndex - 1
            }
        }
    }

    Section {
        title: qsTr("Visible sections")
        iconName: "view-grid"
        GridLayout {
            Layout.fillWidth: true
            columns: width >= 340 ? 2 : 1
            rowSpacing: 0
            Repeater {
                model: [
                    ["pinned", qsTr("Pinned apps"), "pin"], ["running", qsTr("Running apps"), "preferences-system-windows"],
                    ["tray", qsTr("System tray"), "view-grid"], ["clock", qsTr("Clock"), "clock"],
                    ["notifications", qsTr("Notifications"), "notifications"], ["wifi", qsTr("Wi-Fi"), "network-wireless"],
                    ["bluetooth", qsTr("Bluetooth"), "network-bluetooth-symbolic"], ["volume", qsTr("Volume"), "audio-volume-high"],
                    ["battery", qsTr("Battery"), "battery"], ["media", qsTr("Media controls"), "media-playback-start"],
                    ["weather", qsTr("Weather shortcut"), "weather-few-clouds"], ["face", qsTr("Rail character"), "face-smile"]
                ]
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Kirigami.Icon {
                        source: parent.modelData[2]
                        Layout.preferredWidth: 16
                        Layout.preferredHeight: 16
                    }
                    QQC.CheckBox {
                        Layout.fillWidth: true
                        text: parent.modelData[1]
                        checked: view.prefs[parent.modelData[0]]
                        onToggled: view.prefs[parent.modelData[0]] = checked
                    }
                }
            }
        }
    }

    Section {
        title: qsTr("Behavior")
        iconName: "preferences-system-windows-behavior"
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.ComboBox {
                Kirigami.FormData.label: qsTr("Smart Behavior")
                enabled: !!view.smart
                model: view.smart ? view.smart.modes : []
                currentIndex: view.smart?.prefs.mode ?? -1
                onActivated: view.smart.prefs.mode = currentIndex
            }
            QQC.ComboBox {
                Kirigami.FormData.label: qsTr("Open panel")
                model: [qsTr("Preset default"), qsTr("Click"), qsTr("Hover or click")]
                currentIndex: view.prefs.hover + 1
                onActivated: view.prefs.hover = currentIndex - 1
            }
            QQC.ComboBox {
                Kirigami.FormData.label: qsTr("Close when switching apps")
                model: [qsTr("Preset default"), qsTr("Off"), qsTr("On")]
                currentIndex: view.prefs.closeOutside + 1
                onActivated: view.prefs.closeOutside = currentIndex - 1
            }
        }
        QQC.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.75
            text: qsTr("Extended presets keep the panel open. Side rails open on click.")
        }
    }

    Section {
        title: qsTr("Appearance")
        iconName: "preferences-desktop-color"
        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC.SpinBox {
                Kirigami.FormData.label: qsTr("Icon size")
                from: 0
                to: 28
                value: view.prefs.iconSize
                textFromValue: (value, locale) => value ? Number(value).toLocaleString(locale, "f", 0) : qsTr("Preset")
                onValueModified: view.prefs.iconSize = value
            }
            QQC.SpinBox {
                Kirigami.FormData.label: qsTr("Spacing")
                from: 0
                to: 14
                value: view.prefs.spacing
                textFromValue: (value, locale) => value ? Number(value).toLocaleString(locale, "f", 0) : qsTr("Preset")
                onValueModified: view.prefs.spacing = value
            }
            QQC.SpinBox {
                Kirigami.FormData.label: qsTr("Corner radius")
                from: 0
                to: 32
                value: view.prefs.radius
                textFromValue: (value, locale) => value ? Number(value).toLocaleString(locale, "f", 0) : qsTr("Preset")
                onValueModified: view.prefs.radius = value
            }
            QQC.Switch {
                Kirigami.FormData.label: qsTr("Section dividers")
                checked: view.prefs.separation
                onToggled: view.prefs.separation = checked
            }
        }
    }
}
