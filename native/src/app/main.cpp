#include <QApplication>
#ifdef TABLETKA_SIGNED_UPDATES
#include "updateproduct.h"
#include "windows/windowsupdatetarget.h"
#endif
#include "../control/NativePanel.h"
#include "../audio/ElasticEdge.h"
#include <QSslSocket>
#include "Countdown.h"
#include "Reminders.h"
#include "../events/NotificationService.h"
#include "../events/DeviceEventService.h"
#include "../events/BluetoothEvents.h"
#include <roapi.h>
#include <QFileIconProvider>
#include "../events/ChargingEventService.h"
#include "../power/PowerService.h"
#include "../characters/CharacterManager.h"
#include "../audio/ReactiveAudio.h"
#include "../search/Launcher.h"
#include "../../tests/interaction.h"
#include "../../tests/edges.h"
#include "../../tests/smart.h"
#include "../../tests/refinement.h"
#include "../../tests/calendar.h"
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSystemTrayIcon>
#include <QMenu>
#include <QFile>
#include <QDir>
#include <QSettings>
#include <QTemporaryDir>
#include "../window/Desktop.h"
#include "../settings/Presets.h"
#include "../media/MediaService.h"
#include "../media/LyricsService.h"
#include "../weather/WeatherService.h"

struct Meter : QObject {
    int timers=0;
    bool eventFilter(QObject*,QEvent* e) override {
        if(e->type()==QEvent::Timer) ++timers;
        return false;
    }
};
static bool errors=false;
static void logMessage(QtMsgType type,const QMessageLogContext&,const QString &message){
    QFile file(QCoreApplication::applicationDirPath()+"/interface.log");
    if(file.open(QIODevice::Append)) file.write(message.toUtf8()+"\n");
    if(type>=QtWarningMsg && type<=QtFatalMsg) errors=true;
}
int main(int argc,char **argv){
    QQuickWindow::setDefaultAlphaBuffer(true);
    QQuickWindow::setGraphicsApi(QSGRendererInterface::Direct3D11);
    struct Apartment {
        HRESULT hr=RoInitialize(RO_INIT_SINGLETHREADED);
        ~Apartment(){if(SUCCEEDED(hr)) RoUninitialize();}
    } apartment;
    qmlRegisterType<ElasticEdge>("Tabletka",1,0,"ElasticEdge");
    QApplication app(argc,argv);
    app.setOrganizationName("TabletkaNative");
    app.setApplicationName("TABLETKA");
    app.setQuitOnLastWindowClosed(false);
    if(app.arguments().contains("--smart-host")){
        app.setQuitOnLastWindowClosed(true);
        QWindow host;
        host.setTitle("TABLETKA browser overlap test");
        host.showMaximized();
        host.requestActivate();
        QTimer::singleShot(32000,&app,&QCoreApplication::quit);
        return app.exec();
    }
    bool settingsTest=app.arguments().contains("--settings-test");
    bool updateBannerTest=app.arguments().contains("--update-banner-test");
    bool dynamicTest=app.arguments().contains("--dynamic-test");
    bool livingTest=app.arguments().contains("--living-test");
    bool edgeTest=app.arguments().contains("--edge-test");
    bool audioEdge=app.arguments().contains("--audio-edge-test");
    bool controlsTest=app.arguments().contains("--connectivity-test");
    bool calendarTest=app.arguments().contains("--calendar-test");
    bool liveBrowser=app.arguments().contains("--smart-browser-test");
    bool persistTest=app.arguments().contains("--smart-persistence-test");
    bool smartTest=app.arguments().contains("--smart-test");
    bool refinement=app.arguments().contains("--refinement-test");
    bool interaction=refinement || liveBrowser || persistTest || smartTest || updateBannerTest || calendarTest || controlsTest || audioEdge || edgeTest || livingTest || dynamicTest || settingsTest || app.arguments().contains("--hover-test");
    bool packagedTest=app.arguments().contains("--smoke-test");
    const bool preview=app.arguments().contains("--updates-preview");
    const bool uiPreview=app.arguments().contains("--ui-preview");
    bool smoke=uiPreview || preview || interaction || packagedTest || app.arguments().contains("--smoke");
    HANDLE instance=nullptr;
    if(!smoke){
        instance=CreateMutexW(nullptr,FALSE,L"Local\\TabletkaNative.TABLETKA");
        if(!instance) return 3;
        if(GetLastError()==ERROR_ALREADY_EXISTS){CloseHandle(instance);return 0;}
    }
    app.setApplicationVersion(QStringLiteral(TABLETKA_BUILD_VERSION));
    app.setWindowIcon(QFileIconProvider().icon(QFileInfo(app.applicationFilePath())));
    QTemporaryDir temp;
    bool bench=qEnvironmentVariableIsSet("TABLETKA_BENCH");
    if(smoke || bench){
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat,QSettings::UserScope,persistTest ? qEnvironmentVariable("TABLETKA_TEST_INI",temp.path()) : temp.path());
    }
    qInstallMessageHandler(logMessage);
    if(QSslSocket::availableBackends().contains("schannel"))
        QSslSocket::setActiveBackend("schannel");
    if(!QSslSocket::supportsSsl()) qWarning("HTTPS unavailable");
    QObject *updateService=nullptr;
#ifdef TABLETKA_SIGNED_UPDATES
    if((!smoke || preview) && !bench){
        // Keep the installed updater's state directory across the UI migration.
        app.setOrganizationName(QString());
        auto target=windowsUpdateTarget();
        if(preview) target.stateDirectory=temp.path();
        auto updater=new AppUpdater(nullptr,QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY)),target,&app);
        app.setOrganizationName("TabletkaNative");
        updateService=updater;
    }
#endif
    Desktop desktop(smoke && (!liveBrowser || app.arguments().contains("--fixture")));
    Presets presets;
    MediaService media;
    LyricsService lyrics;
    if(edgeTest){
        QSettings prefs;
        prefs.setValue("city",QVariantMap{{"name","Fixture"}});
        prefs.setValue("forecastV2",QVariantMap{{"name","Fixture"},{"code",71},{"kind","Snow"},
            {"time",QDateTime::currentSecsSinceEpoch()}});
    }
    if(calendarTest) seedWeather();
    WeatherService weather;
    Countdown countdown;
    Reminders reminders;
    QObject::connect(&desktop,&Desktop::clockReset,&reminders,[&]{reminders.check(QDateTime::currentDateTime());});
    Launcher launcher;
    ReactiveAudio reactive;
    CharacterManager characters;
    EventManager events;
    DeviceEventService devices(events);
    BluetoothEvents bluetooth(events,!smoke);
    NotificationService notices(events);
    QObject::connect(&devices,&DeviceEventService::outputChanged,&reactive,&ReactiveAudio::reconnect);
    QObject::connect(&media,&MediaService::changed,&events,[&,last=QString(),known=false]() mutable {
        auto data=media.data();
        reactive.media(data);
        if(data.isEmpty()){known=false;return;}
        auto title=data.value("title").toString();
        if(known && data.value("playing").toBool() && !title.isEmpty() && title!=last)
            events.post("music",title+"   "+data.value("artist").toString(),1,"music");
        known=true;last=title;
    });
    ChargingEventService charging(events);
    PowerService powerService(smoke);
    NativePanel network(networkBackend()),blue(bluetoothBackend()),mixer(mixerBackend());
    QObject::connect(&devices,&DeviceEventService::outputChanged,&mixer,&NativePanel::refresh);
    QObject::connect(&devices,&DeviceEventService::connectivityChanged,&blue,&NativePanel::refresh);
    Meter meter;
    std::atomic_int renders{},settingsFrames{};
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("controlsTest",controlsTest);
    engine.rootContext()->setContextProperty("networkService",&network);
    engine.rootContext()->setContextProperty("bluetoothService",&blue);
    engine.rootContext()->setContextProperty("audioMixer",&mixer);
    engine.rootContext()->setContextProperty("notices",&notices);
    engine.rootContext()->setContextProperty("events",&events);
    engine.rootContext()->setContextProperty("chargingService",&charging);
    engine.rootContext()->setContextProperty("batteryService",&powerService);
    engine.rootContext()->setContextProperty("characters",&characters);
    engine.rootContext()->setContextProperty("reactive",&reactive);
    engine.rootContext()->setContextProperty("launcher",&launcher);
    engine.rootContext()->setContextProperty("reminders",&reminders);
    engine.rootContext()->setContextProperty("countdown",&countdown);
    engine.rootContext()->setContextProperty("mediaService",&media);
    engine.rootContext()->setContextProperty("lyrics",&lyrics);
    engine.rootContext()->setContextProperty("forecast",&weather);
    engine.rootContext()->setContextProperty("presets",&presets);
    engine.rootContext()->setContextProperty("updateService",updateService);
    engine.rootContext()->setContextProperty("desktop",&desktop);
    engine.rootContext()->setContextProperty("testing",smoke && !uiPreview);
    engine.rootContext()->setContextProperty("interaction",interaction);
    engine.load(QUrl("qrc:/qml/Main.qml"));
    if(engine.rootObjects().isEmpty()) return 1;
    if(app.arguments().contains("--updates") || app.arguments().contains("--updates-preview")){
        engine.rootObjects().first()->setProperty("page",6);
        emit desktop.preferences();
    }
    if(preview){
        if(app.arguments().contains("--check")){
            QMetaObject::invokeMethod(updateService,"check");
        }
        QTimer::singleShot(app.arguments().contains("--check") ? 10000 : 1800,&app,[&app]{
            for(auto window:app.allWindows()){
                auto view=qobject_cast<QQuickWindow*>(window);
                if(view && view->objectName()=="settings" && view->grabWindow().save(app.arguments().contains("--check") ? "updates-check.png" : "updates-preview.png")){
                    app.exit(errors ? 2 : 0);
                    return;
                }
            }
            app.exit(1);
        });
        return app.exec();
    }
    if(packagedTest){
        auto window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
        if(!window)return 1;
        QTimer::singleShot(1500,&app,[&app,window]{app.exit(window->isVisible() && !errors ? 0 : 2);});
        return app.exec();
    }
#ifdef TABLETKA_SIGNED_UPDATES
    if(updateService && app.arguments().contains("--update-health")){
        auto window=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
        // An intentionally hidden island has no swap chain frames at startup.
        if(!window->isVisible()) QTimer::singleShot(1000,&app,Update::acknowledgeStartup);
        else QObject::connect(window,&QQuickWindow::frameSwapped,&app,[&app]{
            QTimer::singleShot(1000,&app,Update::acknowledgeStartup);
        },Qt::SingleShotConnection);
    }
#endif
    if(!smoke) devices.watch(qobject_cast<QQuickWindow*>(engine.rootObjects().first()));
    if(!smoke) charging.watch(qobject_cast<QQuickWindow*>(engine.rootObjects().first()));
    for(auto window:app.allWindows()){
        auto view=qobject_cast<QQuickWindow*>(window);
        if(!view || view->objectName()!="settings") continue;
        view->setPersistentGraphics(false);
        view->setPersistentSceneGraph(false);
        QObject::connect(view,&QWindow::visibleChanged,view,[view](bool shown){
            if(!shown) view->releaseResources();
        });
    }
    if(bench){
        app.installEventFilter(&meter);
        auto root=engine.rootObjects().first();
        QWindow *settings=nullptr;
        for(auto w:app.allWindows()){
            if(w->objectName()=="settings") settings=w;
            if(auto view=qobject_cast<QQuickWindow*>(w)){
                auto counter=view->objectName()=="settings" ? &settingsFrames : &renders;
                QObject::connect(view,&QQuickWindow::frameSwapped,&meter,[counter]{++*counter;},Qt::DirectConnection);
            }
        }
        auto timer=new QTimer(&app);
        QObject::connect(timer,&QTimer::timeout,&app,[&,root,settings,i=0]() mutable {
            if(i%2==0){
                switch(i/2){
                case 0:root->setProperty("benchmarkCharacter",false);break;
                case 1:root->setProperty("benchmarkCharacter",true);break;
                case 2:desktop.preferences();break;
                case 3:root->setProperty("page",5);break;
                case 4:settings->close();break;
                case 5:root->setProperty("sampleMask",1);break;
                case 6:root->setProperty("sampleMask",0);desktop.toggle();break;
                default:app.quit();break;
                }
                timer->start(3000);
            }else{
                meter.timers=renders=settingsFrames=reactive.packets=reactive.transforms=reactive.polls=0;
                QFile f(app.applicationDirPath()+"/phase"); f.open(QIODevice::WriteOnly);f.write(QByteArray::number(i/2));
                timer->start(9000);
            }
            if(i%2==0 && i) qInfo("bench %d frames=%d settings=%d timers=%d packets=%d fft=%d polls=%d",i/2-1,int(renders),int(settingsFrames),meter.timers,int(reactive.packets),int(reactive.transforms),int(reactive.polls));
            ++i;
        });
        timer->setTimerType(Qt::PreciseTimer); timer->start(100);
    }
    if(interaction){
        auto island=qobject_cast<QQuickWindow*>(engine.rootObjects().first());
        if(refinement) testRefinement(island,powerService);
        else if(liveBrowser) testBrowser(island,desktop);
        else if(persistTest) return testPersistence(island,temp.path());
        else if(smartTest) testSmart(island);
        else if(calendarTest) testCalendar(island,reminders);
        else if(controlsTest){
            island->setProperty("expanded",true);
            island->setProperty("section",6);
            auto probe=new QTimer(island);
            QObject::connect(probe,&QTimer::timeout,island,[&,island,step=0,level=-1.,sessionLevel=-1.,sessionId=QString()]() mutable{
                auto capture=[&](QString name){
                    island->grabWindow().save(QCoreApplication::applicationDirPath()+"/center-"+name+".png");
                };
                auto record=[](const char *name,NativePanel &panel){
                    auto d=panel.data();
                    qInfo("%s adapter=%d on=%d toggle=%d connected=%d rows=%d profiles=%d paired=%d inputs=%d outputs=%d sessions=%d plans=%d busy=%d scanning=%d error=%s",
                        name,d["adapter"].toBool(),d["on"].toBool(),d["toggle"].toBool(),
                        d.contains("connected")?d["connected"].toInt():!d["name"].toString().isEmpty(),
                        int(d["rows"].toList().size()),d["profiles"].toInt(),d["paired"].toInt(),
                        int(d["inputs"].toList().size()),int(d["outputs"].toList().size()),int(d["sessions"].toList().size()),
                        int(d["plans"].toList().size()),panel.busy(),d["scanning"].toBool(),qPrintable(panel.message()));
                };
                switch(step++){
                case 0:
                    capture("home");
                    if(!clickButton(island,"networksButton"))app.exit(121);
                    break;
                case 1:break;
                case 2:
                    record("WLAN",network);
                    if(!network.data().value("denied").toBool())capture("wifi");
                    qInfo("WlanScan status %d",network.data().value("scanCode",-1).toInt());
                    if(!clickButton(island,"panelBack") || !clickButton(island,"devicesButton"))app.exit(122);
                    break;
                case 3:break;
                case 4:
                    record("Bluetooth",blue);capture("bluetooth");
                    if(!clickButton(island,"panelBack") || !clickButton(island,"mixerButton"))app.exit(123);
                    break;
                case 5:{
                    record("CoreAudio",mixer);capture("mixer");
                    auto output=mixer.data()["output"].toMap();
                    if(!output.isEmpty()){
                        level=output["value"].toDouble();
                        mixer.act("volume",{{"key",output["key"]},{"value",level}});
                    }
                    auto sessions=mixer.data()["sessions"].toList();
                    if(!sessions.isEmpty()){
                        auto first=sessions.first().toMap();
                        sessionId=first["key"].toString();
                        sessionLevel=first["value"].toDouble();
                        mixer.act("volume",{{"key",sessionId},{"value",sessionLevel}});
                    }
                    break;
                }
                case 6:
                    record("MixerReadback",mixer);
                    if(level>=0 && (std::abs(level-mixer.data()["output"].toMap()["value"].toDouble())>.001 || !mixer.message().isEmpty()))return app.exit(125);
                    for(auto session:mixer.data()["sessions"].toList()){
                        auto entry=session.toMap();
                        if(entry["key"]==sessionId){
                            if(std::abs(sessionLevel-entry["value"].toDouble())>.001)return app.exit(126);
                            qInfo("Session volume readback matched");
                        }
                    }
                    island->setProperty("expanded",false);
                    break;
                case 7:
                    app.exit(network.busy() || blue.busy() || mixer.busy() || !network.data().isEmpty() || !blue.data().isEmpty() || !mixer.data().isEmpty()?124:0);
                }
            });
            probe->start(3000);
        }
        else if(audioEdge){
            if(qEnvironmentVariableIsSet("TABLETKA_TEST_PLAYER"))
                reactive.rules(qEnvironmentVariable("TABLETKA_TEST_PLAYER"),{});
            reactive.configure(true,30,2,.65);
            testPlaybackEdges(island);
        }
        else if(edgeTest){
            weather.suspend(false);
            testEdges(island);
        }
        else if(livingTest) testLiving(island);
        else if(updateBannerTest) testUpdateBanner(island,&events);
        else if(dynamicTest) testDynamic(island,&events);
        else if(settingsTest) testSettings(island);
        else testHover(island);
        int code=app.exec();
        return code ? code : errors?2:0;
    }
    QSystemTrayIcon tray(app.windowIcon());
    QMenu menu;
    QObject::connect(&reminders,&Reminders::ringing,&tray,[&](QString text){
        auto root=engine.rootObjects().first();
        if(root->property("quietCalendar").toBool())return;
        if(root->property("privateCalendar").toBool())text="Calendar reminder";
        events.post("reminder",text,4,"calendar");
        QApplication::beep();
        if(tray.isVisible() && (desktop.suspended() || root->property("expanded").toBool()))
            tray.showMessage("TABLETKA Calendar",text);
    });
    QObject::connect(&countdown,&Countdown::finished,&tray,[&]{
        events.post("timer",countdown.pomodoro()?countdown.phase()+" started":"Timer finished",4,"timer");
        QApplication::beep();
        if(tray.isVisible()) tray.showMessage("TABLETKA",countdown.pomodoro()?countdown.phase()+" started":"Timer finished");
    });
    menu.addAction("Settings",&desktop,&Desktop::preferences);
    menu.addAction("Restore island",&desktop,&Desktop::restore);
    menu.addAction("Show / hide",&desktop,&Desktop::toggle);
    menu.addAction("Quit",&app,&QCoreApplication::quit);
    tray.setContextMenu(&menu);
    QObject::connect(&tray,&QSystemTrayIcon::activated,&desktop,[&](auto reason){
        if(reason==QSystemTrayIcon::Trigger) emit desktop.preferences();
    });
    if(uiPreview){
        tray.setToolTip("TABLETKA UI preview");
        auto root=engine.rootObjects().first();
        root->setProperty("title","TABLETKA UI preview");
        root->findChild<QObject*>("preferences")->setProperty("autoExpand",false);
        root->setProperty("expanded",true);
    }
    if((!smoke || uiPreview) && QSystemTrayIcon::isSystemTrayAvailable()) tray.show();
#ifdef TABLETKA_SIGNED_UPDATES
    if(auto updater=qobject_cast<AppUpdater*>(updateService)){
        auto suspendUpdates = [&desktop,updater]{ updater->setSuspended(desktop.suspended()); };
        suspendUpdates();
        QObject::connect(&desktop,&Desktop::changed,updater,suspendUpdates);
        QObject::connect(updater,&AppUpdater::updateAvailable,&events,[&](const QString &version){
            events.post("update", "TABLETKA Update Available    " + version, 3, "bell");
        });
    }
#endif
    if(smoke && !uiPreview){
        auto root=engine.rootObjects().first();
        auto timer=new QTimer(&app);
        QObject::connect(timer,&QTimer::timeout,&app,[root,i=0]() mutable {
            if(i==37){
                for(auto w:QGuiApplication::allWindows()){
                    auto view=qobject_cast<QQuickWindow*>(w);
                    if(!view || view->objectName()!="settings") continue;
                    auto gallery=visibleItem(view->contentItem(),"characterGallery");
                    if(!gallery) errors=true;
                    else QMetaObject::invokeMethod(gallery,"snapshot",Q_ARG(QVariant,QVariant(QCoreApplication::applicationDirPath()+"/gallery.png")));
                }
            }
            if(i>=36 || i==0 || i==6 || i==2 || i==9 || i==16){
                for(auto w:QGuiApplication::allWindows()){
                    auto view=qobject_cast<QQuickWindow*>(w);
                    if(view && view->isVisible()){
                        auto shot=view->grabWindow();
                        if(shot.isNull()) errors=true;
                        else if(view==root && (!nativeCorners(view) || !shot.hasAlphaChannel() ||
                            shot.pixelColor(0,0).alpha() || shot.pixelColor(shot.width()-1,0).alpha() ||
                            shot.pixelColor(0,shot.height()-1).alpha() ||
                            shot.pixelColor(shot.width()-1,shot.height()-1).alpha())){
                            qWarning("Opaque island corner"); errors=true;
                        }
                        else shot.save(QCoreApplication::applicationDirPath()+"/"+view->objectName()+QString::number(i)+".png");
                    }
                }
            }
            if(i>=36 && i<41){
                const int tabs[]={7,2,6,8,3};
                root->setProperty("section",tabs[i-36]);
                if(i==36) root->setProperty("page",3);
                ++i; return;
            }
            if(i==41){ QCoreApplication::exit(errors?2:0); return; }
            root->setProperty("page",i%7);
            root->setProperty("music",i==15);
            root->setProperty("expanded",bool(i%2));
            QMetaObject::invokeMethod(root,"preview",Q_ARG(QVariant,QVariant(i%7)),Q_ARG(QVariant,QVariant(i%5)));
            ++i;
        });
        timer->start(110);
    }
    return app.exec();
}
