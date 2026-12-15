import QtQuick

// 14 x 12 logical pixels. Only the body is rasterized, once per selection.
Item {
    id: body
    required property int kind
    property real lookX: 0
    property real lookY: 0
    property bool blink: false
    property bool happy: false
    property bool startled: false
    property bool shades: false
    property real pulse: 0
    readonly property bool lens: [17,20,24].includes(kind)
    readonly property bool screen: [1,2,18,19].includes(kind)
    readonly property int eyeY: [6,4,5,5,6,5,6,7,5,5,5,5,7,5,6,6,5,5,5,5,5,4,6,6,4][kind] || 5
    readonly property real gap: kind===1 ? 3.2 : kind===13 ? 1.5 : kind===5 ? 2.6 : 2
    width: 28; height: 24
    Canvas {
        id: pixels
        anchors.fill: parent; smooth: false
        property int code: body.kind
        onCodeChanged: requestPaint()
        onPaint: {
            let c=getContext("2d")
            c.clearRect(0,0,width,height)
            const white="#f3f8ff", ink="#162337", blue="#86dfff", pink="#ff91a4", gold="#ffbb42", red="#fa5261", green="#68da8b"
            function r(x,y,w,h,t){ c.fillStyle=t;c.fillRect(x*2,y*2,w*2,h*2) }
            function box(x,y,w,h,t){
                r(x+1,y,w-2,h,t);r(x,y+1,w,h-2,t)
            }
            function ears(t){
                for(let x of [2,9]){
                    r(x,1,3,4,t);r(x+(x===2?0:2),0,1,1,t);r(x+1,2,1,2,pink)
                }
            }
            switch(code){
            case 0: case 23:
                let fur=code===0 ? white : "#ff863b"
                ears(fur);box(1,4,12,6,fur);r(3,10,8,1,fur)
                if(code===23){r(2,8,10,2,white);r(4,10,6,1,white)}
                else for(let x of [0,12]){r(x,7,2,1,"#b5cadb");r(x,9,2,1,"#b5cadb")}
                r(6,8,2,1,code===0?pink:ink);break
            case 1:break
            case 2:
                r(6,1,2,2,white);r(6,0,2,1,red);r(0,5,14,3,blue)
                box(1,2,12,9,white);box(2,3,10,6,ink);r(6,9,2,1,blue);break
            case 3:
                box(2,2,10,8,"#ddd9ff");r(4,1,6,1,white);r(1,7,12,2,"#ddd9ff")
                for(let x of [2,6,10])r(x,9,2,2,"#ddd9ff");break
            case 5:
                r(3,0,1,3,green);r(10,0,1,3,green);box(1,2,12,6,green)
                r(3,8,8,1,green);r(5,9,4,1,green);r(6,8,2,1,ink);break
            case 7:
                box(0,6,14,5,"#5bd9b2");box(2,4,10,5,"#5bd9b2")
                r(4,3,6,1,"#5bd9b2");r(3,5,2,1,white);r(2,10,10,1,"#38b4ab");break
            case 12:
                for(let x of [3,9]){r(x,0,2,6,white);r(x,1,1,3,pink)}
                box(2,5,10,6,white);r(6,9,2,1,pink);break
            case 13:
                box(4,1,6,9,green);r(1,4,2,4,green);r(1,7,4,1,green)
                r(11,3,2,4,green);r(9,6,4,1,green);r(5,0,2,2,pink)
                r(3,9,8,1,gold);r(4,10,6,2,"#db7853");break
            case 14:
                r(6,1,3,2,gold);r(1,6,12,3,gold);box(2,3,10,8,"#ffe479")
                r(6,8,2,1,"#ff833d");r(4,11,2,1,gold);r(8,11,2,1,gold);break
            case 15:
                box(0,5,14,5,white);box(2,3,5,6,white);box(5,2,6,7,white)
                r(2,9,10,1,"#bae1fc");break
            case 16:
                box(2,2,10,7,"#ff87ae");r(4,1,6,1,pink)
                for(let x of [1,4,8,11]){r(x,8,2,2,pink);r(x<7?x-1:x+1,10,2,1,pink)}break
            case 17:
                box(1,3,10,7,"#a4b9d1");r(11,5,2,3,blue);r(13,4,1,5,blue)
                r(2,2,4,1,white);r(2,4,1,1,red);break
            case 18:
                r(4,0,1,1,white);r(9,0,1,1,white);r(5,1,4,1,white)
                box(0,2,14,8,"#ff9964");box(1,3,10,6,ink);r(12,4,1,1,white);r(12,6,1,1,white)
                r(2,10,2,1,gold);r(10,10,2,1,gold);break
            case 19:
                r(0,4,14,4,blue);box(1,1,12,9,white);box(2,3,10,6,"#293252")
                r(4,2,4,1,blue);r(4,10,6,2,white);r(6,10,2,1,red);break
            case 20:
                box(0,3,14,6,blue);box(2,2,10,8,blue);box(1,4,12,4,ink);box(3,3,8,6,ink);break
            case 21:
                r(6,7,2,5,green);r(3,9,3,1,green);r(8,10,3,1,green)
                for(let xy of [[5,0],[2,2],[8,2],[2,5],[8,5],[5,6]]) box(xy[0],xy[1],4,4,pink)
                box(4,2,6,6,"#ffe175");break
            case 22:
                box(1,1,4,4,"#be8158");box(9,1,4,4,"#be8158");box(2,3,10,8,"#d79b69")
                box(5,7,4,3,"#ffe2ba");r(6,8,2,1,ink);break
            case 24:
                r(6,0,2,2,red);r(5,1,4,2,red);r(4,3,6,6,white);r(3,7,8,2,red)
                r(2,8,2,2,red);r(10,8,2,2,red);r(6,9,2,2,gold);break
            }
        }
    }
    Item {
        x: (body.kind===18 || body.kind===17 ? 12 : 14)+body.lookX*(body.screen?2:1.35)
        y: body.eyeY*2+2+body.lookY*1.35
        Repeater {
            model: body.lens ? 1 : 2
            Rectangle {
                required property int index
                width: body.lens ? (body.kind===24?7:10) : body.kind===1 ? 8 : body.shades ? 7 : body.kind===5 ? 5 : 3
                height: body.blink ? 1 : body.lens ? width : body.kind===1 ? 14 : body.startled ? 6 : body.happy ? 2 : 4
                x: (body.lens?0:(index?1:-1)*body.gap*2)-width/2
                y: -height/2; radius: body.lens || body.kind===1 ? width/2 : 1
                color: body.shades ? "#142035" : body.screen ? (body.kind===1?"white":"#66edff") : "#112031"
                border.color: "#75eeff"; border.width: body.lens && !body.blink ? 1 : 0
                Rectangle {
                    visible: (body.lens || body.shades) && !body.blink
                    anchors.centerIn: parent; width: 3; height: 3; color: "#b0faff"; radius: 1
                }
            }
        }
        Rectangle {
            visible: !body.lens && body.kind!==1 && ![0,12,14,22,23].includes(body.kind) && (body.happy || body.startled)
            x: -1.5; y: 2; width: 3; height: body.startled ? 3 : 1.5; radius: 1
            color: body.screen ? "#75eeff" : "#7c4258"
        }
    }
    Rectangle {
        visible: body.kind===24; x:12; y:20; width:4; height:2+4*body.pulse; color:"#ffb54d"
    }
}
