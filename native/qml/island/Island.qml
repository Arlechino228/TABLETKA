import QtQuick
import Tabletka
import "../themes"
import "../characters"
Item {
    id: pill
    property bool opened: false
    property bool columnMode: false
    property int styleIndex: prefs.style
    property bool demo: false
    readonly property bool verticalMode: columnMode && !opened
    readonly property bool split: prefs.layout===2 && !opened && !demo
    signal toggle()
    signal configure()
    readonly property bool waveEffect: prefs.effect===0 || prefs.effect===1 || prefs.effect===3
    readonly property bool fluid: !demo && root.phase<.52 && !columnMode && moving && prefs.compactAudio
                                  && pill.waveEffect && life.level>0
    readonly property bool unified: !demo && !columnMode && root.reveal<1 && (!split || !root.divided)
    ElasticEdge {
        objectName: pill.fluid ? "wave" : "closedEdge"
        anchors.fill: parent
        visible: pill.unified
        opacity: skin.opacity
        readonly property real energy: pill.fluid ? life.level*root.compactOpacity : 0
        frame: visible ? [skin.color,prefs.outline ? Qt.tint(skin.border.color,Qt.alpha(prefs.effectColor,energy)) : Qt.rgba(0,0,0,0),
                          pill.fluid ? life.spectrum : [],prefs.amplitude*prefs.intensity*root.compactOpacity,
                          energy,root.corner,1-root.reveal,skin.styleIndex===6 ? prefs.accent : Qt.rgba(0,0,0,0),prefs.effect===1] : []
    }
    Surface {
        id: skin
        tintPower: !pill.demo && moving && (pill.opened ? prefs.expandedAudio : prefs.compactAudio)
                   && (prefs.effect===2 || prefs.effect===4)
                   ? Math.min(1,life.level*prefs.intensity)*(prefs.effect===4 ? .28 : .18) : 0
        anchors.fill: parent
        styleIndex: pill.styleIndex
        visible: !pill.unified && (!pill.split || fx.active || (root.banner && !pill.demo)) && !(fx.active && pill.waveEffect)
        opacity: prefs.alpha+(1-prefs.alpha)*.9*(pill.demo ? (pill.opened ? 1 : 0) : root.reveal)
    }
    Repeater {
        model: pill.split && !root.banner && !pill.unified && !fx.active ? 3 : 0
        Surface {
            width: (pill.width-16)/3; height: pill.height
            x: index*(width+8); opacity: prefs.alpha; tintPower: skin.tintPower
        }
    }
    Loader {
        id: fx
        anchors.fill: parent
        active: (!pill.unified || !pill.waveEffect) && !pill.demo && moving && (pill.waveEffect || prefs.effect===6) && life.level>0 && (pill.opened ? prefs.expandedAudio : prefs.compactAudio)
        sourceComponent: ReactiveSkin { wave: pill.waveEffect; fill: skin.color; line: skin.border.color; corner: skin.radius; opacity: skin.opacity }
    }
    Repeater {
        model: !pill.demo && root.effects && climate.kind==="Fog" ? 9 : 0
        Rectangle {
            width: 28; height: 3; radius: 2; color: "#bad8eb"; opacity: .14
            x: 24+index*(pill.width-60)/9; y: 6+index%4*6
            SequentialAnimation on x {
                loops: Animation.Infinite
                NumberAnimation { to: 36+index*(pill.width-60)/9; duration: 2200 }
                NumberAnimation { to: 24+index*(pill.width-60)/9; duration: 2200 }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button===Qt.RightButton ? pill.configure() : pill.toggle()
    }
    readonly property bool alternate: !demo && (columnMode || prefs.layout===2)
    readonly property real naturalWidth: !demo && root.banner && eventView.item
                                           ? eventView.item.implicitWidth : compact.measuredWidth
    implicitWidth: Math.ceil(naturalWidth+28)
    implicitHeight: Math.max(36,compact.implicitHeight+12)
    readonly property real available: Math.max(1,width-28)
    readonly property real compactFade: demo ? (opened ? 0 : 1) : root.compactOpacity
    CompactContent {
        id: compact
        ink: skin.ink; styleIndex: pill.styleIndex; demo: pill.demo
        viewport: pill.available
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -4*(1-pill.compactFade)
        scale: Math.min(1,pill.available/Math.max(1,implicitWidth))
        opacity: !pill.demo && root.banner ? 0 : pill.compactFade
        visible: !pill.alternate && opacity>0
    }
    Loader {
        active: pill.alternate && !root.banner && pill.compactFade>0
        anchors.fill: parent
        opacity: pill.compactFade
        sourceComponent: Item {
            Text {
                x: ((pill.columnMode ? parent.width : (parent.width-16)/3)-width)/2
                y: pill.columnMode ? 22 : (parent.height-height)/2
                text: desktop.clock; color: skin.ink; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            Avatar { anchors.centerIn: parent; visible: prefs.character; ink: skin.ink }
            Row {
                visible: prefs.weather
                x: pill.columnMode ? (parent.width-width)/2 : parent.width-width-28
                y: pill.columnMode ? parent.height-40 : (parent.height-height)/2
                spacing: 6
                WeatherIcon { width: 18; height: 18 }
                Text { text: forecast.data.temp || "??"; color: skin.ink; font.pixelSize: 13 }
            }
        }
    }
    Loader {
        id: eventView
        anchors.centerIn: parent
        active: !pill.demo && root.banner
        scale: Math.min(1,pill.available/Math.max(1,width))
        opacity: pill.compactFade
        sourceComponent: EventBanner {}
    }
    Loader {
        anchors.centerIn: parent
        width: 860; height: pill.demo ? 395 : root.panelH
        scale: Math.min(1,pill.width/860,pill.height/height)
        opacity: pill.demo ? 1 : root.homeOpacity
        anchors.verticalCenterOffset: pill.demo ? 0 : (1-root.homeOpacity)*5
        active: pill.demo ? pill.opened : root.expanded || root.phase>.38
        enabled: !pill.demo && root.expanded
        sourceComponent: Dashboard { ink: skin.ink; preview: pill.demo; onConfigure: pill.configure() }
    }
}





