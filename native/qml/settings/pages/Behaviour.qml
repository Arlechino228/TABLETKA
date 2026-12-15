import QtQuick
import "../components"
Column {
    spacing: 14
    Card {
        Label { text: "Event duration" }
        Choice { options: ["2 s","3.5 s","5 s","8 s"]; current: [2000,3500,5000,8000].indexOf(prefs.eventTime); onPick: v=>prefs.eventTime=[2000,3500,5000,8000][v] }
        Label { text: "Prioritize" }
        Choice { options: ["System","Notifications","Music"]; current: prefs.priority; onPick: v=>prefs.priority=v }
        SwitchRow { title: "Queue recent events during fullscreen"; checked: prefs.deferred; onToggle: prefs.deferred=!prefs.deferred }
        Label { text: "Power confirmation" }
        Choice { options: ["Hold to confirm","Confirm button"]; current: prefs.holdPower ? 0 : 1; onPick: v=>prefs.holdPower=v===0 }
    }
    Card {
        SwitchRow { title: "Expand on hover"; checked: prefs.autoExpand; onToggle: prefs.autoExpand=!prefs.autoExpand }
        SwitchRow { title: "Animations"; checked: prefs.animations; onToggle: prefs.animations=!prefs.animations }
        Label { text: "Right-click the header for Settings. With hover disabled, click to expand or collapse."; color: theme.muted }
    }
    Card {
        Label { text: "Timing   ·   milliseconds"; font.bold: true }
        Timing { title: "Hover delay"; value: prefs.hoverDelay; onEditedValue: v=>prefs.hoverDelay=v }
        Timing { title: "Collapse delay"; value: prefs.collapseDelay; onEditedValue: v=>prefs.collapseDelay=v }
        Timing { title: "Expansion"; value: prefs.expandDuration; onEditedValue: v=>prefs.expandDuration=v }
        Timing { title: "Collapse"; value: prefs.collapseDuration; onEditedValue: v=>prefs.collapseDuration=v }
    }
    Card {
        SwitchRow { title: "Caps Lock notifications"; checked: prefs.caps; onToggle: prefs.caps=!prefs.caps }
        SwitchRow { title: "Num Lock notifications"; checked: prefs.num; onToggle: prefs.num=!prefs.num }
        SwitchRow { title: "Scroll Lock notifications"; checked: prefs.scrollLock; onToggle: prefs.scrollLock=!prefs.scrollLock }
        SwitchRow {
            title: "Application notifications"
            checked: prefs.apps && notices.connected
            onToggle: {
                if(checked) { prefs.apps=false; notices.disconnectListener() }
                else { prefs.apps=true; if(!notices.connected) notices.request() }
            }
        }
    }
}
