import QtQuick
import "../components"
Column {
    spacing: 14
    id: behaviour
    readonly property var modes: ["Always Visible","Smart Transparency","Smart Hide","Completely Hidden","Manual Hide"]
    function assign(exe,mode) {
        let map=Object.assign({},smart.rules)
        if(mode<0) delete map[exe]
        else map[exe]=mode
        prefs.appRules=JSON.stringify(map)
    }
    Card {
        Label { text: "Browser Behaviour"; font.bold: true }
        Choice { options: behaviour.modes; current: prefs.browserMode; onPick: v=>prefs.browserMode=v }
        SwitchRow { title: "Hide when browser is maximized or fullscreen only"; checked: prefs.maxOnly; onToggle: prefs.maxOnly=!prefs.maxOnly }
        SwitchRow { title: "Hide only when overlapping browser controls"; checked: prefs.controlsOnly; onToggle: prefs.controlsOnly=!prefs.controlsOnly }
        SwitchRow { title: "Click character to hide"; checked: prefs.browserMode===4 || prefs.clickHide; onToggle: {
            if(prefs.browserMode===4) { prefs.browserMode=0; prefs.clickHide=false }
            else prefs.clickHide=!prefs.clickHide
        } }
        SwitchRow { title: "Peek Character"; checked: prefs.peekEnabled; onToggle: prefs.peekEnabled=!prefs.peekEnabled }
        Label { text: "Peek visibility" }
        Choice { options: ["12 px","16 px","18 px","20 px"]; current: [12,16,18,20].indexOf(prefs.peekSize); onPick: v=>prefs.peekSize=[12,16,18,20][v] }
        Label { text: "Hide animation speed" }
        Choice { options: ["Fast  250 ms","Normal  300 ms","Slow  350 ms"]; current: [250,300,350].indexOf(prefs.hideMs); onPick: v=>prefs.hideMs=[250,300,350][v] }
        SwitchRow { title: "Show notifications while hidden"; checked: prefs.showHidden; onToggle: prefs.showHidden=!prefs.showHidden }
        Label { text: desktop.shortcut ? "Restore shortcut" : "Restore shortcut unavailable    /    Tray > Restore island"; color: theme.muted }
        Choice { options: ["Ctrl + Alt + T","Ctrl + Alt + I","Ctrl + Alt + B"]; current: prefs.restoreKey; onPick: v=>prefs.restoreKey=v }
    }
    Card {
        Label { text: "Per-application behaviour"; font.bold: true }
        Label { text: "Enter an executable name, e.g. devenv.exe, WINWORD.EXE or explorer.exe"; color: theme.muted }
        Rectangle {
            width: parent.width; height: 34; radius: 8; color: theme.line
            TextInput {
                id: program
                anchors.fill: parent; anchors.margins: 7; clip: true
                color: theme.ink; selectByMouse: true
                readonly property string exe: text.trim().toLowerCase()
            }
        }
        Choice {
            enabled: program.exe.length>4 && program.exe.endsWith(".exe") && !program.exe.includes(",")
            opacity: enabled ? 1 : .45
            options: ["Add application","Add browser"]; current: -1
            onPick: v=>{
                if(v===0) behaviour.assign(program.exe,0)
                else if(!prefs.browserNames.split(",").includes(program.exe))
                    prefs.browserNames=[...prefs.browserNames.split(",").filter(Boolean),program.exe].join(",")
                program.clear()
            }
        }
        Repeater {
            model: prefs.browserNames.split(",").filter(Boolean)
            SwitchRow { title: "Browser    "+modelData; checked: true; onToggle: prefs.browserNames=prefs.browserNames.split(",").filter(e=>e!==modelData).join(",") }
        }
        Repeater {
            model: Object.keys(smart.rules)
            Column {
                width: parent.width; spacing: 6
                Label { text: modelData }
                Choice {
                    options: behaviour.modes.slice(0,4).concat(["Remove"])
                    current: smart.rules[modelData] ?? -1
                    onPick: v=>behaviour.assign(modelData,v===4 ? -1 : v)
                }
            }
        }
    }
    Card {
        Label { text: "Event duration" }
        Choice { options: ["2 s","3.5 s","5 s","8 s"]; current: [2000,3500,5000,8000].indexOf(prefs.eventTime); onPick: v=>prefs.eventTime=[2000,3500,5000,8000][v] }
        Label { text: "Prioritize" }
        Choice { options: ["System","Notifications","Music"]; current: prefs.priority; onPick: v=>prefs.priority=v }
        SwitchRow { title: "Queue recent events during fullscreen"; checked: prefs.deferred; onToggle: prefs.deferred=!prefs.deferred }
        SwitchRow { title: "Show Quick Shutdown on Home"; checked: prefs.quickShutdown; onToggle: prefs.quickShutdown=!prefs.quickShutdown }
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


