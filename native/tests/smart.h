#pragma once
#include "interaction.h"
#include <QScreen>
#include <QProcess>
#include "../src/window/Desktop.h"

inline int testPersistence(QQuickWindow *window,const QString &path){
    auto prefs=window->findChild<QObject*>("preferences");
    if(!prefs) return 151;
    if(qEnvironmentVariableIsSet("TABLETKA_TEST_INI"))
        return prefs->property("outline").toBool() && prefs->property("browserMode").toInt()==1 ? 0 : 152;
    prefs->setProperty("outline",true);
    prefs->setProperty("browserMode",1);
    QEventLoop writes;
    QTimer::singleShot(900,&writes,&QEventLoop::quit);
    writes.exec();
    QMetaObject::invokeMethod(prefs,"sync");
    QProcess child;
    auto env=QProcessEnvironment::systemEnvironment();
    env.insert("TABLETKA_TEST_INI",path);
    child.setProcessEnvironment(env);
    child.start(QCoreApplication::applicationFilePath(),{"--smart-persistence-test"});
    return child.waitForFinished(15000) ? child.exitCode() : 153;
}

// Optional integration test. Start a maximized Chrome window in an isolated
// profile. WindowFromPoint checks input routing without sending user clicks.
inline void testBrowser(QQuickWindow *window,Desktop &desktop){
    const bool fixture=QCoreApplication::arguments().contains("--fixture");
    const auto browser=fixture ? QCoreApplication::applicationFilePath().section('/',-1).toLower() : "chrome.exe";
    auto prefs=window->findChild<QObject*>("preferences");
    auto smart=window->findChild<QObject*>("smart");
    auto timer=new QTimer(window);
    prefs->setProperty("layout",1);
    if(fixture){
        prefs->setProperty("browserNames",browser);
        auto host=new QProcess(window);
        QTimer::singleShot(700,host,[host]{
            host->start(QCoreApplication::applicationFilePath(),{"--smart-host"});
        });
        QObject::connect(qApp,&QCoreApplication::aboutToQuit,host,[host]{
            host->terminate();
            host->waitForFinished(2000);
        });
    }
    QObject::connect(timer,&QTimer::timeout,window,[=,&desktop,i=0,wait=0]() mutable {
        HWND target=fixture ? FindWindowW(nullptr,L"TABLETKA browser overlap test") : GetForegroundWindow();
        if(fixture && target) desktop.inspectWindow(WId(target));
        auto app=desktop.foregroundInfo();
        if(wait%5==0) qInfo("Foreground browser=%d max=%d monitor=%s overlap=%d peek=%d",app["browser"].toBool(),
             app["maximized"].toBool(),qPrintable(app["monitor"].toString()),smart->property("applies").toBool(),smart->property("peeking").toBool());
        if(++wait>25) return QCoreApplication::exit(155);
        if(app["exe"]!=browser || !app["maximized"].toBool()) return;
        auto hwnd=HWND(window->winId());
        RECT r{};
        GetWindowRect(hwnd,&r);
        if(i==0 && !smart->property("peeking").toBool()) return;
        qInfo("Browser step %d browser=%d max=%d peek=%d hidden=%d %s",i,app["browser"].toBool(),
              app["maximized"].toBool(),smart->property("peeking").toBool(),!window->isVisible(),
              qPrintable(desktop.resources()));
        if(i==3) prefs->setProperty("browserMode",3);
        if(i==6 && window->isVisible()) return QCoreApplication::exit(156);
        if(i==7) prefs->setProperty("browserMode",1);
        if(i==9){
            POINT pt{r.left+180,r.top+16};
            if(GetAncestor(WindowFromPoint(pt),GA_ROOT)!=hwnd) return QCoreApplication::exit(157);
            smart->setProperty("passing",true);
            auto hit=GetAncestor(WindowFromPoint(pt),GA_ROOT);
            smart->setProperty("passing",false);
            if(hit!=target) return QCoreApplication::exit(158);
            QCoreApplication::quit();
        }
        ++i;
    });
    timer->start(1000);
}


inline void testSmart(QQuickWindow *window){
    auto prefs=window->findChild<QObject*>("preferences");
    auto smart=window->findChild<QObject*>("smart");
    QQuickWindow *settings=nullptr;
    for(auto w:QGuiApplication::allWindows())
        if(w->objectName()=="settings") settings=qobject_cast<QQuickWindow*>(w);
    auto timer=new QTimer(window);
    QObject::connect(timer,&QTimer::timeout,window,[=,i=0,off=QColor()]() mutable {
        auto fail=[i]{qInfo("Smart check failed at %d",i);QCoreApplication::exit(150);};
        auto dir=QCoreApplication::applicationDirPath();
        if(!prefs || !smart || !settings) return fail();
        if(i==0){
            if(settings->isVisible()) return fail();
            prefs->setProperty("transitions",false);
            prefs->setProperty("autoExpand",false);
            prefs->setProperty("expandedAudio",true);
            prefs->setProperty("weather",false);
        }
        // Each pair samples the actual top edge before and after the toggle.
        if(i>0 && i<=84){
            auto shot=window->grabWindow();
            if(shot.isNull()) return fail();
            int n=i-1;
            auto edge=shot.pixelColor(shot.width()/2,window->property("expanded").toBool()?0:qRound(2*window->devicePixelRatio()));
            if(n%2 && edge==off) return fail();
            if(n%12==4 && shot.pixelColor(shot.width()/2,0).alpha()>2) return fail();
            if(!(n%2)) off=edge;
            if(n/12==3) shot.save(dir+QString("/border-%1.png").arg(n%12));
        }
        if(i<84){
            prefs->setProperty("style",i/12);
            prefs->setProperty("outline",bool(i%2));
            prefs->setProperty("effect",i%6>=4 ? 4 : 0);
            window->setProperty("sampleMask",i%6>=2 ? 4 : 0);
            window->setProperty("expanded",bool((i/6)%2));
        }else switch(i){
        case 84:
            timer->setInterval(500);
            window->setProperty("sampleMask",0);
            window->setProperty("expanded",false);
            window->setProperty("page",2);
            settings->showNormal();
            break;
        case 85:{
            auto h=reinterpret_cast<HWND>(settings->winId());
            if(settings->transientParent() || settings->flags().testFlag(Qt::WindowStaysOnTopHint)
                || GetWindow(h,GW_OWNER) || (GetWindowLongPtrW(h,GWL_EXSTYLE)&(WS_EX_TOPMOST|WS_EX_TOOLWINDOW))) return fail();
            settings->grabWindow().save(dir+"/behaviour.png");
            settings->showMaximized();
            break;}
        case 86:
            if(settings->visibility()!=QWindow::Maximized) return fail();
            settings->showMinimized();
            break;
        case 87:
            if(settings->visibility()!=QWindow::Minimized) return fail();
            settings->close();
            prefs->setProperty("transitions",true);
            smart->setProperty("app",QVariantMap{{"browser",true},{"exe","chrome.exe"},{"id",42},
                {"monitor",window->screen()->name()},{"area",window->screen()->geometry()}});
            break;
        case 88:
            if(!smart->property("peeking").toBool() || window->size()!=QSize(36,18)) return fail();
            window->grabWindow().save(dir+"/peek.png");
            window->setProperty("sampleMask",8);
            break;
        case 89:
            if(!smart->property("peeking").toBool()) return fail();
            window->grabWindow().save(dir+"/peek-message.png");
            window->setProperty("sampleMask",0);
            {
                auto p=window->geometry().center()-window->position();
                QMouseEvent down(QEvent::MouseButtonPress,p,window->mapToGlobal(p),Qt::LeftButton,Qt::LeftButton,Qt::NoModifier);
                QMouseEvent up(QEvent::MouseButtonRelease,p,window->mapToGlobal(p),Qt::LeftButton,Qt::NoButton,Qt::NoModifier);
                QApplication::sendEvent(window,&down);
                QApplication::sendEvent(window,&up);
            }
            break;
        case 90:
            if(window->width()<=36) return fail();
            prefs->setProperty("browserMode",3);
            break;
        case 91:
            if(window->isVisible()) return fail();
            QMetaObject::invokeMethod(smart,"restore");
            break;
        case 92:
            if(!window->isVisible()) return fail();
            smart->setProperty("app",QVariantMap{});
            smart->setProperty("passing",true);
            if(!(GetWindowLongPtrW(HWND(window->winId()),GWL_EXSTYLE)&WS_EX_TRANSPARENT)) return fail();
            smart->setProperty("passing",false);
            if(GetWindowLongPtrW(HWND(window->winId()),GWL_EXSTYLE)&WS_EX_TRANSPARENT) return fail();
            prefs->setProperty("browserMode",4);
            prefs->setProperty("autoExpand",true);
            break;
        case 93:
            if(!clickButton(window,"manualHit")) return fail();
            break;
        case 94:
            if(!smart->property("peeking").toBool()) return fail();
            timer->setInterval(260);
            break;
        default:{
            static constexpr int pets[]={1,2,7,3,0,12,13,5,14,15,16,17,18,19,20,21,22,23,24};
            int n=i-95;
            if(n>0 && n<=std::size(pets)){
                auto image=window->grabWindow();
                if(image.isNull() || window->mask().isEmpty() || window->mask().contains(QPoint(0,0))) return fail();
                image.save(dir+QString("/pet-%1.png").arg(pets[n-1]));
            }
            if(n<std::size(pets)){
                prefs->setProperty("avatar",pets[n]);
                prefs->setProperty("edge",n%4);
            }else if(n==std::size(pets)){
                timer->setInterval(650);
                if(!clickButton(window,"peekHit")) return fail();
            }else{
                if(smart->property("peeking").toBool() || !window->isVisible()) return fail();
                QCoreApplication::quit();
            }
        }
        }
        ++i;
    });
    timer->start(135);
}
