import QtQuick
import "characters"

Item {
    id: smart
    anchors.fill: parent
    z: 15
    property var app: desktop.foregroundInfo
    readonly property var rules: {
        try { return JSON.parse(prefs.appRules) || {} }
        catch(e) { return {} }
    }
    readonly property int mode: rules[app.exe] ?? (app.browser ? prefs.browserMode : 0)
    readonly property bool manual: canPeek && (prefs.browserMode===4 || prefs.clickHide)
    property bool parked: false
    property bool recovered: false
    property bool engaged: false
    property bool overPet: false
    readonly property bool canPeek: prefs.peekEnabled && prefs.character && prefs.avatar!==11
    readonly property bool fullNotice: prefs.showHidden && !!root.notice.type
    readonly property rect overlap: {
        let a=app.area, b=root.compactBounds
        if(!a || app.monitor!==root.display.name) return Qt.rect(0,0,0,0)
        let x=Math.max(b.x,a.x), y=Math.max(b.y,a.y)
        let h=app.browser && prefs.controlsOnly ? Math.min(96,a.height) : a.height
        return Qt.rect(x,y,Math.max(0,Math.min(b.x+b.width,a.x+a.width)-x),
                           Math.max(0,Math.min(b.y+b.height,a.y+h)-y))
    }
    readonly property bool applies: overlap.width>0 && overlap.height>0 &&
        (!app.browser || !prefs.maxOnly || app.maximized || app.fullscreen)
    readonly property bool autoHide: mode===2 && applies && !engaged
    readonly property bool retreat: !fullNotice && !recovered && (parked || autoHide || mode===3)
    readonly property bool showPet: canPeek && mode!==3
    readonly property bool concealed: retreat && !showPet && progress===1
    readonly property bool peeking: retreat && showPet && progress===1
    readonly property bool protect: mode===1 && applies && !recovered && !root.expanded && !retreat
    property bool passing: false
    readonly property bool blocked: retreat || progress>0 || passing || overPet
    readonly property int duration: prefs.transitions && prefs.animations && !prefs.reduced ? prefs.hideMs : 0
    property real progress: retreat ? 1 : 0
    Behavior on progress { NumberAnimation { duration: smart.duration; easing.type: Easing.InOutCubic } }
    property real fade: passing ? 0 : 1
    Behavior on fade { NumberAnimation { duration: smart.duration; easing.type: Easing.InOutCubic } }
    readonly property int edgeWidth: root.side<2 ? 36 : prefs.peekSize
    readonly property int edgeHeight: root.side<2 ? prefs.peekSize : 36

    property var lastId
    onAppChanged: {
        if(lastId!==app.id) {
            recovered=false
            engaged=false
            lastId=app.id
        }
        checkPointer()
    }
    onManualChanged: if(!manual) parked=false
    onParkedChanged: if(parked) { recovered=false; engaged=false; overPet=false }
    onCanPeekChanged: if(!canPeek && parked) parked=false
    onRetreatChanged: if(retreat) { openTimer.stop(); root.expanded=false }
    onProtectChanged: checkPointer()
    onOverlapChanged: checkPointer()
    onProgressChanged: if(progress===0) checkPointer()
    function checkPointer() {
        passing=protect && desktop.pointerIn(overlap)
    }
    onPassingChanged: {
        openTimer.stop()
        desktop.passInput(root,passing)
    }
    // A transparent HWND no longer receives leave events.
    Timer { running: smart.passing; interval: 40; repeat: true; onTriggered: smart.checkPointer() }
    function restore() {
        parked=false
        recovered=true
        engaged=false
    }
    function wake() {
        overPet=false
        parked=false
        engaged=true
        grace.restart()
        if(notices.unread || root.notice.type==="notification") {
            root.section=3
            root.expanded=true
        }
    }
    Timer {
        id: grace
        interval: 1100
        onTriggered: {
            if(root.expanded || desktop.underPointer(root) || desktop.pressed()) restart()
            else smart.engaged=false
        }
    }
    function sync() {
        desktop.presentation(peeking,concealed)
        if(peeking) maskDelay.restart()
    }
    Connections {
        target: prefs
        function onAvatarChanged() { if(smart.peeking) maskDelay.restart() }
    }
    onPeekingChanged: sync()
    onConcealedChanged: sync()
    Timer {
        id: maskDelay
        interval: 55
        onTriggered: if(smart.peeking) desktop.silhouette(root)
    }
    Loader {
        anchors.centerIn: parent
        width: smart.edgeWidth
        height: smart.edgeHeight
        active: smart.showPet && smart.progress>0 && root.visible
        opacity: root.smooth(smart.progress)
        sourceComponent: Item {
            Avatar {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.side===0 ? 1 : root.side===1 ? 2 : 0
                anchors.horizontalCenterOffset: root.side===2 ? -1 : root.side===3 ? 1 : 0
                inlineBattery: false
                peekPose: true
                mood: root.notice.type || ""
            }
            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                width: 6; height: 6; radius: 3
                color: "#ff456b"
                visible: notices.unread>0 || !!root.notice.type
                onVisibleChanged: maskDelay.restart()
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                objectName: "peekHit"
                onClicked: smart.wake()
            }
        }
    }
}
