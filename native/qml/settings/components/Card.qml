import QtQuick
Rectangle {
    default property alias childrenContent: stack.data
    width: parent.width
    implicitHeight: stack.implicitHeight+24
    radius: 14; color: theme.card; border.color: theme.line
    Column { id: stack; x: 16; y: 12; width: parent.width-32; spacing: 10 }
}
