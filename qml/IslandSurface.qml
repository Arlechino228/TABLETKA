import QtQuick
import QtQuick.Shapes

Item {
    id: materialSurface
    property double ambientMs: -1
    property string scene: "default"
    property bool darkInk: false
    property var material: null
    property var background: null
    property var library: null
    property bool moving: true
    property bool pill: true
    property bool morph: false
    property real baseRadius: 12
    property real pillRadius: baseRadius
    property real earSize: 0
    property color fill: "black"
    property color fallbackBorder: "transparent"
    property real fallbackThickness: 0
    property real p: pill ? 1 : 0
    Behavior on p {
        enabled: materialSurface.morph
        NumberAnimation { duration: 450; easing.type: Easing.InOutCubic }
    }
    property real notchR: material?.radius >= 0 ? material.radius : baseRadius
    property real pillR: material?.radius >= 0 ? material.radius : pillRadius
    Behavior on notchR { enabled: materialSurface.morph; NumberAnimation { duration: 350 } }
    Behavior on pillR { enabled: materialSurface.morph; NumberAnimation { duration: 350 } }
    readonly property real r: Math.max(0, Math.min(width / 2, height / 2, notchR + (pillR - notchR) * p))
    readonly property real ear: earSize * Math.max(0, 1 - 2 * p)
    readonly property real topRadius: r * Math.max(0, 2 * p - 1)
    readonly property bool directSky: scene !== "default" && GraphicsInfo.api === GraphicsInfo.Software
    readonly property bool textured: scene !== "default" || (material?.scan ?? false) || (background?.asset ?? "") !== ""
    readonly property color rim: (material?.thickness ?? 0) > 0 ? material.border : fallbackBorder
    readonly property real rimWidth: (material?.thickness ?? 0) > 0 ? material.thickness : fallbackThickness
    property real pulse: 0
    SequentialAnimation on pulse {
        running: materialSurface.visible && materialSurface.moving && (materialSurface.material?.scan ?? false) && materialSurface.material.animate
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 250000 / (materialSurface.material?.speed ?? 100); easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 250000 / (materialSurface.material?.speed ?? 100); easing.type: Easing.InOutSine }
        onStopped: materialSurface.pulse = 0
    }

    Shape {
        anchors.fill: parent
        anchors.topMargin: 2
        visible: (materialSurface.material?.shadow ?? 0) > 0
        preferredRendererType: Shape.CurveRenderer
        IslandOutline {
            surface: materialSurface
            fillColor: "transparent"
            strokeColor: Qt.rgba(0, 0, 0, (materialSurface.material?.shadow ?? 0) / 400)
            strokeWidth: 3 + (materialSurface.material?.shadow ?? 0) / 14
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        IslandOutline {
            surface: materialSurface
            fillColor: "transparent"
            strokeWidth: (materialSurface.material?.glow ?? 0) > 0 ? materialSurface.rimWidth + 4 : -1
            strokeColor: Qt.alpha(materialSurface.rim, (materialSurface.material?.glow ?? 0) / 300)
        }
        IslandOutline {
            objectName: "islandFill"
            surface: materialSurface
            fillColor: materialSurface.fill
            fillItem: materialSurface.textured && !materialSurface.directSky ? texture : null
            strokeWidth: materialSurface.rimWidth > 0 ? materialSurface.rimWidth : -1
            strokeColor: Qt.tint(materialSurface.rim, Qt.alpha(materialSurface.material?.accent ?? materialSurface.rim, 0.48 * materialSurface.pulse))
        }
    }

    Loader {
        id: layers
        anchors.fill: parent
        active: materialSurface.textured
        visible: materialSurface.directSky
        sourceComponent: Item {
            Rectangle { anchors.fill: parent; color: materialSurface.fill; visible: !materialSurface.directSky }
            IslandGif {
                id: backgroundGif
                anchors.fill: parent
                config: materialSurface.scene === "default" ? materialSurface.background : null
                library: materialSurface.library
                display: materialSurface.visible
                moving: materialSurface.moving
            }
            Rectangle {
                anchors.fill: parent
                visible: backgroundGif.ready
                color: Qt.alpha(Qt.color(materialSurface.material?.ink ?? "white").hslLightness > 0.5
                                ? "black" : "white", (materialSurface.material?.contrast ?? 35) / 100)
            }
            Loader {
                anchors.fill: parent
                active: materialSurface.scene !== "default"
                sourceComponent: Item {
                    id: sky
                    readonly property bool animate: materialSurface.moving && materialSurface.visible
                    property double localMs: 0
                    readonly property double sparkleMs: materialSurface.ambientMs < 0 ? localMs : materialSurface.ambientMs
                    Timer {
                        running: sky.animate && materialSurface.ambientMs < 0
                        interval: 100
                        repeat: true
                        onTriggered: sky.localMs += interval
                    }
                    readonly property bool hole: materialSurface.scene === "hole"
                    readonly property bool aurora: materialSurface.scene === "aurora"
                    Canvas {
                        id: backdrop
                        anchors.fill: parent
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        Connections {
                            target: materialSurface
                            function onSceneChanged() { Qt.callLater(backdrop.requestPaint) }
                            function onDarkInkChanged() { backdrop.requestPaint() }
                            function onRChanged() { if (materialSurface.directSky) backdrop.requestPaint() }
                        }
                        onPaint: {
                            if (width < 1 || height < 1) return
                            const c = getContext("2d")
                            c.reset()
                            if (materialSurface.directSky) {
                                const r = materialSurface.r
                                const inset = materialSurface.rimWidth
                                c.beginPath()
                                c.roundedRect(inset,inset,width-2*inset,height-2*inset,r,r)
                                c.clip()
                            }
                            c.save()
                            c.fillStyle = sky.aurora ? "#081e2d" : "#0a1025"
                            c.fillRect(0,0,width,height)
                            function bloom(x,y,r,ink) {
                                const g = c.createRadialGradient(x,y,0,x,y,r)
                                g.addColorStop(0,ink)
                                g.addColorStop(1,"transparent")
                                c.fillStyle = g
                                c.fillRect(x-r,y-r,r*2,r*2)
                            }
                            const r = Math.max(width * .4,height * .7)
                            bloom(.19*width,.9*height,r,sky.aurora ? "#176363" : "#343372")
                            bloom(.82*width,.1*height,r,sky.aurora ? "#32578a" : "#512a68")
                            for (let i=1; i<Math.min(280,24+width*height/1300); ++i) {
                                c.fillStyle = i%4 ? "#7283b0" : "#d3e1ff"
                                c.fillRect(width*((i*.61803)%1),height*((i*i*.3471)%1),i%6 ? 1 : 1.7,1.2)
                            }
                            if (sky.aurora) {
                                for (let i=0;i<width;i+=2) {
                                    const y = height*(.42+.18*Math.sin(6*i/width)+.13*Math.cos(12*i/width))
                                    const g = c.createLinearGradient(0,y-height*.6,0,y+height*.12)
                                    g.addColorStop(0,"transparent")
                                    g.addColorStop(.8,"#4adac9")
                                    g.addColorStop(1,"transparent")
                                    c.globalAlpha = .24+.06*Math.sin(i*1.2)
                                    c.fillStyle=g
                                    c.fillRect(i,0,2,height)
                                }
                                c.globalAlpha=1
                            }
                            if (sky.hole) {
                                const radius = Math.min(height*.25,width*.12)
                                c.save()
                                c.translate(width*(height<64 ? .68 : .72),height*.48)
                                c.rotate(-.23)
                                bloom(0,0,radius*2.7,"#ce7847")
                                function ring(rx,ry,w,color) {
                                    c.beginPath()
                                    c.ellipse(-rx,-ry,rx*2,ry*2)
                                    c.lineWidth=w
                                    c.strokeStyle=color
                                    c.stroke()
                                }
                                for (let k=0;k<7;k++)
                                    ring(radius*(1.55+k*.23),radius*(.18+k*.044),radius*.049,k%2 ? "#e59862" : "#ae5963")
                                ring(radius,radius,radius*.13,"#ffe1a6")
                                c.fillStyle="#050516"
                                c.fill()
                                ring(radius*.98,radius*.98,radius*.042,"#fff6cc")
                                c.beginPath()
                                c.moveTo(-radius*2.8,0)
                                c.quadraticCurveTo(0,radius*.98,radius*2.8,0)
                                c.strokeStyle="#ffbd7d"
                                c.lineWidth=radius*.09
                                c.stroke()
                                c.beginPath()
                                c.moveTo(-radius*2.7,0)
                                c.bezierCurveTo(-radius*.9,0,-radius*1.5,-radius*1.24,0,-radius*1.24)
                                c.bezierCurveTo(radius*1.5,-radius*1.24,radius*.9,0,radius*2.7,0)
                                c.strokeStyle="#ffce87"
                                c.lineWidth=radius*.065
                                c.stroke()
                                c.restore()
                            }
                            c.restore()
                            c.fillStyle = materialSurface.darkInk ? "#bcebf3ff" : (height > 125 ? "#5906091a" : "#2206091a")
                            c.fillRect(0,0,width,height)
                        }
                    }
                    Repeater {
                        model: sky.height < 65 ? 5 : 17
                        Rectangle {
                            required property int index
                            x: parent.width*(.10+.78*((index*.618+0.11)%1))
                            y: parent.height*(.12+.72*((index*.317+0.12)%1))
                            width: index%3 ? 2 : 3
                            height: width
                            radius: 2
                            color: sky.aurora ? "#74ffe1" : "#ffeacd"
                            opacity: sky.animate ? .51 + .39 * Math.sin(index + sky.sparkleMs * 6.283185 / (1900 + index*174)) : .56
                        }
                    }

                }
            }
            Repeater {
                model: !materialSurface.directSky && materialSurface.material?.scan ? Math.ceil(materialSurface.height / 5) : 0
                Rectangle {
                    required property int index
                    y: index * 5
                    width: materialSurface.width
                    height: 1
                    color: Qt.alpha(materialSurface.material.border, index % 4 === 0 ? 0.09 : 0.038)
                }
            }
        }
    }
    ShaderEffectSource {
        id: texture
        anchors.fill: parent
        visible: false
        sourceItem: layers.item
        live: true
    }
}
