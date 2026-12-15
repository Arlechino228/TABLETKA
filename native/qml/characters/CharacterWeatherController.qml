import QtQuick
QtObject {
    readonly property var data: forecast.data
    readonly property bool confirmed: prefs.weather && prefs.climateFx && forecast.confirmed
    readonly property string kind: root.sampleMask&1 ? "Snow" : root.sampleMask&2 ? "Rain" : confirmed ? (data.kind || "") : ""
    readonly property bool snow: kind==="Snow"
    readonly property bool storm: kind==="Storm"
    readonly property bool rain: kind==="Rain" || storm
    readonly property int strength: storm ? 4 : !rain ? 0 : root.sampleMask&2 ? 2 :
        [51,56,61,66,80].includes(data.code) ? 1 : [55,65,67,82].includes(data.code) ? 3 : 2
    readonly property bool wind: confirmed && data.windSpeed>35
    readonly property bool night: confirmed && !data.day
    readonly property bool hot: confirmed && data.celsius>=32
}
