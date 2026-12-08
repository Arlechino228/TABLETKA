#include "audio.h"
#include "desktopservices.h"
#include "instancebroker.h"
#include "searchbackend.h"
#include "appconfig.h"
#include "systemservices.h"
#include "updateproduct.h"
#include "updateverification.h"
#include "windowshardwarecontrol.h"
#include "windowsupdatetarget.h"
#include <QQmlContext>
#include <QProcess>

#include <KIconTheme>
#include <QAbstractNativeEventFilter>
#include <QApplication>
#include <QCryptographicHash>
#include <QEvent>
#include <QIcon>
#include <QMenu>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QScreen>
#include <QSystemTrayIcon>
#include <QTimer>
#include <QVariant>
#include <windows.h>
#include <roapi.h>
#include <wtsapi32.h>

namespace {
class Apartment
{
public:
    Apartment() : initialized(SUCCEEDED(RoInitialize(RO_INIT_SINGLETHREADED))) {}
    ~Apartment() { if (initialized) RoUninitialize(); }
    const bool initialized;
};

class WindowEvents : public QObject
{
public:
    using QObject::QObject;

    bool eventFilter(QObject *window, QEvent *event) override
    {
        if (event->type() == QEvent::DevicePixelRatioChange)
            QMetaObject::invokeMethod(window, "updateInputRegion", Qt::QueuedConnection);
        return false;
    }
};

QString currentPowerSource()
{
    SYSTEM_POWER_STATUS status{};
    if (!GetSystemPowerStatus(&status) || status.ACLineStatus > 1)
        return {};
    return status.ACLineStatus == 1 ? QStringLiteral("ac") : QStringLiteral("dc");
}

class PowerEvents : public QAbstractNativeEventFilter
{
public:
    PowerEvents(SystemStatus *system, PowerActions *power, HardwareControl *hardware)
        : m_system(system), m_power(power), m_hardware(hardware) {}
    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *) override
    {
        const auto *event = static_cast<MSG *>(message);
        if (type == "windows_generic_MSG" && event->message == WM_POWERBROADCAST) {
            m_system->refreshBattery();
            m_power->refreshProfiles();
            if (event->wParam == PBT_APMSUSPEND)
                m_hardware->suspend(true);
            else if (event->wParam == PBT_APMRESUMEAUTOMATIC) {
                m_hardware->suspend(false);
                m_hardware->powerSourceChanged(currentPowerSource());
            } else if (event->wParam == PBT_POWERSETTINGCHANGE) {
                const auto *setting = reinterpret_cast<const POWERBROADCAST_SETTING *>(event->lParam);
                if (setting && IsEqualGUID(setting->PowerSetting, GUID_ACDC_POWER_SOURCE))
                    m_hardware->powerSourceChanged(currentPowerSource());
            }
        }
        if (type == "windows_generic_MSG" && event->message == WM_WTSSESSION_CHANGE && window) {
            if (event->wParam == WTS_SESSION_LOCK || event->wParam == WTS_SESSION_UNLOCK)
                window->setProperty("sessionLocked", event->wParam == WTS_SESSION_LOCK);
        }
        if (type == "windows_dispatcher_MSG" && event->message == WM_HOTKEY && event->wParam == 1 && window) {
            QMetaObject::invokeMethod(window, "desktopCommand", Q_ARG(QVariant, QStringLiteral("search")));
            return true;
        }
        return false;
    }
    QQuickWindow *window = nullptr;

private:
    SystemStatus *m_system;
    PowerActions *m_power;
    HardwareControl *m_hardware;
};
}

int main(int argc, char *argv[])
{
    const Apartment apartment;
    KIconTheme::initTheme();
    // TABLETKA supplies its own backgrounds and content items for Quick Controls.
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QApplication app(argc, argv);
    if (!apartment.initialized)
        return 1;
    const bool development = app.arguments().contains(QStringLiteral("--development"));
    QStringList restartArguments;
    if (development) {
        const auto buildId = QCryptographicHash::hash(app.applicationDirPath().toCaseFolded().toUtf8(),
                                                       QCryptographicHash::Sha256).toHex().left(12);
        app.setApplicationName(QStringLiteral("TABLETKA-dev-%1").arg(QString::fromLatin1(buildId)));
        restartArguments.append(QStringLiteral("--development"));
    } else {
        app.setApplicationName(QStringLiteral("TABLETKA"));
    }
    if (app.arguments().contains(QStringLiteral("--hardware-read-only")))
        restartArguments.append(QStringLiteral("--hardware-read-only"));
    app.setApplicationDisplayName(development ? QStringLiteral("TABLETKA (Development)") : QStringLiteral("TABLETKA"));
    app.setApplicationVersion(QStringLiteral(TABLETKA_VERSION));
    app.setWindowIcon(QIcon(QStringLiteral(":/tabletka.ico")));

    const bool smoke = app.arguments().contains(QStringLiteral("--smoke-test"));
    QString requested = QStringLiteral("launch");
    const QStringList commands{"search", "settings", "smart", "toggle", "restart", "quit"};
    for (const auto &command : commands) {
        if (app.arguments().contains(QStringLiteral("--") + command))
            requested = command;
    }
    auto broker = std::make_unique<InstanceBroker>();
    if (!smoke) {
        const auto result = broker->start(requested);
        if (result != InstanceBroker::Primary)
            return result == InstanceBroker::Forwarded ? 0 : 1;
        if (requested == QStringLiteral("quit"))
            return 0;
    }
    bool restart = false;
    SearchBackend search(AppConfig::defaultPath());
    AppUpdater updater(nullptr, QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY)), windowsUpdateTarget());
    QObject::connect(&updater, &AppUpdater::restartRequested, &app, [&] {
        restart = true;
        app.quit();
    });
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("tabletkaUpdater"), &updater);
    engine.rootContext()->setContextProperty(QStringLiteral("tabletkaSearch"), &search);
    engine.loadFromModule("Island", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;

    auto *system = engine.singletonInstance<SystemStatus *>("Island", "SystemStatus");
    auto *power = engine.singletonInstance<PowerActions *>("Island", "PowerActions");
    auto *hardware = engine.singletonInstance<HardwareControl *>("Island", "HardwareControl");
    if (!system || !power || !hardware)
        return 1;
    window->setTitle(app.applicationDisplayName());
    if (smoke) {
        QObject::connect(window, &QQuickWindow::frameSwapped, &app, [&app] {
            QTimer::singleShot(1000, &app, &QCoreApplication::quit);
        }, Qt::SingleShotConnection);
        QTimer::singleShot(10000, &app, [] { QCoreApplication::exit(2); });
    }
    window->setFlag(Qt::WindowStaysOnTopHint);
    WindowEvents windowEvents;
    window->installEventFilter(&windowEvents);
    system->setAudio(engine.singletonInstance<WindowsAudio *>("Island", "WindowsAudio"));
    PowerEvents powerEvents(system, power, hardware);
    powerEvents.window = window;
    app.installNativeEventFilter(&powerEvents);
    const bool hotkey = !smoke && RegisterHotKey(nullptr, 1, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, VK_SPACE);
    window->setProperty("nativeShortcutStatus", hotkey ? QObject::tr("Ctrl+Alt+Space")
                                                       : QObject::tr("Search shortcut unavailable"));
    system->refreshBattery();
    power->refreshProfiles();
    if (!smoke)
        hardware->powerSourceChanged(currentPowerSource(), true);

    QPointer<QScreen> selected;
    const auto place = [&] {
        auto *screen = selected ? selected.data() : app.primaryScreen();
        if (!screen)
            return;
        if (window->screen() != screen)
            window->setScreen(screen);
        const QRect area = screen->availableGeometry();
        const int x = area.x() + (area.width() - window->width()) / 2;
        window->setPosition(x, screen->geometry().y());
        window->setProperty("nativeWorkArea", area);
    };
    const auto schedulePlacement = [&] { QTimer::singleShot(0, window, place); };
    const auto watchScreen = [&](QScreen *screen) {
        QObject::connect(screen, &QScreen::availableGeometryChanged, window, schedulePlacement);
        QObject::connect(screen, &QScreen::logicalDotsPerInchChanged, window, schedulePlacement);
    };

    for (auto *screen : app.screens())
        watchScreen(screen);
    QObject::connect(&app, &QGuiApplication::screenAdded, window, watchScreen);
    QObject::connect(&app, &QGuiApplication::screenRemoved, window, schedulePlacement);
    QObject::connect(&app, &QGuiApplication::primaryScreenChanged, window, schedulePlacement);
    QObject::connect(window, &QWindow::widthChanged, window, schedulePlacement);
    QObject::connect(window, &QWindow::screenChanged, window, [window] {
        QMetaObject::invokeMethod(window, "updateInputRegion", Qt::QueuedConnection);
        QMetaObject::invokeMethod(window, "updateReservation", Qt::QueuedConnection);
    });
    place();
    const auto hwnd = reinterpret_cast<HWND>(window->winId());
    const bool trayAvailable = QSystemTrayIcon::isSystemTrayAvailable();
    const auto flags = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, flags | WS_EX_NOACTIVATE | (trayAvailable ? WS_EX_TOOLWINDOW : 0));
    const auto acNotifications = RegisterPowerSettingNotification(hwnd, &GUID_ACDC_POWER_SOURCE, DEVICE_NOTIFY_WINDOW_HANDLE);
    const auto batteryNotifications = RegisterPowerSettingNotification(hwnd, &GUID_BATTERY_PERCENTAGE_REMAINING, DEVICE_NOTIFY_WINDOW_HANDLE);
    const bool sessionNotifications = WTSRegisterSessionNotification(hwnd, NOTIFY_FOR_THIS_SESSION);
    QMetaObject::invokeMethod(window, "updateInputRegion", Qt::DirectConnection);
    QObject::connect(window, &QQuickWindow::frameSwapped, &app, [&app] {
        QTimer::singleShot(1000, &app, Update::acknowledgeStartup);
    }, Qt::SingleShotConnection);
    window->setProperty("startupProbe", smoke);
    window->setProperty("configured", true);
    const auto dispatch = [&](const QString &command) {
        if (command == QStringLiteral("quit"))
            app.quit();
        else if (command == QStringLiteral("restart"))
            updater.restart();
        else
            QMetaObject::invokeMethod(window, "desktopCommand", Q_ARG(QVariant, command));
    };
    QObject::connect(broker.get(), &InstanceBroker::commandReceived, &app, dispatch);
    if (requested != QStringLiteral("launch"))
        QTimer::singleShot(0, &app, [&, requested] { dispatch(requested); });

    QSystemTrayIcon tray(app.windowIcon());
    QMenu menu;
    if (trayAvailable) {
        app.setQuitOnLastWindowClosed(false);
        tray.setToolTip(app.applicationDisplayName());
        const auto toggle = [window, dispatch] {
            if (window->isVisible())
                window->setProperty("trayShown", false);
            else
                dispatch(QStringLiteral("launch"));
        };
        auto *visibility = menu.addAction(QObject::tr("Hide TABLETKA"), window, toggle);
        auto *monitors = menu.addMenu(QObject::tr("Monitor"));
        menu.addAction(QObject::tr("Search"), window, [dispatch] { dispatch(QStringLiteral("search")); });
        menu.addAction(QObject::tr("Settings"), window, [dispatch] { dispatch(QStringLiteral("settings")); });
        menu.addAction(QObject::tr("Restart"), window, [dispatch] { dispatch(QStringLiteral("restart")); });
        menu.addSeparator();
        menu.addAction(QObject::tr("Quit"), &app, &QApplication::quit);
        QObject::connect(&menu, &QMenu::aboutToShow, window, [&] {
            visibility->setText(window->isVisible() ? QObject::tr("Hide TABLETKA") : QObject::tr("Show TABLETKA"));
            monitors->clear();
            auto *primary = monitors->addAction(QObject::tr("Follow primary monitor"), window, [&] {
                selected.clear();
                schedulePlacement();
            });
            primary->setCheckable(true);
            primary->setChecked(!selected);
            for (auto *screen : app.screens()) {
                auto *action = monitors->addAction(screen->name(), window, [&, screen = QPointer<QScreen>(screen)] {
                    selected = screen;
                    schedulePlacement();
                });
                action->setCheckable(true);
                action->setChecked(selected == screen);
            }
        });
        QObject::connect(&tray, &QSystemTrayIcon::activated, window, [toggle](QSystemTrayIcon::ActivationReason reason) {
            if (reason == QSystemTrayIcon::Trigger)
                toggle();
        });
        tray.setContextMenu(&menu);
        tray.show();
        if (auto *notifier = engine.singletonInstance<Notifier *>("Island", "Notifier"))
            notifier->setTray(&tray);
    }

    const int result = app.exec();
    if (acNotifications)
        UnregisterPowerSettingNotification(acNotifications);
    if (batteryNotifications)
        UnregisterPowerSettingNotification(batteryNotifications);
    if (sessionNotifications)
        WTSUnRegisterSessionNotification(hwnd);
    app.removeNativeEventFilter(&powerEvents);
    if (hotkey)
        UnregisterHotKey(nullptr, 1);
    broker.reset();
    if (restart && !QProcess::startDetached(app.applicationFilePath(), restartArguments, app.applicationDirPath()))
        return 1;
    return result;
}
