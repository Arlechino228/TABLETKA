import QtQuick
Item {
    id: finder
    signal back()
    property int category: 0
    function update() { launcher.search(entry.text,category,testing) }
    onCategoryChanged: update()
    Component.onCompleted: {
        update()
        if (!testing) { root.requestActivate(); entry.forceActiveFocus() }
    }
    Rectangle {
        width: parent.width-46; height: 36; color: "#243340"; radius: 10
        border.color: entry.activeFocus ? prefs.accent : "#405467"
        Image { x: 10; y: 9; width: 18; height: 18; source: "qrc:/assets/icons/island/search.svg" }
        TextInput {
            id: entry; x: 39; width: parent.width-52; height: parent.height; verticalAlignment: TextInput.AlignVCenter
            color: "white"; selectByMouse: true; clip: true; maximumLength: 100; font.pixelSize: 14
            Text { visible: !entry.text; anchors.verticalCenter: parent.verticalCenter; color: "#b1c2d1"; text: "Search apps, files, settings or calculate" }
            onTextChanged: finder.update()
            Keys.onEscapePressed: finder.back()
        }
    }
    PillButton { anchors.right: parent.right; icon: "back"; width: 38; height: 36; onClicked: finder.back() }
    Row {
        y: 46; spacing: 6
        Repeater {
            model: ["All","Apps","Files","System","Calculator"]
            PillButton { width: 160; label: modelData; selected: index===finder.category; onClicked: finder.category=index }
        }
    }
    Text {
        y: 88; color: board.muted
        text: finder.category===4 ? "Use two numbers and +, −, * or /" : "Favorites first   ·   Recent   ·   Results"
    }
    GridView {
        y: 116; height: parent.height-y; width: parent.width; clip: true
        model: launcher.results; cellWidth: width/3; cellHeight: 55
        delegate: Rectangle {
            width: GridView.view.cellWidth-6; height: 49; radius: 8; color: hit.containsMouse ? "#304353" : "#243340"
            Text { x: 10; y: 5; width: parent.width-52; text: modelData.name; textFormat: Text.PlainText; color: "#f0f6fc"; elide: Text.ElideMiddle; font.pixelSize: 14 }
            Text { x: 10; y: 26; text: ["","App","File","System","Calculator"][modelData.group]+(modelData.recent ? "   ·   Recent" : ""); color: "#abc2d7"; font.pixelSize: 11 }
            MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; enabled: !!modelData.url; onClicked: if (launcher.open(index)) root.expanded=false }
            PillButton { visible: !!modelData.url; anchors.right: parent.right; y: 9; label: modelData.pinned ? "★" : "☆"; quiet: true; onClicked: launcher.pin(index) }
        }
        Text { visible: !parent.count; text: "No results"; color: board.muted; anchors.centerIn: parent }
    }
}
