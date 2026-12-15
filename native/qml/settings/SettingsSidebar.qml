import QtQuick
Rectangle {
    color: theme.sidebar
    function focusSearch() { query.forceActiveFocus(); query.selectAll() }
    Column {
        x: 14; y: 30; width: parent.width-28; spacing: 5
        Text {
            text: "  TABLETKA"
            font.pixelSize: 16; font.letterSpacing: 2; font.bold: true
            color: theme.ink; height: 38
        }
        Rectangle {
            width: parent.width; height: 33; radius: 9
            color: theme.line
            TextInput {
                id: query
                anchors.fill: parent; anchors.leftMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                color: theme.ink; font.pixelSize: 13; clip: true
                Text { text: "Search settings"; visible: !query.text; anchors.verticalCenter: parent.verticalCenter; color: theme.muted }
            }
        }
        Repeater {
            model: win.names
            Column {
                required property int index
                required property string modelData
                width: parent.width
                visible: (modelData+" "+["color accent style opacity radius theme","position monitor dock","hover animation browser peek hide application transparency quick shutdown power","clock weather character","energy gaming profile","shortcut startup","version"][index]).toLowerCase().includes(query.text.toLowerCase())
                Text {
                    visible: !query.text && (index===0 || index===3)
                    text: index===0 ? "PERSONALIZATION" : "SYSTEM"
                    height: 42; leftPadding: 8; topPadding: 20
                    color: theme.muted; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1
                }
                Rectangle {
                    width: parent.width; height: 38; radius: 9
                    color: root.page===index ? prefs.accent : hit.containsMouse ? theme.line : "transparent"
                    Rectangle {
                        x: 9; y: 7; width: 24; height: 24; radius: 6
                        color: ["#ae59ec","#238df1","#ed7950","#17a7ab","#33ae67","#868998","#3987ff"][index]
                        Image {
                            anchors.centerIn: parent; width: 17; height: 17
                            source: "qrc:/assets/icons/"+["appearance","effects","behaviour","idle","performance","general","updates"][index]+".svg"
                        }
                    }
                    Text {
                        x: 44; anchors.verticalCenter: parent.verticalCenter
                        text: modelData; font.pixelSize: 14
                        color: root.page===index ? "white" : theme.ink
                    }
                    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: root.page=index }
                }
            }
        }
    }
}


