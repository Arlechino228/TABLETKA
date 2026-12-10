import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import "logic.js" as L

Item {
    id: tab

    property var timer
    property int setMinutes: 25
    readonly property bool windows: Qt.platform.os === "windows"
    readonly property bool active: timer.running || timer.paused
    readonly property real leftMs: timer.paused ? timer.pausedRemainingMs : timer.remainingMs
    readonly property string clock: active ? L.countdownText(leftMs) : setMinutes + ":00"

    Column {
        visible: !tab.windows
        anchors.horizontalCenter: parent.horizontalCenter
        y: 14
        spacing: 0

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property int split: tab.clock.lastIndexOf(":")
            Text {
                text: tab.clock.slice(0, parent.split)
                color: palette.windowText
                font.pixelSize: 84
                font.weight: Font.ExtraLight
                font.letterSpacing: -2
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.baseline: parent.children[0].baseline
                text: tab.clock.slice(parent.split)
                color: palette.placeholderText
                font.pixelSize: 40
                font.weight: Font.Light
                font.features: { "tnum": 1 }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: !tab.active ? "Drag the tape or scroll to set"
                : tab.timer.paused ? "Paused"
                : "Ends at " + Qt.formatTime(new Date(tab.timer.endMs), "HH:mm")
            color: palette.placeholderText
            font.pixelSize: 12
        }

        Item { width: 1; height: 22 }

        Tape {
            objectName: "tape"
            anchors.horizontalCenter: parent.horizontalCenter
            width: 640
            height: 56
            minutes: tab.active ? tab.leftMs / 60000 : tab.setMinutes
            interactive: !tab.active
            onPicked: m => tab.setMinutes = m
        }

        Item { width: 1; height: 18 }

        Row {
            visible: !tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                model: [1, 3, 5, 10, 15, 25, 45, 60]
                delegate: Pill {
                    required property int modelData
                    required property int index
                    objectName: "preset-" + modelData
                    height: 30
                    text: index === 7 ? modelData + " min" : String(modelData)
                    selected: tab.setMinutes === modelData
                    onClicked: tab.setMinutes = modelData
                }
            }
            Item { width: 4; height: 1 }
            Pill {
                objectName: "timerStart"
                text: "Start"
                primary: true
                onClicked: tab.timer.start(tab.setMinutes)
            }
            Pill {
                objectName: "pomodoroStart"
                height: 30
                text: "Pomodoro"
                toolTip: "25 minutes of focus, then a 5 minute break; every fourth break is 15 minutes"
                onClicked: tab.timer.startPomodoro()
            }
        }

        Text {
            objectName: "pomodoroPhase"
            visible: tab.active && tab.timer.pomodoro === true
            anchors.horizontalCenter: parent.horizontalCenter
            bottomPadding: 10
            text: !tab.timer.pomodoro ? "" : (tab.timer.phase === "work" ? "Focus" : tab.timer.phase === "longBreak" ? "Long break" : "Break") + " · round " + tab.timer.round
            color: tab.timer.phase === "work" ? "#ff6b5a" : "#30d158"
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        Row {
            visible: tab.active
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            Pill {
                objectName: "timerReset"
                iconName: "edit-undo"
                toolTip: "Reset"
                onClicked: tab.timer.reset()
            }
            Pill {
                objectName: "timerToggle"
                primary: true
                iconName: tab.timer.running ? "media-playback-pause" : "media-playback-start"
                text: tab.timer.running ? "Pause" : "Resume"
                onClicked: tab.timer.running ? tab.timer.pause() : tab.timer.resume()
            }
            Pill {
                objectName: "timerAdd1"
                text: "+1 min"
                onClicked: tab.timer.addMinutes(1)
            }
            Pill {
                objectName: "timerAdd5"
                text: "+5 min"
                onClicked: tab.timer.addMinutes(5)
            }
            Pill {
                objectName: "pomodoroSkip"
                visible: tab.timer.pomodoro === true
                text: "Skip"
                toolTip: "End this phase and start the next"
                onClicked: tab.timer.skipPhase()
            }
        }
    }

    Loader {
        active: tab.windows
        anchors.fill: parent
        sourceComponent: QQC.ScrollView {
            id: scroll
            clip: true
            contentWidth: availableWidth
            ColumnLayout {
                id: controls
                width: scroll.availableWidth
                spacing: 10
                property int seconds: hours.value * 3600 + minutes.value * 60 + secondsInput.value
                function loadDuration(value) {
                    hours.value = Math.min(99, Math.floor(value / 3600))
                    minutes.value = Math.floor(value / 60) % 60
                    secondsInput.value = value % 60
                }

                QQC.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: tab.active ? L.countdownText(tab.leftMs) : L.countdownText(controls.seconds * 1000)
                    font.pixelSize: Math.min(68, controls.width / 5)
                    font.weight: Font.Light
                    font.features: { "tnum": 1 }
                }
                QQC.Label {
                    Layout.alignment: Qt.AlignHCenter
                    color: palette.placeholderText
                    text: tab.timer.pomodoro ? (tab.timer.phase === "work" ? qsTr("Focus") : qsTr("Break"))
                          : tab.timer.paused ? qsTr("Paused") : tab.timer.running ? qsTr("Running") : qsTr("Set a duration")
                }
                GridLayout {
                    columns: 3
                    Layout.alignment: Qt.AlignHCenter
                    columnSpacing: 8
                    QQC.Label { text: qsTr("Hours") }
                    QQC.Label { text: qsTr("Minutes") }
                    QQC.Label { text: qsTr("Seconds") }
                    QQC.SpinBox { id: hours; objectName: "customHours"; to: 99; editable: true; live: true; Accessible.name: qsTr("Hours") }
                    QQC.SpinBox { id: minutes; objectName: "customMinutes"; to: 59; value: 25; editable: true; live: true; Accessible.name: qsTr("Minutes") }
                    QQC.SpinBox { id: secondsInput; objectName: "customSeconds"; to: 3599; editable: true; live: true; Accessible.name: qsTr("Seconds") }
                }
                Flow {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(controls.width, 520)
                    spacing: 8
                    PillButton {
                        objectName: "customTimerApply"
                        primary: true
                        enabled: controls.seconds > 0
                        text: tab.active ? qsTr("Apply duration") : qsTr("Start")
                        onClicked: tab.timer.setSeconds(controls.seconds)
                    }
                    PillButton {
                        visible: tab.active
                        text: tab.timer.running ? qsTr("Pause") : qsTr("Resume")
                        onClicked: tab.timer.running ? tab.timer.pause() : tab.timer.resume()
                    }
                    PillButton {
                        visible: tab.active
                        text: qsTr("Use remaining time")
                        onClicked: controls.loadDuration(Math.ceil(tab.leftMs / 1000))
                    }
                    PillButton { visible: tab.active; text: qsTr("Reset"); onClicked: tab.timer.reset() }
                    PillButton { visible: !tab.active; text: qsTr("Pomodoro"); onClicked: tab.timer.startPomodoro() }
                    PillButton { visible: tab.timer.pomodoro; text: qsTr("Skip phase"); onClicked: tab.timer.skipPhase() }
                }
                Flow {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(controls.width, 520)
                    spacing: 6
                    Repeater {
                        model: [1, 3, 5, 10, 15, 25, 45, 60]
                        PillButton {
                            required property int modelData
                            text: qsTr("%1 min").arg(modelData)
                            checked: controls.seconds === modelData * 60
                            onClicked: controls.loadDuration(modelData * 60)
                        }
                    }
                }
            }
        }
    }
}
