import QtQuick
Item {
    id: icon
    property string kind: forecast.data.kind || ""
    Image {
        anchors.fill: parent
        source: "qrc:/assets/weather/"+(({"Clear":"clear","Clear night":"night","Frost":"frost","Wind":"wind","Fog":"fog","Storm":"storm"})[icon.kind] || "cloud")+".svg"
        opacity: icon.kind ? 1 : 0.65
    }
    Repeater {
        model: ["Rain","Snow"].includes(icon.kind) ? 3 : 0
        Rectangle {
            x: icon.width*(0.23+index*0.22)
            width: Math.max(1.5,icon.width*0.07); height: icon.kind==="Snow" ? width : width*2
            color: icon.kind==="Snow" ? "#eef8ff" : "#55b7e9"; radius: width/2
            rotation: icon.kind==="Snow" ? 0 : 20; y: icon.height*0.8
            SequentialAnimation on y {
                running: moving && icon.visible
                loops: Animation.Infinite
                PauseAnimation { duration: index*95 }
                NumberAnimation { from: icon.height*0.7; to: icon.height*0.88; duration: 540 }
            }
        }
    }
}
