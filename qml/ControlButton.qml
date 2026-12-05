import QtQuick
import org.kde.kirigami as Kirigami

PillButton {
    id: button
    property string iconName
    property int iconSize: 20
    property color iconColor: palette.windowText

    width: iconSize + 12
    height: iconSize + 12
    padding: 0
    quiet: true
    opacity: enabled ? 1 : 0.35
    Accessible.name: iconName
    contentItem: Item {
        Kirigami.Icon {
            anchors.centerIn: parent
            width: button.iconSize
            height: button.iconSize
            source: button.iconName
            color: button.iconColor
            isMask: true
        }
    }
}
