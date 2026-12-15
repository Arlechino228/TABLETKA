import QtQuick
Rectangle {
    id: button
    property string label
    property string icon
    property color ink: "#f0f6fc"
    property bool primary: false
    property bool quiet: false
    property bool selected: false
    property real grow: label ? 1 : 0
    property string expandedLabel: label
    signal clicked()
    TextMetrics { id: labelWidth; text: button.expandedLabel; font.pixelSize: 13 }
    Behavior on grow { NumberAnimation { duration: moving && !testing ? 190 : 0; easing.type: Easing.OutCubic } }
    width: icon ? 28+(labelWidth.advanceWidth+14)*grow : Math.max(30,caption.implicitWidth+20)
    height: 30; radius: height/2; clip: !!icon
    color: primary ? prefs.accent : hit.containsMouse || selected ? "#304353" : quiet ? "transparent" : "#243340"
    opacity: enabled ? 1 : 0.4
    Image {
        visible: !!button.icon
        source: visible ? "qrc:/assets/icons/island/"+button.icon+".svg" : ""
        width: 15; height: 15
        anchors.verticalCenter: parent.verticalCenter
        x: button.expandedLabel ? 6.5+3.5*button.grow : (parent.width-width)/2
        opacity: button.selected || hit.containsMouse ? 1 : 0.78
    }
    Text {
        id: caption; text: button.expandedLabel
        anchors.verticalCenter: parent.verticalCenter
        x: button.icon ? 32 : (parent.width-width)/2
        color: button.primary ? "#102432" : "#f0f6fc"; font.pixelSize: 13; opacity: button.grow; visible: button.grow>0
    }
    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: button.clicked() }
}
