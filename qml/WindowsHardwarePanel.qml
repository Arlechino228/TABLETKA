import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: view
    required property var backend
    property bool reducedMotion: false
    property real availableHeight: Infinity
    property string source: "ac"
    property bool advanced: false
    property bool showDiagnostics: false
    readonly property var snapshot: backend.data || ({})
    readonly property var power: snapshot.windowsPower?.[source] || ({})
    readonly property bool presetSupport: !!(power.modeWritable || power.boostWritable || power.minWritable || power.maxWritable)
    readonly property bool writable: !backend.busy && !backend.readOnly
    readonly property bool interacting: hover.hovered || scrollBar.pressed || body.moving
                                        || backend.busy || nameField.activeFocus || minimum.activeFocus || maximum.activeFocus
                                        || sourcePicker.popup.visible || modePicker.popup.visible
                                        || boostPicker.popup.visible || presetPicker.popup.visible
                                        || automaticPicker.popup.visible
    readonly property var modes: [
        { key: "efficiency", label: qsTr("Best power efficiency") },
        { key: "balanced", label: qsTr("Balanced") },
        { key: "performance", label: qsTr("Best performance") }
    ]
    readonly property var boostModes: [
        qsTr("Disabled"), qsTr("Enabled"), qsTr("Aggressive"),
        qsTr("Efficient enabled"), qsTr("Efficient aggressive"),
        qsTr("Aggressive at guaranteed"), qsTr("Efficient aggressive at guaranteed")
    ]
    readonly property var supportedBoosts: (power.boostOptions || []).map(value => ({ value: value, label: boostModes[value] }))
    property string factoryProfile: "balanced"
    readonly property var firmware: snapshot.firmware || ({})
    readonly property var factory: firmware.profiles?.[factoryProfile] || ({})
    readonly property var presets: backend.presets || []
    readonly property var selected: presets[presetPicker.currentIndex]
    readonly property var automaticChoices: [
        { id: "", name: qsTr("Off") }
    ].concat(presets)

    function metric(value, units) {
        return typeof value === "number" ? value + units : qsTr("N/A")
    }

    implicitHeight: header.implicitHeight + spacing + scroll.Layout.preferredHeight
    spacing: 9

    component Action: PillButton { reducedMotion: view.reducedMotion }

    component Caption: Text {
        color: palette.windowText
        font.pixelSize: 12
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }

    RowLayout {
        id: header
        Layout.fillWidth: true
        Caption { text: qsTr("Hardware & Performance"); font.bold: true }
        Action {
            text: qsTr("Diagnostics")
            checked: view.showDiagnostics
            onClicked: view.showDiagnostics = !view.showDiagnostics
        }
    }

    HoverHandler { id: hover; blocking: false }

    QQC.ScrollView {
        id: scroll
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(content.implicitHeight, Math.max(0, view.availableHeight - header.implicitHeight - view.spacing))
        contentWidth: availableWidth
        clip: true
        QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
        QQC.ScrollBar.vertical: QQC.ScrollBar { id: scrollBar; policy: QQC.ScrollBar.AsNeeded }

        Flickable {
            id: body
            contentWidth: width
            contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: content
                width: Math.max(0, body.width - (scrollBar.visible ? scrollBar.width : 0))
                spacing: 7

                RowLayout {
                    visible: !view.showDiagnostics
                    Layout.fillWidth: true
                    Repeater {
                        model: [
                            { label: qsTr("CPU"), key: "cpu" },
                            { label: qsTr("GPU"), key: "gpu" },
                            { label: qsTr("Chassis"), key: "chassis" }
                        ]
                        Rectangle {
                            id: card
                            required property var modelData
                            visible: modelData.key !== "chassis" || typeof view.snapshot.chassisFan === "number"
                            Layout.fillWidth: true
                            implicitHeight: metrics.implicitHeight + 20
                            implicitWidth: metrics.implicitWidth + 24
                            color: palette.base
                            radius: 16
                            ColumnLayout {
                                id: metrics
                                anchors.fill: parent
                                anchors.margins: 10
                                Caption {
                                    text: card.modelData.label
                                    color: palette.placeholderText
                                }
                                Caption {
                                    objectName: card.modelData.key + "FanSpeed"
                                    text: view.metric(view.snapshot[card.modelData.key + "Fan"], qsTr(" RPM"))
                                    font.pixelSize: 18
                                }
                                Caption {
                                    visible: card.modelData.key !== "chassis"
                                    text: qsTr("Temperature  %1").arg(view.metric(view.snapshot[card.modelData.key + "Temp"], qsTr(" °C")))
                                }
                                Caption {
                                    visible: card.modelData.key === "cpu" && typeof view.snapshot.cpuClockMhz === "number"
                                    text: qsTr("Windows clock  %1 MHz").arg(Math.round(view.snapshot.cpuClockMhz || 0))
                                    QQC.ToolTip.visible: clockHover.hovered
                                    QQC.ToolTip.text: qsTr("Windows-reported processor throttle clock, not measured effective core frequency.")
                                    HoverHandler { id: clockHover }
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    visible: view.showDiagnostics
                    Layout.fillWidth: true
                    QQC.Switch {
                        objectName: "hardwareReadOnly"
                        text: qsTr("Read-only diagnostics")
                        checked: view.backend.readOnly
                        enabled: !view.backend.busy && !view.backend.readOnlyLocked
                        onClicked: view.backend.readOnly = checked
                    }
                    RowLayout {
                        Action {
                            text: qsTr("Refresh")
                            onClicked: view.backend.refresh()
                        }
                        Action {
                            text: qsTr("Copy report")
                            enabled: !!view.backend.diagnostics
                            onClicked: view.backend.copyDiagnostics()
                        }
                    }
                    Caption {
                        objectName: "hardwareDiagnostics"
                        text: view.backend.diagnostics || qsTr("Reading hardware diagnostics…")
                        textFormat: Text.PlainText
                    }
                }

                RowLayout {
                    visible: !view.showDiagnostics
                    Layout.fillWidth: true
                    Caption {
                        text: qsTr("ASUS firmware profile  %1").arg(view.snapshot.profile || qsTr("N/A"))
                    }
                    Action {
                        objectName: "windowsAdvancedPower"
                        text: qsTr("Windows power settings")
                        checked: view.advanced
                        onClicked: view.advanced = !view.advanced
                    }
                }

                ColumnLayout {
                    visible: !view.showDiagnostics && !!view.firmware.profiles
                    Layout.fillWidth: true
                    Caption { text: qsTr("ASUS firmware · validation required"); font.bold: true }
                    Caption { text: view.firmware.performance?.reason || qsTr("Native transport discovery pending") }
                    QQC.ComboBox {
                        objectName: "factoryProfilePicker"
                        Layout.fillWidth: true
                        model: ["balanced", "silent", "turbo"]
                        currentIndex: model.indexOf(view.factoryProfile)
                        onActivated: index => view.factoryProfile = model[index]
                        Accessible.name: qsTr("Factory curve profile (read-only preview)")
                    }
                    Repeater {
                        model: ["cpu", "gpu"]
                        ColumnLayout {
                            id: factoryFan
                            required property string modelData
                            readonly property var capability: view.factory[modelData] || ({})
                            Layout.fillWidth: true
                            Caption { text: (factoryFan.modelData === "cpu" ? qsTr("CPU factory curve") : qsTr("GPU factory curve")) + " · " + (factoryFan.capability.access || qsTr("Unavailable")) }
                            FanCurveGraph {
                                objectName: factoryFan.modelData + "FactoryCurve"
                                Layout.fillWidth: true
                                source: factoryFan.capability.graph || ""
                                editable: false
                            }
                            Caption { text: factoryFan.capability.reason || qsTr("Unavailable"); color: palette.placeholderText }
                        }
                    }
                    QQC.Switch {
                        objectName: "customFirmwareLimits"
                        text: qsTr("Custom SPL / SPPT / FPPT (validation required)")
                        checked: false
                        enabled: false
                        QQC.ToolTip.visible: hovered
                        QQC.ToolTip.text: qsTr("SPL: sustained watts; SPPT: slow temporary watts; FPPT: short boost watts. Valid ranges, defaults and recovery have not been verified for this BIOS.")
                    }
                    Caption { text: qsTr("Firmware writes remain disabled in the application. Use the separate interactive hardware probe to validate one command and its recovery; diagnostics never unlock controls automatically.") }
                }

                ColumnLayout {
                    visible: !view.showDiagnostics && view.advanced
                    Layout.fillWidth: true
                    spacing: 6

                    QQC.ComboBox {
                        id: sourcePicker
                        objectName: "windowsPowerSource"
                        Layout.fillWidth: true
                        model: [qsTr("Plugged in"), qsTr("On battery")]
                        onActivated: index => view.source = index === 0 ? "ac" : "dc"
                    }
                    QQC.ComboBox {
                        id: modePicker
                        objectName: "windowsPowerMode"
                        Layout.fillWidth: true
                        visible: typeof view.power.mode === "string"
                        enabled: view.writable && !!view.power.modeWritable
                        textRole: "label"
                        model: view.modes
                        currentIndex: model.findIndex(mode => mode.key === view.power.mode)
                        Accessible.name: qsTr("Windows power mode")
                        QQC.ToolTip.visible: hovered
                        QQC.ToolTip.text: qsTr("Sets the Windows preference for energy efficiency or performance.")
                        onActivated: index => view.backend.applyPower(view.source, { mode: model[index].key })
                    }
                    QQC.ComboBox {
                        id: boostPicker
                        objectName: "windowsBoost"
                        Layout.fillWidth: true
                        visible: typeof view.power.boost === "number"
                        enabled: view.writable && !!view.power.boostWritable
                        model: view.supportedBoosts
                        textRole: "label"
                        currentIndex: model.findIndex(option => option.value === view.power.boost)
                        Accessible.name: qsTr("CPU boost")
                        displayText: qsTr("CPU boost  %1").arg(currentText || qsTr("N/A"))
                        QQC.ToolTip.visible: hovered
                        QQC.ToolTip.text: qsTr("Controls how Windows requests CPU performance above the nominal level.")
                        onActivated: index => view.backend.applyPower(view.source, { boost: model[index].value })
                    }
                    GridLayout {
                        visible: typeof view.power.min === "number" && typeof view.power.max === "number"
                        Layout.fillWidth: true
                        columns: 2
                        Caption { text: qsTr("Minimum CPU performance (%)") }
                        QQC.SpinBox {
                            id: minimum
                            from: 0
                            to: 100
                            editable: true
                            enabled: view.writable && !!view.power.minWritable
                            value: view.power.min ?? 0
                            Accessible.name: qsTr("Minimum CPU performance (%)")
                            QQC.ToolTip.visible: hovered
                            QQC.ToolTip.text: qsTr("Sets the lower processor performance bound in the current Windows plan.")
                        }
                        Caption { text: qsTr("Maximum CPU performance (%)") }
                        QQC.SpinBox {
                            id: maximum
                            from: 0
                            to: 100
                            editable: true
                            enabled: view.writable && !!view.power.maxWritable
                            value: view.power.max ?? 100
                            Accessible.name: qsTr("Maximum CPU performance (%)")
                            QQC.ToolTip.visible: hovered
                            QQC.ToolTip.text: qsTr("Sets the upper processor performance bound in the current Windows plan.")
                        }
                        Action {
                            text: qsTr("Apply CPU bounds")
                            enabled: view.writable && minimum.value <= maximum.value
                                     && (minimum.value !== view.power.min || maximum.value !== view.power.max)
                            onClicked: {
                                const changes = {}
                                if (minimum.value !== view.power.min)
                                    changes.min = minimum.value
                                if (maximum.value !== view.power.max)
                                    changes.max = maximum.value
                                view.backend.applyPower(view.source, changes)
                            }
                        }
                    }
                    Caption {
                        visible: typeof view.power.mode !== "string" && typeof view.power.boost !== "number"
                                 && typeof view.power.min !== "number" && typeof view.power.max !== "number"
                        text: qsTr("Windows power settings are unavailable.")
                    }
                    Caption { visible: view.presetSupport; text: qsTr("Windows power presets"); font.bold: true }
                    RowLayout {
                        visible: view.presetSupport
                        QQC.ComboBox {
                            id: presetPicker
                            Layout.fillWidth: true
                            textRole: "name"
                            model: view.presets
                        }
                        Action {
                            text: qsTr("Apply preset")
                            enabled: view.writable && !!view.selected
                                     && (view.selected.custom ? (!view.selected.mode || !!view.power.modeWritable)
                                     && (view.selected.min === undefined || !!view.power.minWritable)
                                     && (view.selected.max === undefined || !!view.power.maxWritable)
                                     && (view.selected.boost === undefined || !!view.power.boostWritable)
                                     : (!!view.power.modeWritable || !!view.power.boostWritable))
                            onClicked: view.backend.applyPreset(view.selected.id, view.source)
                        }
                    }
                    QQC.TextField {
                        id: nameField
                        visible: view.presetSupport
                        Layout.fillWidth: true
                        placeholderText: qsTr("Preset name")
                        maximumLength: 64
                    }
                    Flow {
                        visible: view.presetSupport
                        Layout.fillWidth: true

                        spacing: 5
                        Action {
                            text: qsTr("Save current")
                            enabled: nameField.text.trim().length > 0
                                     && !!(view.power.modeWritable || view.power.minWritable || view.power.maxWritable || view.power.boostWritable)
                            onClicked: view.backend.savePreset(nameField.text, view.source)
                        }
                        Action {
                            text: qsTr("Rename")
                            enabled: nameField.text.trim().length > 0 && !!view.selected?.custom
                            onClicked: view.backend.editPreset(view.selected.id, nameField.text, false, view.source)
                        }
                        Action {
                            text: qsTr("Duplicate")
                            enabled: nameField.text.trim().length > 0 && !!view.selected
                                     && (view.selected.custom || !!view.power.modeWritable || !!view.power.boostWritable)
                            onClicked: view.backend.editPreset(view.selected.id, nameField.text, true, view.source)
                        }
                        Action {
                            text: qsTr("Delete")
                            enabled: !!view.selected?.custom
                            onClicked: view.backend.deletePreset(view.selected.id)
                        }
                    }
                    Caption {
                        visible: view.presetSupport
                        text: view.source === "ac" ? qsTr("Preset when plugged in") : qsTr("Preset on battery")
                    }
                    QQC.ComboBox {
                        id: automaticPicker
                        visible: view.presetSupport
                        Layout.fillWidth: true
                        textRole: "name"
                        model: view.automaticChoices
                        currentIndex: Math.max(0, model.findIndex(item => item.id === view.backend.automaticProfiles?.[view.source]))
                        onActivated: index => view.backend.setAutomaticProfile(view.source, model[index].id)
                    }
                    QQC.CheckBox {
                        visible: view.presetSupport
                        text: qsTr("Apply the assigned preset when TABLETKA starts")
                        checked: view.backend.applyAtStartup
                        onClicked: view.backend.applyAtStartup = checked
                    }
                }

                Caption {
                    visible: text.length > 0
                    text: view.backend.lastResult || view.backend.error || ""
                }
            }
        }
    }
}
