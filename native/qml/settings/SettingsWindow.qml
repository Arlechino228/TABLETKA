import QtQuick
import "components"
Window {
    id: win
    transientParent: null
    function focusSearch() { nav.focusSearch() }
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
    title: "TABLETKA  •  Settings"
    width: Math.min(960,screen.width-40)
    height: Math.min(700,screen.height-110)
    minimumWidth: Math.min(740,screen.width-20); minimumHeight: Math.min(480,screen.height-60)
    color: theme.background
    SettingsTheme { id: theme }
    readonly property var names: ["Appearance","Layout","Behaviour","Widgets","Performance","General","Updates"]
    objectName: "settings"
    Flickable {
        id: sidebarScroll
        width: 218; height: parent.height; clip: true
        contentHeight: nav.height; boundsBehavior: Flickable.StopAtBounds
        SettingsSidebar { id: nav; width: 218; height: Math.max(510,win.height) }
    }
    TitleBar { width: parent.width; z: 2 }
    Repeater {
        model: [Qt.LeftEdge,Qt.RightEdge,Qt.TopEdge,Qt.BottomEdge,Qt.LeftEdge|Qt.TopEdge,Qt.RightEdge|Qt.TopEdge,Qt.LeftEdge|Qt.BottomEdge,Qt.RightEdge|Qt.BottomEdge]
        MouseArea {
            z: 3; enabled: win.visibility!==Window.Maximized
            x: modelData & Qt.RightEdge ? win.width-5 : 0
            y: modelData & Qt.BottomEdge ? win.height-5 : 0
            width: modelData & (Qt.LeftEdge|Qt.RightEdge) ? 5 : win.width
            height: modelData & (Qt.TopEdge|Qt.BottomEdge) ? 5 : win.height
            cursorShape: index<2 ? Qt.SizeHorCursor : index<4 ? Qt.SizeVerCursor : index===4 || index===7 ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
            onPressed: win.startSystemResize(modelData)
        }
    }
    Column {
        x: nav.width+30; y: 36
        width: parent.width-x-30
        spacing: 18
        SettingsHeader { title: win.names[root.page] }
        Flickable {
            id: scroll
            width: parent.width; height: win.height-y-parent.y-8
            clip: true; boundsBehavior: Flickable.StopAtBounds
            contentHeight: content.height+32
            contentWidth: width
            flickableDirection: Flickable.VerticalFlick
            Loader {
                id: content
                width: scroll.width
                active: win.visible && win.visibility!==Window.Minimized && !desktop.suspended
                source: "pages/"+win.names[root.page]+".qml"
                onLoaded: scroll.contentY=0
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }
    }
}




