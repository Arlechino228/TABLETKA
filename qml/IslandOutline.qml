import QtQuick
import QtQuick.Shapes

ShapePath {
    id: outline
    required property Item surface
    readonly property real top: surface.topRadius
    readonly property real ear: surface.ear
    readonly property real bottom: surface.r
    readonly property real corner: ear + top
    readonly property int turn: top > 0 ? PathArc.Clockwise : PathArc.Counterclockwise

    startX: top - ear; startY: 0
    PathLine { x: outline.surface.width + outline.ear - outline.top; y: 0 }
    PathArc { x: outline.surface.width; y: outline.corner; radiusX: outline.corner; radiusY: outline.corner; direction: outline.turn }
    PathLine { x: outline.surface.width; y: outline.surface.height - outline.bottom }
    PathArc { x: outline.surface.width - outline.bottom; y: outline.surface.height; radiusX: outline.bottom; radiusY: outline.bottom }
    PathLine { x: outline.bottom; y: outline.surface.height }
    PathArc { x: 0; y: outline.surface.height - outline.bottom; radiusX: outline.bottom; radiusY: outline.bottom }
    PathLine { x: 0; y: outline.corner }
    PathArc { x: outline.top - outline.ear; y: 0; radiusX: outline.corner; radiusY: outline.corner; direction: outline.turn }
}
