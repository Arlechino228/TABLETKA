import QtQuick
import QtQuick.Controls as QQC
import ".."
import "../smartbehavior.js" as S

Item {
    id: shell
    property var visualTheme: null
    property var material: null
    required property var prefs
    required property rect area
    property int position: 0
    property real margin: 8
    property real coreWidth: 180
    property real coreHeight: 32
    property color fill: "#101014"
    property color accent: "#0a84ff"
    property color foreground: "white"
    property bool reducedMotion: false
    property bool mini: false
    property var apps: []
    property var status: []
    property var character: null
    property bool characterMoving: false
    property bool characterAsleep: false
    property string hubName: qsTr("Open TABLETKA")
    signal invoked(var entry, bool menu)

    readonly property bool vertical: position >= 6
    readonly property int style: prefs.layout
    // Cross-axis size, button density and chrome are independently tunable per preset.
    readonly property var design: [
        {rail: 44, bar: 40, icon: 15, cell: 30, gap: 3, inset: 4, radius: 22},
        {rail: 54, bar: 54, icon: 18, cell: 36, gap: 7, inset: 7, radius: 18},
        {rail: 50, bar: 46, icon: 17, cell: 32, gap: 5, inset: 5, radius: 20},
        {rail: 66, bar: 60, icon: 24, cell: 40, gap: 3, inset: 5, radius: 14},
        {rail: 64, bar: 54, icon: 19, cell: 34, gap: 5, inset: 6, radius: 25}
    ][style] ?? {rail: 48, bar: 42, icon: 17, cell: 34, gap: 3, inset: 5, radius: 20}
    readonly property real cell: Math.max(design.cell, (prefs.iconSize || design.icon) + 10)
    readonly property real gap: prefs.spacing || design.gap
    readonly property real radius: prefs.radius || design.radius
    readonly property bool sidebar: style === 4 && vertical
    readonly property bool dividers: prefs.separation !== false
    readonly property real thickness: vertical ? Math.max(design.rail, cell + 2 * design.inset)
        : Math.max(design.bar, coreHeight + 8, cell + 2 * design.inset)
    readonly property real crossSpace: vertical ? area.height : area.width
    readonly property real fitting: Math.max(0, crossSpace - 2 * margin)
    readonly property real naturalLength: {
        const content = 2 * Math.max(apps.length, status.length) * (cell + gap) + (vertical ? 56 : coreWidth + 36) + (sidebar ? 44 : 0)
        if (style === 1)
            return fitting
        if (style === 3)
            return Math.min(fitting * 0.78, content)
        if (style === 4)
            return Math.min(fitting, Math.max(content, fitting * (vertical ? 0.83 : 0.72)))
        if (style === 2)
            return Math.min(fitting, Math.max(content + 34, fitting * 0.72))
        return Math.min(fitting, Math.max(content, vertical ? 52 : coreWidth + 12))
    }
    readonly property real length: mini ? Math.min(fitting, centerSpan) : naturalLength
    width: vertical ? thickness : length
    height: vertical ? length : thickness
    readonly property var placement: S.placement(area, position, width, height, margin)
    x: placement.x
    y: placement.y
    readonly property real centerSpan: vertical ? (sidebar ? 62 : 48) : Math.min(fitting, coreWidth + (style === 2 ? 40 : 16))
    readonly property real half: Math.max(0, (length - centerSpan) / 2)
    readonly property bool segmented: style === 2 || style === 0
    readonly property bool hovered: hover.hovered
    readonly property var inputRects: {
        if (!visible)
            return []
        if (!segmented)
            return [Qt.rect(x, y, width, height)]
        const rects = []
        if (start.visible) rects.push(Qt.rect(x + start.x, y + start.y, start.width, start.height))
        if (end.visible) rects.push(Qt.rect(x + end.x, y + end.y, end.width, end.height))
        if (hub.visible) rects.push(Qt.rect(x + hub.x, y + hub.y, hub.width, hub.height))
        return rects
    }

    Behavior on opacity {
        enabled: !shell.reducedMotion
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        visible: !shell.segmented && !shell.material
        radius: shell.radius
        color: shell.fill
        border.color: Qt.rgba(shell.foreground.r, shell.foreground.g, shell.foreground.b, shell.style === 3 ? 0.24 : 0.13)
        Rectangle {
            visible: shell.style === 1 && shell.dividers
            width: shell.vertical ? 2 : Math.max(0, parent.width - 44)
            height: shell.vertical ? Math.max(0, parent.height - 44) : 2
            x: shell.vertical ? (shell.position === 6 ? 1 : parent.width - 3) : 22
            y: shell.vertical ? 22 : (shell.position >= 3 ? parent.height - 3 : 1)
            radius: 1
            color: Qt.alpha(shell.accent, 0.65)
        }
    }

    Loader {
        anchors.fill: parent
        z: -1
        active: shell.visible && !shell.segmented && shell.material !== null
        sourceComponent: IslandSurface {
            material: shell.material
            background: shell.visualTheme?.key === "animated" ? shell.visualTheme.background : null
            library: shell.visualTheme?.library ?? null
            fill: shell.fill
            baseRadius: shell.radius
            moving: shell.visualTheme?.motionAllowed === true
        }
    }

    component Wing: Item {
        id: wing
        property alias entries: group.entries
        property string sectionIcon
        readonly property real maxSpan: Math.max(0, shell.half - (shell.style === 2 ? 14 : 6))
        readonly property bool sectionHeader: shell.sidebar && shell.dividers && maxSpan >= 62
        readonly property real inset: shell.design.inset
        readonly property real span: Math.min(maxSpan, group.extent + 2 * inset + (sectionHeader ? 22 : 0))
        width: shell.vertical ? shell.width : span
        height: shell.vertical ? span : shell.height
        visible: entries.length > 0 && span >= 12
        Rectangle {
            anchors.fill: parent
            visible: shell.segmented || shell.sidebar || shell.style === 1 || shell.style === 3
            anchors.margins: shell.segmented ? 0 : shell.sidebar ? 5 : 3
            radius: shell.segmented ? shell.radius : shell.sidebar ? 15 : shell.style === 3 ? 10 : 12
            color: shell.segmented ? shell.fill : Qt.alpha(shell.foreground, shell.style === 3 ? 0.09 : 0.055)
            border.color: Qt.alpha(shell.foreground, shell.style === 2 ? 0.25 : 0.10)
        }
        QQC.Label {
            visible: wing.sectionHeader
            anchors.top: parent.top
            anchors.topMargin: 7
            anchors.horizontalCenter: parent.horizontalCenter
            text: wing.sectionIcon
            color: shell.accent
            font.pixelSize: 13
            font.bold: true
        }
        ShellGroup {
            id: group
            anchors.fill: parent
            anchors.margins: wing.inset
            anchors.topMargin: wing.inset + (wing.sectionHeader ? 22 : 0)
            vertical: shell.vertical
            cell: shell.cell
            gap: shell.gap
            iconSize: shell.prefs.iconSize || shell.design.icon
            buttonRadius: shell.style === 3 ? 10 : shell.style === 4 ? 12 : cell / 2
            accent: shell.accent
            hoverStrength: shell.style === 3 ? 0.25 : 0.14
            foreground: shell.foreground
            onInvoked: (entry, menu) => shell.invoked(entry, menu)
        }
    }

    Wing {
        id: start
        entries: shell.apps
        sectionIcon: "•••"
        x: !shell.vertical && !shell.segmented && shell.style !== 1 ? shell.half - width : 0
        y: shell.vertical && shell.style !== 1 && shell.style !== 4 ? shell.half - height : 0
    }
    Wing {
        id: end
        entries: shell.status
        sectionIcon: "≡"
        x: shell.vertical ? 0 : shell.segmented || shell.style === 1 ? shell.width - width : shell.half + shell.centerSpan
        y: !shell.vertical ? 0 : shell.style === 4 || shell.style === 1 ? shell.height - height : shell.half + shell.centerSpan
    }
    QQC.ToolButton {
        id: hub
        visible: shell.vertical
        x: (shell.width - width) / 2
        y: (shell.height - height) / 2
        width: shell.sidebar ? 48 : 36
        height: width
        readonly property bool drawFace: shell.character?.enabled === true
        icon.name: drawFace ? "" : "go-home-symbolic"
        icon.color: shell.foreground
        Accessible.name: shell.hubName
        QQC.ToolTip.visible: hovered
        QQC.ToolTip.text: shell.hubName
        background: Rectangle {
            radius: shell.sidebar ? 15 : width / 2
            color: shell.segmented ? shell.fill : Qt.alpha(shell.sidebar ? shell.accent : shell.foreground, hub.hovered ? 0.25 : 0.13)
            border.color: shell.sidebar ? Qt.alpha(shell.accent, 0.55) : "transparent"
        }
        CharacterEyes {
            anchors.centerIn: parent
            visible: hub.drawFace && !managedShellGif.ready && shellGif.status !== AnimatedImage.Ready && shell.character.style === "eyes"
            settings: shell.character ?? ({ eyeSize: 11, spacing: 6, speed: 100, color: "#ffffff" })
            sizeScale: 0.7
            motionEnabled: visible && shell.characterMoving
            awake: !shell.characterAsleep
            curious: hub.hovered
        }
        IslandCharacter {
            anchors.centerIn: parent
            visible: hub.drawFace && !managedShellGif.ready && shellGif.status !== AnimatedImage.Ready && shell.character.style !== "eyes"
            style: shell.character?.style ?? "eyes"
            moving: visible && shell.characterMoving
            asleep: shell.characterAsleep
            bodyColor: shell.character?.bodyColor || "transparent"
            eyeColor: shell.character?.alternateEyeColor || "transparent"
            width: 28
            height: 22
        }
        IslandGif {
            id: managedShellGif
            anchors.centerIn: parent
            width: 28
            height: 22
            config: shell.visualTheme?.character ?? null
            library: shell.visualTheme?.library ?? null
            display: hub.drawFace && shell.visible
            moving: shell.characterMoving && shell.visualTheme?.motionAllowed === true
            visible: display && ready
        }
        AnimatedImage {
            id: shellGif
            anchors.centerIn: parent
            width: 28
            height: 22
            fillMode: Image.PreserveAspectFit
            source: !managedShellGif.ready && hub.drawFace && shell.visible ? (shell.character?.gif ?? "") : ""
            visible: status === AnimatedImage.Ready
            cache: false
            playing: visible && shell.characterMoving && !shell.characterAsleep
        }
        onClicked: shell.invoked({action: "home"}, false)
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: shell.invoked({action: "home"}, true)
        }
    }
}
