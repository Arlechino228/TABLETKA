import QtQuick

Item {
    id: graph
    implicitHeight: 180
    property string source: ""
    property color tint: palette.accent
    property bool editable: false
    property var points: []
    property string savedCurve: ""
    property int selected: -1
    readonly property bool editing: pointer.pressed && selected >= 0
    readonly property string serialized: points.map(point => point.temp + "c:" + point.pwm).join(",")
    readonly property bool dirty: serialized !== savedCurve
    readonly property bool stale: dirty && source !== savedCurve
    readonly property real plotLeft: 37
    readonly property real plotTop: 10
    readonly property real plotWidth: Math.max(1, width - plotLeft - 22)
    readonly property real plotHeight: Math.max(1, height - plotTop - 23)
    readonly property int minTemp: points.length ? Math.max(0, Math.min(20, points[0].temp)) : 20

    function reset() {
        selected = -1
        savedCurve = source
        points = source ? source.split(",").map(token => {
            const values = token.split("c:")
            return { temp: Number(values[0]), pwm: Number(values[1]) }
        }) : []
    }
    function xFor(temp) { return plotLeft + plotWidth * (temp - minTemp) / (100 - minTemp) }
    function yFor(pwm) { return plotTop + plotHeight * (1 - pwm / 255) }
    function movePoint(index, x, y) {
        const previous = points[index - 1]
        const next = points[index + 1]
        const temp = Math.round(minTemp + (x - plotLeft) / plotWidth * (100 - minTemp))
        const pwm = Math.round(255 * (1 - (y - plotTop) / plotHeight))
        const replacement = {
            temp: Math.max(previous ? previous.temp + 1 : minTemp, Math.min(next ? next.temp - 1 : 100, temp)),
            pwm: Math.max(previous ? previous.pwm : 0, Math.min(next ? next.pwm : 255, pwm))
        }
        if (replacement.temp !== points[index].temp || replacement.pwm !== points[index].pwm) {
            const updated = points.slice()
            updated[index] = replacement
            points = updated
        }
    }

    onSourceChanged: if ((!dirty || source === serialized) && !editing) reset()
    onPointsChanged: canvas.requestPaint()
    onSelectedChanged: canvas.requestPaint()
    onTintChanged: canvas.requestPaint()
    Component.onCompleted: reset()

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: palette.base
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.font = "10px sans-serif"
            ctx.lineWidth = 1
            ctx.strokeStyle = graph.palette.windowText
            ctx.globalAlpha = 0.8
            ctx.fillStyle = graph.palette.windowText
            ctx.textAlign = "right"
            for (let pct = 0; pct <= 100; pct += 25) {
                const y = graph.yFor(pct * 2.55)
                ctx.beginPath()
                ctx.moveTo(graph.plotLeft, y)
                ctx.lineTo(graph.plotLeft + graph.plotWidth, y)
                ctx.globalAlpha = 0.13
                ctx.stroke()
                ctx.globalAlpha = 0.8
                ctx.fillText(pct + "%", graph.plotLeft - 5, y + 3)
            }
            ctx.textAlign = "center"
            for (let temp = 20; temp <= 100; temp += 20)
                ctx.fillText(temp + " °C", graph.xFor(temp), height - 4)
            if (!graph.points.length)
                return
            ctx.beginPath()
            ctx.globalAlpha = 1
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.strokeStyle = graph.tint
            ctx.lineWidth = 2.5
            graph.points.forEach((point, index) => {
                const x = graph.xFor(point.temp), y = graph.yFor(point.pwm)
                if (index === 0) ctx.moveTo(x, y)
                else ctx.lineTo(x, y)
            })
            ctx.stroke()
            ctx.lineTo(graph.xFor(graph.points[graph.points.length - 1].temp), graph.yFor(0))
            ctx.lineTo(graph.xFor(graph.points[0].temp), graph.yFor(0))
            ctx.closePath()
            const area = ctx.createLinearGradient(0, 0, 0, graph.yFor(0))
            area.addColorStop(0, Qt.alpha(graph.tint, 0.28))
            area.addColorStop(1, Qt.alpha(graph.tint, 0.025))
            ctx.fillStyle = area
            ctx.fill()
            graph.points.forEach((point, index) => {
                ctx.beginPath()
                ctx.fillStyle = index === graph.selected ? graph.palette.windowText : graph.tint
                ctx.arc(graph.xFor(point.temp), graph.yFor(point.pwm), index === graph.selected ? 6 : 4, 0, 2 * Math.PI)
                ctx.fill()
                ctx.strokeStyle = graph.palette.base
                ctx.lineWidth = 1.4
                ctx.stroke()
            })
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        enabled: graph.editable && !graph.stale
        preventStealing: true
        onPressed: mouse => {
            let closest = 14 * 14
            graph.selected = -1
            graph.points.forEach((point, index) => {
                const distance = (mouse.x - graph.xFor(point.temp)) ** 2 + (mouse.y - graph.yFor(point.pwm)) ** 2
                if (distance < closest) {
                    closest = distance
                    graph.selected = index
                }
            })
            if (graph.selected < 0)
                mouse.accepted = false
        }
        onPositionChanged: mouse => {
            if (graph.editing)
                graph.movePoint(graph.selected, mouse.x, mouse.y)
        }
        onCanceled: graph.selected = -1
    }
}
