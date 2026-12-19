import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import ".."
import "../components"

SettingsPage {
    id: view
    title: qsTr("Island Shell")
    description: qsTr("Choose a layout and screen edge. The visual material is set in Appearance.")
    readonly property var shell: win.prefs.shell

    SettingsCard {
        theme: win.design
        QQC.Label { text: qsTr("Layout presets"); font.bold: true }
        GridLayout {
            Layout.fillWidth: true
            columns: width < 410 ? 2 : 3
            Repeater {
                model: [qsTr("Classic Island"), qsTr("Full Bar Island"), qsTr("Split Island"),
                        qsTr("Dock Island"), qsTr("Sidebar Island")]
                QQC.ItemDelegate {
                    id: option
                    required property int index
                    required property string modelData
                    objectName: "shellLayout-" + index
                    Layout.fillWidth: true
                    implicitHeight: 75
                    highlighted: view.shell.layout === index
                    onClicked: view.shell.layout = index
                    background: Rectangle {
                        radius: 10
                        color: option.highlighted ? win.design.selection : win.design.control
                        border.color: option.highlighted ? win.design.accent : win.design.line
                    }
                    contentItem: ColumnLayout {
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 33
                            radius: 6
                            color: win.design.canvas
                            Rectangle {
                                readonly property var geometry: [[.31, .06, .38, .32], [.06, .08, .88, .33],
                                    [.05, .06, .21, .29], [.35, .63, .30, .30],
                                    [.07, .08, .14, .84]][option.index]
                                x: parent.width * geometry[0]
                                y: parent.height * geometry[1]
                                width: parent.width * geometry[2]
                                height: parent.height * geometry[3]
                                radius: height / 3
                                color: win.design.accent
                            }
                            Repeater {
                                model: option.index === 2 ? [.39, .74] : []
                                Rectangle {
                                    required property real modelData
                                    x: parent.width * modelData
                                    y: parent.height * .06
                                    width: parent.width * .21
                                    height: parent.height * .29
                                    radius: 4
                                    color: win.design.accent
                                }
                            }
                        }
                        QQC.Label {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: (option.highlighted ? "✓  " : "") + option.modelData
                        }
                    }
                }
            }
        }
    }

    SettingsCard {
        theme: win.design
        QQC.Label { text: qsTr("Screen edge"); font.bold: true }
        GridLayout {
            Layout.alignment: Qt.AlignHCenter
            columns: 3
            Repeater {
                model: [["", -2], [qsTr("Top"), 0], ["", -2],
                        [qsTr("Left"), 2], [qsTr("Default"), -1], [qsTr("Right"), 3],
                        ["", -2], [qsTr("Bottom"), 1], ["", -2]]
                SettingsButton {
                    theme: win.design
                    required property var modelData
                    text: modelData[0]
                    opacity: modelData[1] === -2 ? 0 : 1
                    enabled: opacity > 0
                    checkable: true
                    checked: view.shell.edge === modelData[1]
                    onClicked: view.shell.edge = modelData[1]
                }
            }
        }
        QQC.Label { text: qsTr("Edge margin"); visible: !!win.smart }
        QQC.SpinBox {
            visible: !!win.smart
            from: 0
            to: 36
            value: win.smart?.prefs.margin ?? 0
            onValueModified: win.smart.prefs.margin = value
        }
    }
    SettingsCard {
        theme: win.design
        ShellSettings { Layout.fillWidth: true; prefs: view.shell; smart: win.smart; showPresetSelectors: false }
    }
}
