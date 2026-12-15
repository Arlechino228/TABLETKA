import QtQuick
import "../characters"

Row {
    id: strip
    required property color ink
    required property int styleIndex
    required property bool demo
    readonly property bool showAvatar: prefs.character && prefs.avatar!==11
    readonly property bool showBattery: prefs.batteryIcon && (life.charging || life.low)
    readonly property bool previewing: !demo && root.sampleMask!==0
    readonly property real fixedWidth: clockText.implicitWidth
        + (showAvatar ? companion.width+spacing : 0)
        + (showBattery ? charge.width+spacing : 0)
        + (prefs.weather ? weatherRow.implicitWidth+spacing : 0)
    // Measure the full title independently from the animated viewport.
    // Only the title changes its available space while the window resizes.
    readonly property string caption: previewing ? "PREVIEW" : root.trackTitle
    readonly property real requested: caption ? Math.max(0,Math.min(titleMeasure.advanceWidth+1,168,root.contentLimit-28-fixedWidth-spacing)) : 0
    readonly property real measuredWidth: fixedWidth+(requested>0 ? spacing+requested : 0)
    property real viewport: measuredWidth
    TextMetrics { id: titleMeasure; font: title.font; text: strip.caption }
    spacing: 12
    height: Math.max(implicitHeight,24)
    Text {
        id: clockText
        anchors.verticalCenter: parent.verticalCenter
        text: desktop.clock; color: strip.ink
        font.pixelSize: 13; font.weight: Font.DemiBold
        font.family: strip.styleIndex===5 ? "Consolas" : "Segoe UI"
    }
    Text {
        id: title
        objectName: "compactTitle"
        anchors.verticalCenter: parent.verticalCenter
        text: strip.caption
        visible: text.length>0 && width>0
        width: Math.max(0,Math.min(strip.requested,strip.viewport-strip.fixedWidth-strip.spacing))
        textFormat: Text.PlainText; elide: Text.ElideRight
        color: strip.previewing ? prefs.accent : strip.ink
        font.pixelSize: strip.previewing ? 10 : 12
        onTextChanged: if(root.resizeTime && title.text) fade.restart()
        NumberAnimation { id: fade; target: title; property: "opacity"; from: .2; to: 1; duration: 165 }
    }
    Item {
        id: companion
        anchors.verticalCenter: parent.verticalCenter
        visible: strip.showAvatar
        readonly property real before: life.listening || life.low || life.sleeping || life.surprise ? 10 : 0
        width: pet.width+before+(climate.rain && prefs.accessories ? 24 : 0)
        height: pet.height
        Avatar { id: pet; preview: strip.demo; x: companion.before; ink: strip.ink; inlineBattery: false }
    }
    BatteryGlyph {
        id: charge; objectName: "chargingBadge"
        visible: strip.showBattery
        anchors.verticalCenter: parent.verticalCenter
        width: 25; height: 12; charging: life.charging
    }
    Row {
        id: weatherRow; spacing: 5
        visible: prefs.weather; anchors.verticalCenter: parent.verticalCenter
        WeatherIcon { width: 18; height: 18 }
        Text { text: forecast.data.temp || "—°"; color: strip.ink; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
    }
}