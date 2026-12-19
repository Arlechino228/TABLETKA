import QtQuick
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami
import "logic.js" as L

// Saved notifications as NotificationHistory.groups gives them, one card per app. Changes go out as signals.
Item {
    id: tab

    property bool reducedMotion: false
    property var groups: []
    property real lastSeen: 0
    property var now: () => Date.now()
    readonly property int newCount: groups.reduce((n, g) => n + L.newCount(g.rows, lastSeen), 0)

    signal openRequested(string id, string desktopEntry, string origin)
    signal removeRequested(string id)
    signal clearRequested()

    Item {
        id: head
        visible: tab.groups.length > 0
        width: parent.width
        height: 26

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
                anchors.baseline: parent.children[1].baseline
                text: "Notifications"
                color: palette.windowText
                font.pixelSize: 18
                font.weight: Font.DemiBold
            }
            Text {
                objectName: "notifHeader"
                text: tab.newCount ? tab.newCount + " new" : "all seen"
                color: palette.placeholderText
                font.pixelSize: 12
            }
        }
        PillButton {
            objectName: "notifClear"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 26
            icon.name: "edit-clear-all"
            text: qsTr("Clear all")
            onClicked: tab.clearRequested()
        }
    }

    Flickable {
        id: flick
        visible: tab.groups.length > 0
        anchors.top: head.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        contentHeight: Math.max(leftColumn.height, rightColumn.height)
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }

        // Cards alternate between the two columns, so each column stacks without gaps.
        Column {
            id: leftColumn
            width: (flick.width - 12) / 2
            spacing: 12
            Repeater {
                model: tab.groups.filter((g, i) => i % 2 === 0)
                delegate: GroupCard {}
            }
        }
        Column {
            id: rightColumn
            x: leftColumn.width + 12
            width: leftColumn.width
            spacing: 12
            Repeater {
                model: tab.groups.filter((g, i) => i % 2 === 1)
                delegate: GroupCard {}
            }
        }
    }

    Column {
        objectName: "notifEmpty"
        visible: tab.groups.length === 0
        anchors.centerIn: parent
        spacing: 4
        Text {
            objectName: "notifEmptyTitle"
            anchors.horizontalCenter: parent.horizontalCenter
            text: "No notifications"
            color: palette.windowText
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "New ones will be saved here."
            color: palette.placeholderText
            font.pixelSize: 13
        }
    }

    component GroupCard: Rectangle {
        id: card
        required property var modelData
        width: parent.width
        height: cardColumn.height + 20
        readonly property color tone: ["#72ceff","#b193ff","#6be0b5","#ffa986"][(modelData.app || "").length % 4]
        radius: 18
        border.color: Qt.alpha(tone,.26)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(card.palette.base, Qt.alpha(card.tone,.15)) }
            GradientStop { position: 1; color: Qt.alpha(card.palette.base,.85) }
        }
        Component.onCompleted: if (!tab.reducedMotion) reveal.start()
        NumberAnimation { id: reveal; target: card; property: "opacity"; from: .2; to: 1; duration: 240 }


        Column {
            id: cardColumn
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 5

            Item {
                width: parent.width
                height: 30
                Kirigami.Icon {
                    id: appIcon
                    x: 6
                    y: 2
                    width: 18
                    height: 18
                    source: card.modelData.icon || "preferences-desktop-notification"
                    fallback: "preferences-desktop-notification"
                }
                Text {
                    anchors.left: appIcon.right
                    anchors.leftMargin: 8
                    anchors.right: countText.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: appIcon.verticalCenter
                    text: card.modelData.app
                    color: palette.text
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    id: countText
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: appIcon.verticalCenter
                    text: card.modelData.rows.length > 1 ? card.modelData.rows.length : ""
                    color: palette.windowText
                    horizontalAlignment: Text.AlignHCenter
                    width: Math.max(26, implicitWidth+10)
                    Rectangle {
                        z: -1
                        anchors.centerIn: parent
                        width: parent.width
                        height: 21
                        radius: 10
                        visible: parent.text.length > 0
                        color: Qt.alpha(card.tone,.23)
                    }
                    font.pixelSize: 12
                }
            }

            Repeater {
                model: card.modelData.rows
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool isNew: L.isNewItem(modelData, tab.lastSeen)
                    objectName: "notifRow"
                    width: cardColumn.width
                    height: 51
                    radius: 10
                    color: Qt.alpha(card.tone,hover.hovered ? .19 : row.isNew ? .10 : .035)
                    scale: hover.hovered ? 1.012 : 1
                    Behavior on scale { enabled: !tab.reducedMotion; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    Behavior on color { enabled: !tab.reducedMotion; ColorAnimation { duration: 160 } }

                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: tab.openRequested(row.modelData.id, row.modelData.desktopEntry || "", row.modelData.origin || "")
                    }

                    Rectangle {
                        objectName: "notifDot"
                        visible: row.isNew
                        x: 8
                        anchors.verticalCenter: titleText.verticalCenter
                        width: 7
                        height: 7
                        radius: 4
                        color: card.tone
                        SequentialAnimation on scale {
                            running: row.isNew && row.visible && !tab.reducedMotion
                            loops: 2
                            NumberAnimation { to: 1.35; duration: 350 }
                            NumberAnimation { to: 1; duration: 350 }
                        }
                    }
                    Text {
                        id: titleText
                        x: 22
                        y: 7
                        width: timeText.x - x - 10
                        text: row.modelData.title
                        color: row.isNew ? palette.windowText : palette.text
                        font.pixelSize: 12
                        font.weight: row.isNew ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }
                    Text {
                        id: timeText
                        objectName: "notifTime"
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.baseline: titleText.baseline
                        text: L.ago(row.modelData.time, tab.now())
                        color: palette.placeholderText
                        font.pixelSize: 11
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        x: 22
                        anchors.top: titleText.bottom
                        anchors.topMargin: 3
                        width: removeButton.x - x - 10
                        text: row.modelData.body
                        color: Qt.alpha(palette.windowText,.76)
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        id: removeButton
                        objectName: "notifRemove"
                        visible: hover.hovered
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        width: 20
                        height: 20
                        radius: 10
                        color: removeArea.containsMouse ? palette.button : "transparent"
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 11
                            height: 11
                            source: "window-close-symbolic"
                            color: removeArea.containsMouse ? palette.windowText : palette.placeholderText
                            isMask: true
                        }
                        MouseArea {
                            id: removeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: tab.removeRequested(row.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
