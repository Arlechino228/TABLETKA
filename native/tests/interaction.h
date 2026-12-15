#pragma once
#include <QQuickWindow>
#include <QTimer>
#include <cmath>
#include <QMouseEvent>
#include <QApplication>
#include <windows.h>
#include <dwmapi.h>
inline bool nativeCorners(QQuickWindow *window){
    auto h=reinterpret_cast<HWND>(window->winId());
    DWM_SYSTEMBACKDROP_TYPE backdrop{};
    if(SUCCEEDED(DwmGetWindowAttribute(h,DWMWA_SYSTEMBACKDROP_TYPE,&backdrop,sizeof(backdrop)))
        && backdrop!=DWMSBT_NONE) return false;
    RECT r{};
    GetWindowRect(h,&r);
    const int x=r.right-r.left-1, y=r.bottom-r.top-1;
    auto region=CreateRectRgn(0,0,0,0);
    const bool valid=GetWindowRgn(h,region)!=ERROR && PtInRegion(region,x/2,y/2)
        && !PtInRegion(region,0,0) && !PtInRegion(region,x,0)
        && !PtInRegion(region,0,y) && !PtInRegion(region,x,y);
    DeleteObject(region);
    return valid;
}

// Send input to this window only, without moving the system cursor.
inline void testHover(QQuickWindow *window){
    auto move=[window](QPoint p){
        auto global=window->mapToGlobal(p);
        window->setProperty("testPoint",global);
        QMouseEvent event(QEvent::MouseMove,p,global,Qt::NoButton,Qt::NoButton,Qt::NoModifier);
        QApplication::sendEvent(window,&event);
    };
    auto click=[window,move](QPoint p){
        move(p);
        auto global=window->mapToGlobal(p);
        QMouseEvent down(QEvent::MouseButtonPress,p,global,Qt::LeftButton,Qt::LeftButton,Qt::NoModifier);
        QMouseEvent up(QEvent::MouseButtonRelease,p,global,Qt::LeftButton,Qt::NoButton,Qt::NoModifier);
        QApplication::sendEvent(window,&down);
        QApplication::sendEvent(window,&up);
    };
    QTimer::singleShot(400,window,[=]{
        for(auto w:QGuiApplication::allWindows())
            if(w->objectName()=="settings" && w->isVisible()) return QCoreApplication::exit(15);
        if(window->property("expanded").toBool() || !nativeCorners(window)) return QCoreApplication::exit(16);
        move({80,15});
    });
    QTimer::singleShot(1200,window,[=]{
        if(!window->property("expanded").toBool()) return QCoreApplication::exit(11);
        if(!nativeCorners(window)) return QCoreApplication::exit(17);
        click({90,100});
    });
    QTimer::singleShot(1470,window,[=]{
        if(!window->property("music").toBool()) return QCoreApplication::exit(18);
        click({35,35});
    });
    QTimer::singleShot(1800,window,[=]{
        if(!window->property("expanded").toBool()) return QCoreApplication::exit(12);
        if(window->property("music").toBool()) return QCoreApplication::exit(19);
        window->setProperty("reverseArmed",true);
        move({-50,-50});
        QEvent leave(QEvent::Leave);
        QApplication::sendEvent(window,&leave);
    });
    QObject::connect(window,&QQuickWindow::afterAnimating,window,[=]{
        if(!window->property("reverseArmed").toBool()) return;
        double phase=window->property("phase").toDouble();
        if(window->property("expanded").toBool() || phase>=.9 || phase<=.1) return;
        window->setProperty("reverseArmed",false);
        move({80,15});
        if(!window->property("expanded").toBool() || std::abs(window->property("phase").toDouble()-phase)>.04)
            return QCoreApplication::exit(50);
    });

    QTimer::singleShot(2850,window,[=]{
        if(window->property("reverseArmed").toBool() || window->property("phase").toDouble()<.99) return QCoreApplication::exit(51);
        move({-50,-50});
        QEvent leave(QEvent::Leave);
        QApplication::sendEvent(window,&leave);
    });
    QTimer::singleShot(3850,window,[=]{
        QCoreApplication::exit(window->property("expanded").toBool() || !nativeCorners(window) ? 13 : 0);
    });
}




#include <QQuickItem>
inline QQuickItem *visibleItem(QQuickItem *item,const QString &name){
    if(!item->isVisible()) return nullptr;
    if(item->objectName()==name) return item;
    for(auto child:item->childItems())
        if(auto match=visibleItem(child,name)) return match;
    return nullptr;
}
inline bool clickButton(QQuickWindow *window,const QString &name){
    auto item=visibleItem(window->contentItem(),name);
    if(!item || !item->isEnabled()) return false;
    auto p=item->mapToScene(item->boundingRect().center()).toPoint();
    auto global=window->mapToGlobal(p);
    window->setProperty("testPoint",global);
    QMouseEvent down(QEvent::MouseButtonPress,p,global,Qt::LeftButton,Qt::LeftButton,Qt::NoModifier);
    QMouseEvent up(QEvent::MouseButtonRelease,p,global,Qt::LeftButton,Qt::NoButton,Qt::NoModifier);
    QApplication::sendEvent(window,&down);
    QApplication::sendEvent(window,&up);
    return true;
}
inline void testSettings(QQuickWindow *island){
    for(int i=0;i<3;i++){
        int start=300+i*2100;
        QTimer::singleShot(start,island,[=]{
            island->setProperty("expanded",true);
            island->setProperty("section",0);
        });
        QTimer::singleShot(start+600,island,[=]{
            if(i<2 && !clickButton(island,"nav-weather")) QCoreApplication::exit(21);
        });
        QTimer::singleShot(start+1000,island,[=]{
            if(i<2 && island->property("section").toInt()!=7) return QCoreApplication::exit(22);
            if(!clickButton(island,QStringList{"changeCity","weatherSettings","gear"}[i])) QCoreApplication::exit(23);
        });
        QTimer::singleShot(start+1550,island,[=]{
            QQuickWindow *settings=nullptr;
            for(auto w:QGuiApplication::allWindows())
                if(w->objectName()=="settings") settings=qobject_cast<QQuickWindow*>(w);
            if(!settings || !settings->isVisible() || island->property("expanded").toBool())
                return QCoreApplication::exit(24);
            if(!settings->screen()->availableGeometry().contains(settings->geometry().center()))
                return QCoreApplication::exit(25);
            if(i<2){
                if(!clickButton(settings,"cityField")) return QCoreApplication::exit(26);
                auto field=visibleItem(settings->contentItem(),"cityField");
                if(!field || !field->hasActiveFocus()) return QCoreApplication::exit(27);
            }
            settings->close();
            if(i==2) QCoreApplication::exit(0);
        });
    }
}

inline void testDynamic(QQuickWindow *window,EventManager *events){
    auto timer=new QTimer(window);
    auto dir=QCoreApplication::applicationDirPath();
    QObject::connect(timer,&QTimer::timeout,window,[=,i=0,base=0,titleWidth=0]() mutable {
        auto check=[&](const QString &name){return visibleItem(window->contentItem(),name)!=nullptr;};
        auto click=[&](const QString &name){return clickButton(window,name);};
        auto capture=[&](QString tag){window->grabWindow().save(dir+"/adaptive-"+tag+".png");};
        int w=window->width();
        if(!nativeCorners(window)) return QCoreApplication::exit(30);
        switch(i++){
        case 0:
            base=w;
            if(w>=280 || w<60) return QCoreApplication::exit(31);
            capture("idle");
            window->setProperty("testTitle","A long song title that must be elided at the configured maximum");
            break;
        case 1:
            if(!check("compactTitle") || w<=base || w>base+181) return QCoreApplication::exit(32);
            capture("song");
            titleWidth=w;
            window->setProperty("testTitle","Jazz");
            break;
        case 2:
            if(w>=titleWidth || w<=base) return QCoreApplication::exit(33);
            window->setProperty("testTitle","");
            break;
        case 3:
            if(w!=base || check("compactTitle")) return QCoreApplication::exit(34);
            events->post("check","USB device connected to Windows",2,"usb");
            break;
        case 4:
            if(window->property("expanded").toBool() || !check("compactEvent") || w<=base) return QCoreApplication::exit(35);
            capture("event");
            events->clear("check");
            break;
        case 5:
            if(w!=base || check("compactEvent")) return QCoreApplication::exit(36);
            window->setProperty("expanded",true);
            break;
        case 6:
            if(!check("batteryIndicator")){
                auto nav=visibleItem(window->contentItem(),"topNavigation");
                if(!nav) return QCoreApplication::exit(37);
                nav->setProperty("power",64);
            }
            break;
        case 7:
            if(!click("batteryIcon")) return QCoreApplication::exit(38);
            break;
        case 8:
            if(!check("batteryPage") || !check("wifiPanel") || !check("power-Shutdown") || check("quickPanelButton")) return QCoreApplication::exit(39);
            capture("center");
            if(!click("mixerButton")) return QCoreApplication::exit(40);
            break;
        case 9:
            if(!check("mixerPage") || !check("batteryPage") || !check("power-Shutdown")) return QCoreApplication::exit(41);
            capture("mixer");
            if(!click("batteryPercent")) return QCoreApplication::exit(42);
            break;
        case 10:
            if(!check("batteryPage") || !click("power-Shutdown")) return QCoreApplication::exit(43);
            break;
        case 11:
            if(!click("cancelPower")) return QCoreApplication::exit(44);
            break;
        case 12:
            if(!check("power-Shutdown") || !click("nav-bell")) return QCoreApplication::exit(45);
            break;
        case 13:
            if(window->property("section").toInt()!=3) return QCoreApplication::exit(46);
            window->setProperty("expanded",false);
            break;
        case 14:
            if(window->property("phase").toDouble()!=0) return QCoreApplication::exit(47);
            qInfo("Adaptive widths: idle %d, long title %d",base,titleWidth);
            QCoreApplication::exit(0);
        }
    });
    timer->start(590);
}

inline void testUpdateBanner(QQuickWindow *window,EventManager *events){
    auto timer=new QTimer(window);
    QObject::connect(timer,&QTimer::timeout,window,[=,i=0,base=0]() mutable {
        auto check=[&](const QString &name){return visibleItem(window->contentItem(),name)!=nullptr;};
        auto click=[&](const QString &name){return clickButton(window,name);};
        auto capture=[&](QString tag){window->grabWindow().save(QCoreApplication::applicationDirPath()+"/adaptive-"+tag+".png");};
        int w=window->width();
        switch(i++){
        case 0:
            base=w;
            events->post("update","TABLETKA Update Available    1.2.0-dev.7",3,"bell");
            break;
        case 1:
            if(!check("compactEvent") || w<=base) return QCoreApplication::exit(48);
            capture("update");
            if(!click("updateAction")) return QCoreApplication::exit(49);
            break;
        case 2:
            qInfo("Update banner page=%d, active=%d",window->property("page").toInt(),check("compactEvent"));
            if(window->property("page").toInt()!=6) return QCoreApplication::exit(50);
            if(events->current().value("type")=="update") return QCoreApplication::exit(52);
            for(auto view:QApplication::allWindows())
                if(view->objectName()=="settings" && view->isVisible()) return QCoreApplication::exit(0);
            return QCoreApplication::exit(51);
        }
    });
    timer->start(900);
}

inline void testLiving(QQuickWindow *window){
    auto timer=new QTimer(window);
    QObject::connect(timer,&QTimer::timeout,window,[window,i=0]() mutable {
        constexpr int modes[]={0,5,6,12,17,32,64,128,0};
        int mask=modes[i];
        auto has=[window](QString name){return visibleItem(window->contentItem(),name)!=nullptr;};
        auto image=window->grabWindow();
        auto path=QCoreApplication::applicationDirPath()+"/living-"+QString::number(window->devicePixelRatio())+"-"+QString::number(mask)+".png";
        if(image.isNull() || !image.save(path) || image.pixelColor(0,0).alpha() || !nativeCorners(window)) return QCoreApplication::exit(60+i);
        if(!has("livingAvatar") || has("compactEvent")!=bool(mask&40) || window->property("expanded").toBool()) return QCoreApplication::exit(70+i);
        if((mask&4) && (!has("wave") || !has("headphones") || image.pixelColor(image.width()/2,image.height()-1).alpha()>100)) return QCoreApplication::exit(80+i);
        if(has("winter")!=bool(mask&1) || has("umbrella")!=bool(mask&2) || ((mask&16)&&!has("chargingBadge"))) return QCoreApplication::exit(90+i);
        if(mask&3){
            bool found=false;
            for(auto w:QGuiApplication::allWindows()) if(w->objectName()=="precipitation" && w->isVisible()){
                found=w->flags().testFlag(Qt::WindowTransparentForInput);
                auto hwnd=reinterpret_cast<HWND>(w->winId());
                found=found && (GetWindowLongPtrW(hwnd,GWL_EXSTYLE)&WS_EX_TRANSPARENT);
            }
            if(!found) return QCoreApplication::exit(100+i);
        }
        if(++i==std::size(modes)) return QCoreApplication::exit(0);
        window->setProperty("sampleMask",modes[i]);
    });
    timer->start(850);
}
