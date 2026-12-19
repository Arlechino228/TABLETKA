import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

FocusScope {
    id: panel

    required property var backend
    property bool reducedMotion: false
    property string errorMessage: ""
    property var confirmation: null
    signal closeRequested()
    signal copied(string text)
    signal systemAction(string id)

    readonly property var categories: ["All", "Apps", "Files", "System", "Calculator"]
    property int category: 0
    property int selected: 0
    readonly property var rows: backend.results
    readonly property var favorites: rows.filter(row => row.group === "Favorites")
    readonly property var recent: rows.filter(row => row.group === "Recent")
    readonly property var results: rows.filter(row => row.group !== "Favorites" && row.group !== "Recent")

    function focusInput() { input.forceActiveFocus() }
    function search() {
        errorMessage = ""
        confirmation = null
        selected = 0
        backend.query(input.text, categories[category])
    }
    function activate(row) {
        if (!row || backend.busy)
            return
        if (row.kind === "Calculator") {
            copied(row.id)
            errorMessage = qsTr("Result copied")
        } else if (row.kind === "System") {
            if (["sleep", "restart", "shutdown"].includes(row.id))
                confirmation = row
            else
                systemAction(row.id)
        } else {
            backend.activate(row)
        }
    }
    function copy(row) {
        if (row && (row.kind === "Files" || row.kind === "Calculator")) {
            copied(row.id)
            errorMessage = qsTr("Copied to clipboard")
            return true
        }
        return false
    }
    function step(delta) {
        if (rows.length === 0)
            return
        selected = (selected + delta + rows.length) % rows.length
        const local = selected - favorites.length - recent.length
        if (local >= 0)
            resultList.positionViewAtIndex(local, ListView.Contain)
        else
            resultList.positionViewAtBeginning()
    }

    onCategoryChanged: search()
    onConfirmationChanged: if (confirmation) Qt.callLater(cancelConfirmation.forceActiveFocus)
    onRowsChanged: selected = Math.min(selected, Math.max(0, rows.length - 1))
    Component.onCompleted: {
        search()
        focusInput()
    }
    Component.onDestruction: backend.stop()

    Connections {
        target: panel.backend
        function onLaunched() {
            if (panel.backend.options.closeOnLaunch)
                panel.closeRequested()
        }
        function onFailure(message) { panel.errorMessage = message }
    }

    Keys.priority: Keys.BeforeItem
    Keys.onPressed: event => panel.handleKey(event)

    function handleKey(event) {
        if (event.key === Qt.Key_Escape) {
            if (confirmation) {
                confirmation = null
                focusInput()
            } else {
                closeRequested()
            }
        } else if (!confirmation && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            const direction = event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1
            category = (category + direction + categories.length) % categories.length
            focusInput()
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            if (!confirmation)
                step(event.key === Qt.Key_Down ? 1 : -1)
        } else if (!confirmation && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            activate(rows[selected])
        } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
            event.accepted = !input.selectedText && copy(rows[selected])
            return
        } else {
            event.accepted = false
            return
        }
        event.accepted = true
    }

    component TileSurface: Rectangle {
        required property var owner
        radius: 13
        color: Qt.tint(palette.base, Qt.alpha(palette.accent, owner.highlighted ? .25 : owner.hovered ? .14 : .025))
        border.color: owner.highlighted ? palette.accent : Qt.alpha(palette.windowText,owner.hovered ? .26 : .07)
        Behavior on color { enabled: !panel.reducedMotion; ColorAnimation { duration: 155 } }
        Behavior on border.color { enabled: !panel.reducedMotion; ColorAnimation { duration: 155 } }
    }

    ColumnLayout {
        anchors.fill: parent
        Component.onCompleted: if (!panel.reducedMotion) enter.start()
        NumberAnimation { id: enter; target: parent; property: "scale"; from: .965; to: 1; duration: 225; easing.type: Easing.OutCubic }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                source: "system-search"
                color: palette.accent
                isMask: true
                SequentialAnimation on rotation {
                    running: !panel.reducedMotion && panel.visible && panel.backend.busy
                    loops: Animation.Infinite
                    NumberAnimation { to: 22; duration: 290; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 290; easing.type: Easing.InOutSine }
                    onStopped: rotation = 0
                }
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
            }
            QQC.TextField {
                id: input
                implicitHeight: 40
                leftPadding: 15
                font.pixelSize: 14
                background: Rectangle {
                    radius: 16
                    color: Qt.tint(palette.base,Qt.alpha(palette.accent,.065))
                    border.color: Qt.alpha(palette.accent,input.activeFocus ? .8 : .25)
                    Behavior on border.color { enabled: !panel.reducedMotion; ColorAnimation { duration: 190 } }
                }
                objectName: "searchInput"
                Layout.fillWidth: true
                placeholderText: qsTr("Search apps, files, settings or calculate")
                selectByMouse: true
                Accessible.name: placeholderText
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => panel.handleKey(event)
                onTextEdited: panel.search()
            }
            PillButton {
                icon.name: "window-close"
                Accessible.name: qsTr("Close search")
                onClicked: panel.closeRequested()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: panel.categories
                delegate: PillButton {
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    text: modelData
                    leftPadding: 6
                    rightPadding: 6
                    checkable: true
                    checked: index === panel.category
                    primary: checked
                    reducedMotion: panel.reducedMotion
                    onClicked: {
                        panel.category = index
                        panel.focusInput()
                    }
                }
            }
        }

        QQC.Label {
            Layout.fillWidth: true
            visible: panel.errorMessage.length > 0
            text: panel.errorMessage
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            visible: panel.confirmation !== null
            QQC.Label {
                Layout.fillWidth: true
                text: panel.confirmation ? qsTr("Confirm %1?").arg(panel.confirmation.name) : ""
            }
            PillButton {
                id: cancelConfirmation
                KeyNavigation.tab: confirmAction
                KeyNavigation.backtab: confirmAction
                text: qsTr("Cancel")
                onClicked: {
                    panel.confirmation = null
                    panel.focusInput()
                }
            }
            PillButton {
                id: confirmAction
                KeyNavigation.tab: cancelConfirmation
                KeyNavigation.backtab: cancelConfirmation
                text: qsTr("Confirm")
                onClicked: {
                    const id = panel.confirmation.id
                    panel.confirmation = null
                    panel.systemAction("confirmed:" + id)
                }
            }
        }

        QQC.Label {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: panel.rows.length === 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: palette.placeholderText
            text: panel.backend.busy ? qsTr("Searching…")
                 : input.text.length > 0 ? qsTr("No matching results")
                 : qsTr("Type to search")
        }

        ListView {
            id: resultList
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: panel.rows.length > 0
            enabled: !panel.confirmation
            opacity: panel.backend.busy ? 0.62 : 1
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: panel.results
            spacing: 2
            QQC.ScrollBar.vertical: QQC.ScrollBar {}
            header: ColumnLayout {
                width: resultList.width
                spacing: 4
                QQC.Label {
                    visible: panel.favorites.length > 0
                    text: qsTr("Favorites")
                    color: palette.placeholderText
                    font.bold: true
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: panel.backend.options.columns
                    visible: panel.favorites.length > 0
                    Repeater {
                        model: panel.favorites
                        delegate: AppTile {
                            required property int index
                            required property var modelData
                            entry: modelData
                            rowIndex: index
                            reorderable: true
                        }
                    }
                }
                QQC.Label {
                    visible: panel.recent.length > 0
                    text: qsTr("Recent")
                    color: palette.placeholderText
                    font.bold: true
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: panel.backend.options.columns
                    visible: panel.recent.length > 0
                    Repeater {
                        model: panel.recent
                        delegate: AppTile {
                            required property int index
                            required property var modelData
                            entry: modelData
                            rowIndex: panel.favorites.length + index
                        }
                    }
                }
            }

            delegate: QQC.ItemDelegate {
                id: result
                background: TileSurface { owner: result }
                hoverEnabled: true
                required property int index
                required property var modelData
                readonly property int rowIndex: panel.favorites.length + panel.recent.length + index
                width: resultList.width - 8
                highlighted: panel.selected === rowIndex
                onClicked: panel.activate(modelData)
                contentItem: ColumnLayout {
                    spacing: 3
                    QQC.Label {
                        readonly property string group: result.modelData.group || result.modelData.kind
                        readonly property var previous: result.index > 0 ? panel.results[result.index - 1] : null
                        visible: !previous || group !== (previous.group || previous.kind)
                        text: group
                        color: palette.placeholderText
                        font.bold: true
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Kirigami.Icon {
                            source: result.modelData.icon || "application-x-executable"
                            Layout.preferredWidth: panel.backend.options.iconSize
                            Layout.preferredHeight: panel.backend.options.iconSize
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            QQC.Label {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: result.modelData.name
                            }
                            QQC.Label {
                                visible: text.length > 0
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                                color: palette.placeholderText
                                text: result.modelData.description || ""
                            }
                        }
                        PillButton {
                            visible: result.modelData.kind === "Apps"
                            icon.name: result.modelData.favorite ? "rating" : "star-shape"
                            Accessible.name: result.modelData.favorite ? qsTr("Remove favorite") : qsTr("Add favorite")
                            onClicked: panel.backend.toggleFavorite(result.modelData.id)
                        }
                        PillButton {
                            visible: result.modelData.kind === "Files"
                            icon.name: "folder-open"
                            Accessible.name: qsTr("Open containing folder")
                            onClicked: panel.backend.activate(result.modelData, "parent")
                        }
                        PillButton {
                            visible: result.modelData.kind === "Files" || result.modelData.kind === "Calculator"
                            icon.name: "edit-copy"
                            Accessible.name: qsTr("Copy result")
                            onClicked: panel.copy(result.modelData)
                        }
                    }
                }
            }
        }
        QQC.Label {
            visible: panel.height >= 350 && !panel.confirmation
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 11
            color: palette.placeholderText
            text: qsTr("↑ ↓   Navigate       ↵   Open       Esc   Close")
        }
    }

    component AppTile: QQC.ItemDelegate {
        id: tile
        background: TileSurface { owner: tile }
        hoverEnabled: true
        Layout.preferredHeight: reorderable ? 58 : 45
        leftPadding: 11
        scale: pressed ? .965 : hovered ? 1.012 : 1
        Behavior on scale { enabled: !panel.reducedMotion; NumberAnimation { duration: 155; easing.type: Easing.OutCubic } }
        required property var entry
        required property int rowIndex
        property bool reorderable: false
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        highlighted: panel.selected === rowIndex || drop.containsDrag
        onClicked: panel.activate(entry)
        contentItem: RowLayout {
            Kirigami.Icon {
                scale: tile.hovered ? 1.17 : 1
                Behavior on scale { enabled: !panel.reducedMotion; NumberAnimation { duration: 230; easing.type: Easing.OutBack } }
                source: tile.entry.icon || "application-x-executable"
                Layout.preferredWidth: panel.backend.options.iconSize
                Layout.preferredHeight: panel.backend.options.iconSize
            }
            QQC.Label {
                Layout.fillWidth: true
                text: tile.entry.name
                elide: Text.ElideRight
            }
            PillButton {
                visible: tile.reorderable || !tile.entry.favorite
                quiet: true
                icon.name: tile.reorderable ? "rating" : "star-shape"
                Accessible.name: tile.reorderable ? qsTr("Remove favorite") : qsTr("Add favorite")
                onClicked: panel.backend.toggleFavorite(tile.entry.id)
            }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            keys: ["tabletka-favorite"]
            enabled: tile.reorderable
            onDropped: event => {
                panel.backend.moveFavorite(event.source.favoriteId, tile.entry.id)
                event.acceptProposedAction()
            }
        }
        DragHandler {
            id: drag
            enabled: tile.reorderable
            target: avatar
            onActiveChanged: {
                if (active) {
                    avatar.x = centroid.position.x
                    avatar.y = centroid.position.y
                    avatar.Drag.start()
                } else {
                    avatar.Drag.drop()
                }
            }
        }
        Item {
            id: avatar
            property string favoriteId: tile.entry.id
            Drag.keys: ["tabletka-favorite"]
        }
    }
}
