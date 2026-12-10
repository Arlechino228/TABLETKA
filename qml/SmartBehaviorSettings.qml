import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "smartbehavior.js" as S

ColumnLayout {
    id: view
    property var smart: null
    property string shortcutStatus: ""
    readonly property var prefs: smart?.prefs ?? S.defaults
    property string selectedApp: ""
    readonly property var rule: smart?.appRules[selectedApp] ?? ({})
    enabled: smart !== null
    spacing: 8

    function editRule(key, value) {
        if (selectedApp)
            smart.ruleSet(selectedApp, Object.assign({}, rule, { [key]: value }))
    }

    component Section: QQC.Label {
        font.bold: true
        Layout.topMargin: 8
    }

    Section { text: "Visibility mode" }
    QQC.ComboBox {
        visible: view.smart?.windows && view.prefs.mode === 1
        Layout.fillWidth: true
        Accessible.name: qsTr("Auto-hide action")
        model: [qsTr("Hide completely"), qsTr("Reduce opacity")]
        currentIndex: view.prefs.dimOnOverlap ? 1 : 0
        onActivated: index => view.prefs.dimOnOverlap = index === 1
    }
    QQC.ComboBox {
        Layout.fillWidth: true
        model: S.modes
        currentIndex: view.prefs.mode
        onActivated: index => view.prefs.mode = index
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: S.descriptions[view.prefs.mode] ?? ""
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: (view.smart?.available ? "Window detection active."
              : "Window detection is unavailable. Auto-Hide and App Rules need window detection. Reveal Adaptive Position from the tray or a shortcut.")
              + (view.smart?.reservationFailed ? " Windows refused the reserved space request."
                 : view.smart?.wayland ? "" : " Reserved Space is unavailable on this desktop.")
    }
    QQC.Label {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: view.shortcutStatus
    }

    Repeater {
        model: [
            { key: "reservedHeight", label: "Reserved height (logical px)", min: 20, max: 100, mode: 2 },
            { key: "clickOpacity", label: "Click-Through opacity (%)", min: 15, max: 100, mode: 3 }
        ]
        delegate: NumberRow {
            required property var modelData
            visible: view.prefs.mode === modelData.mode
            option: modelData
        }
    }

    Section { text: "Adaptive Position" }
    QQC.Label { text: "Preferred position" }
    QQC.ComboBox {
        Layout.fillWidth: true
        model: S.positions
        currentIndex: view.prefs.position
        onActivated: index => view.prefs.position = index
    }
    QQC.Label { text: "Size preset" }
    QQC.ComboBox {
        model: ["Manual", "Small", "Medium", "Large"]
        onActivated: index => {
            if (index === 0)
                return
            const sizes = [[96, 220, 26], [120, 420, 30], [160, 660, 36]]
            const [min, max, h] = sizes[index - 1]
            view.prefs.minWidth = min
            view.prefs.maxWidth = max
            view.prefs.minHeight = h
            currentIndex = 0
        }
    }
    component NumberRow: RowLayout {
        required property var option
        Layout.fillWidth: true
        QQC.Label {
            Layout.fillWidth: true
            text: option.label
            wrapMode: Text.Wrap
        }
        QQC.SpinBox {
            from: option.key === "maxWidth" ? view.prefs.minWidth : option.min
            to: option.key === "minWidth" ? view.prefs.maxWidth : option.max
            stepSize: option.step ?? 1
            value: view.prefs[option.key]
            editable: true
            Accessible.name: option.label
            onValueModified: view.prefs[option.key] = value
        }
    }

    Repeater {
        model: [
            { key: "minWidth", label: "Minimum island width", min: 88 },
            { key: "maxWidth", label: "Maximum island width", max: 900 },
            { key: "minHeight", label: "Minimum island height", min: 20, max: 80 },
            { key: "margin", label: "Screen edge margin", min: 0, max: 72 },
            { key: "duration", label: "Adaptive animation duration (ms)", min: 0, max: 800, step: 10 },
            { key: "repositionDelay", label: "Reposition delay (ms)", min: 0, max: 3000, step: 20 },
            { key: "returnDelay", label: "Return delay (ms)", min: 0, max: 4000, step: 20 },
            { key: "sensitivity", label: "Collision sensitivity (px)", min: 0, max: 64 }
        ]
        delegate: NumberRow {
            required property var modelData
            option: modelData
        }
    }
    component PreferenceSwitch: QQC.Switch {
        required property var option
        text: option.label
        checked: view.prefs[option.key]
        onToggled: view.prefs[option.key] = checked
    }
    Repeater {
        model: [
            { key: "resize", label: "Enable automatic resizing" },
            { key: "mini", label: "Enable mini mode" },
            { key: "browsers", label: "Enable browser detection" },
            { key: "restore", label: "Restore original position automatically" },
            { key: "shrinkFirst", label: "Prefer shrinking instead of moving" }
        ]
        delegate: PreferenceSwitch {
            required property var modelData
            option: modelData
        }
    }
    QQC.Button {
        text: "Preview adaptive behavior"
        onClicked: view.smart.preview()
    }
    QQC.Button {
        text: "Reset Adaptive Position to defaults"
        onClicked: view.smart.reset(true)
    }

    Section { text: "App Rules" }
    QQC.ComboBox {
        Layout.fillWidth: true
        model: ["Choose an application", ...new Set([...(view.smart?.seenApps ?? []), ...Object.keys(view.smart?.appRules ?? {})])]
        onActivated: index => {
            if (index > 0)
                view.selectedApp = currentText
        }
    }
    QQC.TextField {
        Layout.fillWidth: true
        placeholderText: "Application ID (for example org.mozilla.firefox)"
        text: view.selectedApp
        onEditingFinished: view.selectedApp = S.appId(text)
    }
    QQC.ComboBox {
        Layout.fillWidth: true
        enabled: !!view.selectedApp
        model: ["Use global visibility mode", ...S.modes]
        currentIndex: (view.rule.mode ?? -1) + 1
        onActivated: index => view.editRule("mode", index - 1)
    }
    QQC.ComboBox {
        Layout.fillWidth: true
        enabled: !!view.selectedApp
        model: ["Use global position", ...S.positions]
        currentIndex: (view.rule.position ?? -1) + 1
        onActivated: index => view.editRule("position", index - 1)
    }
    Repeater {
        model: [
            { key: "autoHide", label: "Auto-hide on overlap" },
            { key: "mini", label: "Use mini mode" },
            { key: "disabled", label: "Temporarily disable TABLETKA for this app" }
        ]
        delegate: QQC.Switch {
            required property var modelData
            enabled: !!view.selectedApp
            text: modelData.label
            checked: !!view.rule[modelData.key]
            onToggled: view.editRule(modelData.key, checked)
        }
    }
    QQC.Button {
        text: "Reset this application rule"
        enabled: !!view.selectedApp
        onClicked: view.smart.ruleSet(view.selectedApp, null)
    }

    Section { text: "General Smart Behavior" }
    Repeater {
        model: [
            { key: "fullscreen", label: "Hide in fullscreen applications" },
            { key: "locked", label: "Hide when screen is locked" },
            { key: "notifications", label: "Show notifications temporarily" },
            { key: "media", label: "Keep visible during media playback" },
            { key: "smooth", label: "Enable smooth transitions" },
            { key: "preventMove", label: "Prevent repositioning while interacting" }
        ]
        delegate: PreferenceSwitch {
            required property var modelData
            option: modelData
        }
    }
    Repeater {
        model: [
            { key: "hideDelay", label: "Hide delay (ms)", min: 0, max: 3000, step: 20 },
            { key: "showDelay", label: "Show delay (ms)", min: 0, max: 3000, step: 20 }
        ]
        delegate: NumberRow {
            required property var modelData
            option: modelData
        }
    }
    QQC.Button {
        text: "Reset all Smart Behavior settings"
        onClicked: view.smart.reset(false)
    }
}
