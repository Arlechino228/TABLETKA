import QtQuick

Item {
    id: glyph
    property string name: "general"
    readonly property alias status: picture.status
    implicitWidth: 24
    implicitHeight: 24

    Image {
        id: picture
        anchors.fill: parent
        source: glyph.name !== "logo" ? "../icons/" + glyph.name + ".svg"
            : String(Qt.resolvedUrl(".")).startsWith("qrc:") ? "qrc:/data/tabletka.svg" : "../../../data/tabletka.svg"
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        fillMode: Image.PreserveAspectFit
    }
}
