import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: view
    required property var backend
    property var linuxPower: null
    property bool reducedMotion: false
    property real availableHeight: Infinity
    implicitHeight: header.implicitHeight + spacing + Math.min(content.implicitHeight,
                        Math.max(0, availableHeight - header.implicitHeight - spacing))
    readonly property var snapshot: backend.data
    readonly property bool writable: backend.available && !backend.busy
    readonly property var cpu: snapshot.cpuPolicy || ({})
    property bool advancedCpu: false
    function cpuCanSet(key) {
        return !backend.busy && (!!cpu.helper || cpu[key + "Writable"] === true)
    }

    function cpuLabel(value) {
        if (value === "1") return qsTr("Enabled")
        if (value === "0") return qsTr("Disabled")
        if (value === "mixed") return qsTr("Mixed")
        return value || qsTr("Unavailable")
    }
    property int page: 0
    readonly property bool interacting: bodyHover.hovered || scrollArea.moving || scrollBar.pressed || backend.busy || !!linuxPower?.busy || activeFocusItem !== null
                                       || held.length > 0 || (page === 2 && (fanGraph.editing || fanGraph.dirty)) || restorePending
    property Item activeFocusItem: null
    property var held: []
    property string fan: "cpu"
    property bool restorePending: false
    readonly property string profile: snapshot.profile || ""
    property string selectedFanProfile: ""
    readonly property var curve: backend.fanProfile === selectedFanProfile ? (backend.fanCurves || {})[fan] || ({}) : ({})
    readonly property var fanProfiles: [
        { key: "quiet", label: qsTr("Quiet") },
        { key: "balanced", label: qsTr("Balanced") },
        { key: "performance", label: qsTr("Performance") }
    ]
    onFanChanged: resetEditor()
    onSelectedFanProfileChanged: resetEditor()
    onPageChanged: {
        scrollArea.contentY = 0
        advancedCpu = false
        restorePending = false
        if (page === 2) {
            if (!selectedFanProfile)
                selectedFanProfile = fanProfiles.some(item => item.key === profile) ? profile : "balanced"
            backend.loadFanProfile(selectedFanProfile)
        } else {
            backend.loadFanProfile("")
            if (page === 1 && linuxPower)
                linuxPower.refreshProfiles()
        }
    }

    function chooseFanProfile(key) {
        if (selectedFanProfile === key)
            return
        selectedFanProfile = key
        backend.loadFanProfile(key)
    }

    function linuxModeLabel(key) {
        return key === "power-saver" ? qsTr("Power Saver")
             : key === "balanced" ? qsTr("Balanced")
             : key === "performance" ? qsTr("Performance") : key
    }

    HoverHandler { id: bodyHover; blocking: false }

    function hold(item, active) {
        const updated = held.filter(control => control !== item)
        if (active)
            updated.push(item)
        held = updated
    }

    function resetEditor() {
        restorePending = false
        Qt.callLater(fanGraph.reset)
    }
    spacing: 9

    function metric(value, suffix, digits) {
        return typeof value === "number" ? value.toFixed(digits || 0) + suffix : "—"
    }

    component Caption: Text {
        wrapMode: Text.Wrap
        color: palette.windowText
        font.pixelSize: 12
    }

    component Meter: Rectangle {
        property real fraction: 0
        property color tint: palette.accent
        Layout.fillWidth: true
        implicitHeight: 4
        radius: 2
        color: palette.mid
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.fraction))
            height: parent.height
            radius: parent.radius
            color: parent.tint
        }
    }

    component MetricCard: Rectangle {
        default property alias body: column.data
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 250
        implicitHeight: column.implicitHeight + 24
        radius: 16
        color: palette.base
        ColumnLayout {
            id: column
            anchors.fill: parent
            anchors.margins: 12
            spacing: 6
        }
    }

    GridLayout {
        id: header
        columns: width < 470 ? 1 : 2
        Layout.fillWidth: true
        Caption { text: qsTr("CTRL  Hardware Control"); font.bold: true; Layout.fillWidth: true }
        SegmentedPills {
            namePrefix: "ctrlSection-"
            options: [
                { key: "0", label: qsTr("Monitor") },
                { key: "1", label: qsTr("Controls") },
                { key: "2", label: qsTr("Fan curves") }
            ]
            selectedKey: String(view.page)
            reducedMotion: view.reducedMotion
            onSelected: key => view.page = Number(key)
        }
    }

    component Section: Text {
        Layout.fillWidth: true
        color: palette.windowText
        font.pixelSize: 13
        font.bold: true
    }

    component TrackedCombo: QQC.ComboBox {
        id: combo
        property bool opensUp: false
        Layout.fillWidth: true
        popup.y: opensUp ? -popup.height : height
        readonly property bool holding: visible && (pressed || popup.visible)
        onHoldingChanged: view.hold(combo, holding)
        Component.onDestruction: view.hold(combo, false)
        enabled: view.writable && count > 0
    }

    QQC.ScrollView {
        id: scroll
        objectName: "ctrlScroll"
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(content.implicitHeight, Math.max(0, view.availableHeight - header.implicitHeight - view.spacing))
        clip: true
        contentWidth: availableWidth
        QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
        QQC.ScrollBar.vertical: QQC.ScrollBar {
            id: scrollBar
            policy: QQC.ScrollBar.AsNeeded
        }

        Flickable {
            id: scrollArea
            objectName: "ctrlScrollArea"
            contentWidth: width
            contentHeight: content.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: content
                width: Math.max(0, scrollArea.width - (scrollBar.visible ? scrollBar.width : 0))
                spacing: 9

                RowLayout {
                    visible: view.page === 0
                    Layout.fillWidth: true
                    spacing: 10
                    Repeater {
                        model: [
                            { label: qsTr("CPU"), key: "cpu", tint: "#9cbdf8" },
                            { label: qsTr("GPU"), key: "gpu", tint: "#92cdb5" }
                        ]
                        delegate: MetricCard {
                            id: card
                            required property var modelData
                            readonly property string key: modelData.key
                            readonly property var load: view.snapshot[key + "Load"]
                            Caption { text: card.modelData.label; color: palette.placeholderText }
                            Caption {
                                text: view.metric(view.snapshot[card.key + "Temp"], " °C", 1)
                                font.pixelSize: 28
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                            Meter { fraction: typeof card.load === "number" ? card.load / 100 : 0; tint: card.modelData.tint }
                            Caption { text: qsTr("Utilization   %1").arg(view.metric(card.load, "%")) }
                            Repeater {
                                model: [
                                    qsTr("Frequency   %1").arg(view.metric(view.snapshot[card.key + "MHz"], " MHz")),
                                    qsTr("Power   %1").arg(view.metric(view.snapshot[card.key + "Watts"], " W", 1)),
                                    qsTr("Fan speed   %1").arg(view.metric(view.snapshot[card.key + "Fan"], " RPM"))
                                ]
                                Caption { required property string modelData; text: modelData; color: palette.placeholderText }
                            }
                        }
                    }
                    MetricCard {
                        id: ram
                        Layout.preferredWidth: 210
                        readonly property bool available: typeof view.snapshot.ramUsed === "number" && view.snapshot.ramTotal > 0
                        readonly property real fraction: available ? view.snapshot.ramUsed / view.snapshot.ramTotal : 0
                        Caption { text: qsTr("RAM"); color: palette.placeholderText }
                        Caption { text: ram.available ? view.metric(ram.fraction * 100, "%") : "—"; font.pixelSize: 28; font.weight: Font.DemiBold }
                        Meter { fraction: ram.fraction }
                        Caption {
                            text: view.metric(view.snapshot.ramUsed, " GiB", 1) + " / " + view.metric(view.snapshot.ramTotal, " GiB", 1)
                            color: palette.placeholderText
                        }
                        Item { Layout.fillHeight: true }
                    }
                }

                GridLayout {
                    visible: view.page === 1 && !view.advancedCpu
                    Layout.fillWidth: true
                    columns: width >= 590 ? 2 : 1
                    columnSpacing: 22
                    rowSpacing: 12

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 390
                        Layout.alignment: Qt.AlignTop
                        spacing: 5

                        Section { text: qsTr("ASUS Platform Profile") }
                        Caption { Layout.fillWidth: true; text: qsTr("Firmware profile for cooling and ASUS power limits."); color: palette.placeholderText }
                        RowLayout {
                            Layout.fillWidth: true
                            Repeater {
                                model: view.snapshot.profiles || []
                                PillButton {
                                    required property string modelData
                                    objectName: "ctrlProfile-" + modelData
                                    text: view.fanProfiles.find(option => option.key === modelData)?.label || modelData
                                    checked: view.profile === modelData
                                    enabled: view.writable
                                    onClicked: view.backend.setProfile(modelData)
                                }
                            }
                            Caption { visible: !(view.snapshot.profiles || []).length; text: qsTr("Unavailable") }
                        }

                        Section { text: qsTr("Power limits"); Layout.topMargin: 5 }
                        Repeater {
                            model: [
                                { key: "ppt_apu_sppt", label: qsTr("APU Sustained Power Limit"), description: qsTr("Sustained power budget for the processor.") },
                                { key: "ppt_platform_sppt", label: qsTr("Platform Sustained Power Limit"), description: qsTr("Sustained power budget for the platform.") }
                            ]
                            HardwareSlider {
                                id: limit
                                objectName: modelData.key
                                required property var modelData
                                readonly property var attr: (view.snapshot.firmware || {})[modelData.key] || ({})
                                Layout.fillWidth: true
                                label: modelData.label
                                description: modelData.description
                                current: attr.value ?? 0
                                minimum: attr.min_value ?? 0
                                maximum: attr.max_value ?? 0
                                step: attr.scalar_increment ?? 1
                                unit: " W"
                                supported: typeof attr.value === "number" && typeof attr.min_value === "number" && typeof attr.max_value === "number"
                                canWrite: view.writable
                                canRestore: supported && typeof attr.default_value === "number"
                                onHoldingChanged: view.hold(limit, holding)
                                Component.onDestruction: view.hold(limit, false)
                                onApplied: value => view.backend.setFirmware(modelData.key, value)
                                onRestore: view.backend.setFirmware(modelData.key, 0, true)
                            }
                        }

                        Section { text: qsTr("Display and GPU"); Layout.topMargin: 5 }
                        Repeater {
                            model: [
                                { key: "panel_overdrive", label: qsTr("Panel Overdrive") },
                                { key: "gpu_mux_mode", label: qsTr("GPU MUX mode") },
                                { key: "dgpu_disable", label: qsTr("Disable discrete GPU") },
                                { key: "egpu_enable", label: qsTr("Enable external GPU") }
                            ]
                            RowLayout {
                                id: option
                                required property var modelData
                                readonly property var attr: (view.snapshot.firmware || {})[modelData.key] || ({})
                                readonly property var choices: attr.choices || []
                                visible: choices.length > 0 || modelData.key === "gpu_mux_mode" || modelData.key === "panel_overdrive"
                                Layout.fillWidth: true
                                Caption { text: option.modelData.label; Layout.fillWidth: true }
                                Caption { visible: option.choices.length === 0; text: qsTr("Unavailable") }
                                TrackedCombo {
                                    opensUp: true
                                    Layout.fillWidth: false
                                    visible: option.choices.length > 0
                                    model: option.choices.map(value => option.modelData.key === "gpu_mux_mode" ? String(value) : (value === 1 ? qsTr("On") : qsTr("Off")))
                                    currentIndex: option.choices.indexOf(option.attr.value)
                                    onActivated: view.backend.setFirmware(option.modelData.key, option.choices[currentIndex])
                                }
                                PillButton {
                                    visible: typeof option.attr.default_value === "number"
                                    enabled: view.writable
                                    text: qsTr("Default")
                                    onClicked: view.backend.setFirmware(option.modelData.key, 0, true)
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 320
                        Layout.alignment: Qt.AlignTop
                        spacing: 5
                        Section { text: qsTr("Linux Power Mode") }
                        TrackedCombo {
                            objectName: "ctrlLinuxMode"
                            readonly property var modes: view.linuxPower?.profiles || []
                            model: modes.length ? modes.map(view.linuxModeLabel) : [qsTr("Unavailable")]
                            currentIndex: modes.length ? modes.indexOf(view.linuxPower?.activeProfile || "") : 0
                            enabled: modes.length > 0 && !view.linuxPower.busy
                            onActivated: view.linuxPower.setProfile(modes[currentIndex])
                        }
                        Caption {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: palette.placeholderText
                            text: view.linuxPower?.error || (view.linuxPower?.profiles.length
                                  ? qsTr("Desktop power policy. It may also change the ASUS profile.")
                                  : qsTr("Power Profiles service is unavailable."))
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Section { text: qsTr("CPU Boost") }
                            Caption {
                                text: view.cpuLabel(view.cpu.boost)
                                color: palette.placeholderText
                            }
                            QQC.Switch {
                                objectName: "ctrlCpuBoost"
                                Accessible.name: qsTr("CPU Boost")
                                checkable: false
                                checked: view.cpu.boost === "1"
                                enabled: ["0", "1", "mixed"].includes(view.cpu.boost) && view.cpuCanSet("boost")
                                indicator: Rectangle {
                                    x: (parent.width - width) / 2
                                    y: (parent.height - height) / 2
                                    implicitWidth: 36
                                    implicitHeight: 20
                                    radius: height / 2
                                    color: parent.checked ? palette.accent : palette.button
                                    opacity: parent.enabled ? 1 : 0.45
                                    border.color: palette.accent
                                    border.width: parent.visualFocus ? 1 : 0
                                    Rectangle {
                                        x: parent.parent.checked ? parent.width - width - 3 : 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 14
                                        height: 14
                                        radius: width / 2
                                        color: palette.windowText
                                        Behavior on x {
                                            enabled: !view.reducedMotion
                                            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                                        }
                                    }
                                }
                                onClicked: view.backend.setCpuSetting("boost", view.cpu.boost === "1" ? "0" : "1")
                            }
                        }
                        Caption {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: palette.placeholderText
                            text: qsTr("%1 current · %2 policy cap · %3 supported maximum")
                                .arg(view.metric(view.snapshot.cpuMHz, " MHz"))
                                .arg(view.metric(view.snapshot.cpuLimitMHz, " MHz"))
                                .arg(view.metric(view.snapshot.cpuMaxMHz, " MHz"))
                        }
                        Caption {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            visible: !view.cpu.boost || (!view.cpu.helper && !view.cpu.boostWritable)
                            text: view.cpu.boost ? qsTr("CPU Boost is read-only. %1").arg(view.cpu.helperReason || "")
                                                : qsTr("No kernel CPU Boost control was found.")
                            color: palette.placeholderText
                        }
                        PillButton {
                            text: qsTr("Advanced CPU policies")
                            onClicked: view.advancedCpu = true
                        }
                        Section { text: qsTr("Battery"); Layout.topMargin: 5 }
                        HardwareSlider {
                            id: charge
                            Layout.fillWidth: true
                            label: qsTr("Charge limit")
                            description: qsTr("Stops charging at the selected level.")
                            current: view.snapshot.chargeLimit ?? 20
                            minimum: 20
                            maximum: 100
                            unit: "%"
                            supported: typeof view.snapshot.chargeLimit === "number"
                            canWrite: view.writable
                            onHoldingChanged: view.hold(charge, holding)
                            onApplied: value => view.backend.setChargeLimit(value)
                        }

                        Section { text: qsTr("Keyboard Aura"); Layout.topMargin: 5 }
                        HardwareSlider {
                            id: brightness
                            Layout.fillWidth: true
                            label: qsTr("Brightness")
                            description: qsTr("Level 0 turns the backlight off.")
                            current: view.snapshot.keyboard ?? 0
                            minimum: 0
                            maximum: view.snapshot.keyboardMax ?? 0
                            supported: typeof view.snapshot.keyboard === "number"
                            canWrite: view.writable
                            onHoldingChanged: view.hold(brightness, holding)
                            onApplied: value => view.backend.setKeyboardBrightness(value)
                        }
                        RowLayout {
                            visible: !!view.backend.staticAura
                            Caption { text: qsTr("Static color") }
                            QQC.TextField {
                                id: auraColor
                                objectName: "ctrlAuraColor"
                                placeholderText: qsTr("RGB hex")
                                maximumLength: 6
                                validator: RegularExpressionValidator { regularExpression: /[0-9a-fA-F]{6}/ }
                                enabled: view.writable
                                onActiveFocusChanged: view.trackFocus(auraColor)
                            }
                            PillButton {
                                text: qsTr("Apply")
                                enabled: auraColor.enabled && auraColor.acceptableInput
                                onClicked: view.backend.setAuraColor(auraColor.text)
                            }
                        }
                    }
                }

                ColumnLayout {
                    visible: view.page === 1 && view.advancedCpu
                    Layout.fillWidth: true
                    RowLayout {
                        Layout.fillWidth: true
                        Section { text: qsTr("Advanced CPU policies") }
                        PillButton {
                            width: 30; height: 30; padding: 0
                            icon.name: "go-previous-symbolic"
                            Accessible.name: qsTr("Back to controls")
                            onClicked: view.advancedCpu = false
                        }
                    }
                    Caption {
                        text: qsTr("Driver: %1 · AMD P-State: %2").arg(view.cpu.driver || "—").arg(view.cpu.pstate || "—")
                    }
                    Repeater {
                        model: [
                            { key: "epp", label: qsTr("Energy Performance Preference"), help: qsTr("A CPU performance versus efficiency hint.") },
                            { key: "governor", label: qsTr("Scaling Governor"), help: qsTr("Controls how the driver chooses CPU frequencies.") }
                        ]
                        RowLayout {
                            id: cpuRow
                            required property var modelData
                            readonly property var choices: view.cpu[modelData.key + "Choices"] || []
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true
                                Caption { text: cpuRow.modelData.label }
                                Caption { Layout.fillWidth: true; text: cpuRow.modelData.help; color: palette.placeholderText }
                            }
                            Caption { text: qsTr("Current: %1").arg(view.cpuLabel(view.cpu[cpuRow.modelData.key])) }
                            TrackedCombo {
                                Layout.fillWidth: false
                                model: cpuRow.choices.length ? cpuRow.choices : [qsTr("Unavailable")]
                                currentIndex: cpuRow.choices.indexOf(view.cpu[cpuRow.modelData.key])
                                enabled: cpuRow.choices.length > 0 && view.cpuCanSet(cpuRow.modelData.key)
                                onActivated: index => view.backend.setCpuSetting(cpuRow.modelData.key, cpuRow.choices[index])
                            }
                        }
                    }
                    Caption {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: view.backend.cpuDrift ? qsTr("CPU settings changed after application. CTRL will not reapply them automatically.")
                            : (view.backend.cpuManagers || []).length ? qsTr("Other power services can override these settings: %1.").arg(view.backend.cpuManagers.join(", "))
                            : qsTr("CPU preferences are applied once when you explicitly select a saved ASUS profile.")
                        color: palette.placeholderText
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Caption { Layout.fillWidth: true; text: qsTr("ASUS profile: %1").arg(view.profile || "—") }
                        PillButton {
                            text: qsTr("Save current CPU settings")
                            enabled: !view.backend.busy && view.fanProfiles.some(item => item.key === view.profile)
                            onClicked: view.backend.saveCpuPreset(true)
                        }
                        PillButton {
                            text: qsTr("Clear saved settings")
                            enabled: !view.backend.busy && !!view.backend.cpuPresetSaved
                            onClicked: view.backend.saveCpuPreset(false)
                        }
                    }
                }

                ColumnLayout {
                    visible: view.page === 2
                    Layout.fillWidth: true
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: view.fanProfiles
                            PillButton {
                                required property var modelData
                                objectName: "fanProfile-" + modelData.key
                                text: modelData.label
                                checked: view.selectedFanProfile === modelData.key
                                enabled: view.backend.available && !view.backend.busy
                                onClicked: view.chooseFanProfile(modelData.key)
                            }
                        }
                        Caption {
                            Layout.fillWidth: true
                            text: qsTr("Active ASUS profile: %1").arg(view.profile || "—")
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        PillButton {
                            text: qsTr("CPU fan")
                            checked: view.fan === "cpu"
                            onClicked: view.fan = "cpu"
                        }
                        PillButton {
                            text: qsTr("GPU fan")
                            checked: view.fan === "gpu"
                            onClicked: view.fan = "gpu"
                        }
                        Caption { Layout.fillWidth: true; text: !view.curve.points ? "" : view.curve.enabled ? qsTr("Custom curve enabled") : qsTr("Firmware fan control") }
                        QQC.Switch {
                            text: qsTr("Custom curve")
                            enabled: view.writable && !!view.curve.points
                            checked: !!view.curve.enabled
                            onClicked: view.backend.enableCurve(view.fan, view.selectedFanProfile, checked)
                        }
                    }

                    FanCurveGraph {
                        id: fanGraph
                        objectName: "fanCurveGraph"
                        Layout.fillWidth: true
                        source: view.curve.points || ""
                        editable: view.writable
                        tint: view.fan === "cpu" ? "#9cbdf8" : "#92cdb5"
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Caption {
                            Layout.fillWidth: true
                            text: !view.curve.points ? qsTr("No curve available.")
                                : fanGraph.stale ? qsTr("Curve changed outside CTRL. Reset the draft to reload.")
                                : fanGraph.selected >= 0
                                  ? qsTr("%1 °C · %2% duty").arg(fanGraph.points[fanGraph.selected].temp).arg(Math.round(fanGraph.points[fanGraph.selected].pwm * 100 / 255))
                                  : qsTr("Drag a point to adjust temperature and fan duty.")
                        }
                        PillButton {
                            text: qsTr("Reset draft")
                            enabled: fanGraph.dirty
                            onClicked: fanGraph.reset()
                        }
                        PillButton {
                            objectName: "applyFanCurve"
                            primary: true
                            text: qsTr("Apply curve")
                            enabled: view.writable && fanGraph.dirty && !fanGraph.stale && !fanGraph.editing
                            onClicked: view.backend.setCurve(view.fan, view.selectedFanProfile, fanGraph.serialized, fanGraph.savedCurve)
                        }
                        PillButton {
                            text: view.restorePending ? qsTr("Confirm restore") : qsTr("Restore firmware")
                            enabled: view.writable && (!!view.backend.fanCurves?.cpu?.points || !!view.backend.fanCurves?.gpu?.points)
                            onClicked: {
                                if (view.restorePending) {
                                    view.restorePending = false
                                    fanGraph.reset()
                                    view.backend.resetCurves(view.selectedFanProfile)
                                } else {
                                    view.restorePending = true
                                }
                            }
                        }
                        PillButton {
                            visible: view.restorePending
                            text: qsTr("Cancel")
                            onClicked: view.restorePending = false
                        }
                    }
                }

                Caption {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    visible: text.length > 0
                    text: view.backend.error || (!view.backend.available ? qsTr("ASUS service is unavailable. Controls are read-only.") : "")
                }

            }
        }
    }

    function trackFocus(item) {
        if (item.activeFocus)
            activeFocusItem = item
        else if (activeFocusItem === item)
            activeFocusItem = null
    }
}
