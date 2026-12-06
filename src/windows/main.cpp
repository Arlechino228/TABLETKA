#include "audio.h"
#include "desktopservices.h"
#include "systemservices.h"
#include "updateproduct.h"
#include "updateverification.h"

#include <KIconTheme>
#include <QAbstractNativeEventFilter>
#include <QApplication>
#include <QEvent>
#include <QIcon>
#include <QMenu>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QScreen>
#include <QSystemTrayIcon>
#include <QTimer>
#include <windows.h>
#include <roapi.h>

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

class PowerEvents : public QAbstractNativeEventFilter
{
public:
    PowerEvents(SystemStatus *system, PowerActions *power) : m_system(system), m_power(power) {}
    bool nativeEventFilter(const QByteArray &type, void *message, qintptr *) override
    {
        if (type == "windows_generic_MSG" && static_cast<MSG *>(message)->message == WM_POWERBROADCAST) {
            m_system->refreshBattery();
            m_power->refreshProfiles();
        }
        return false;
    }

private:
    SystemStatus *m_system;
    PowerActions *m_power;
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
    app.setApplicationName(QStringLiteral("TABLETKA"));
    app.setApplicationDisplayName(QStringLiteral("TABLETKA"));
    app.setApplicationVersion(QStringLiteral(TABLETKA_VERSION));
    app.setWindowIcon(QIcon(QStringLiteral(":/tabletka.ico")));

    QQmlApplicationEngine engine;
    engine.loadFromModule("Island", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;

    auto *system = engine.singletonInstance<SystemStatus *>("Island", "SystemStatus");
    auto *power = engine.singletonInstance<PowerActions *>("Island", "PowerActions");
    if (!system || !power)
        return 1;
    window->setTitle(app.applicationDisplayName());
    if (app.arguments().contains(QStringLiteral("--smoke-test"))) {
        QObject::connect(window, &QQuickWindow::frameSwapped, &app, [&app] {
            QTimer::singleShot(1000, &app, &QCoreApplication::quit);
        }, Qt::SingleShotConnection);
        QTimer::singleShot(10000, &app, [] { QCoreApplication::exit(2); });
    }
    window->setFlag(Qt::WindowStaysOnTopHint);
    WindowEvents windowEvents;
    window->installEventFilter(&windowEvents);
    system->setAudio(engine.singletonInstance<WindowsAudio *>("Island", "WindowsAudio"));
    PowerEvents powerEvents(system, power);
    app.installNativeEventFilter(&powerEvents);
    system->refreshBattery();
    power->refreshProfiles();

    QPointer<QScreen> selected;
    const auto place = [&] {
        auto *screen = selected ? selected.data() : app.primaryScreen();
        if (!screen)
            return;
        if (window->screen() != screen)
            window->setScreen(screen);
        const QRect area = screen->availableGeometry();
        const int x = area.x() + (area.width() - window->width()) / 2;
        window->setPosition(x, area.y());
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
    });
    place();
    const auto hwnd = reinterpret_cast<HWND>(window->winId());
    const bool trayAvailable = QSystemTrayIcon::isSystemTrayAvailable();
    const auto flags = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, flags | WS_EX_NOACTIVATE | (trayAvailable ? WS_EX_TOOLWINDOW : 0));
    const auto acNotifications = RegisterPowerSettingNotification(hwnd, &GUID_ACDC_POWER_SOURCE, DEVICE_NOTIFY_WINDOW_HANDLE);
    const auto batteryNotifications = RegisterPowerSettingNotification(hwnd, &GUID_BATTERY_PERCENTAGE_REMAINING, DEVICE_NOTIFY_WINDOW_HANDLE);
    QMetaObject::invokeMethod(window, "updateInputRegion", Qt::DirectConnection);
    QObject::connect(window, &QQuickWindow::frameSwapped, &app, [&app] {
        QTimer::singleShot(1000, &app, Update::acknowledgeStartup);
    }, Qt::SingleShotConnection);
    window->show();

    QSystemTrayIcon tray(app.windowIcon());
    QMenu menu;
    if (trayAvailable) {
        app.setQuitOnLastWindowClosed(false);
        tray.setToolTip(QStringLiteral("TABLETKA"));
        const auto toggle = [window] {
            const bool show = !window->isVisible();
            window->setVisible(show);
            if (show)
                QMetaObject::invokeMethod(window, "updateInputRegion", Qt::QueuedConnection);
        };
        auto *visibility = menu.addAction(QObject::tr("Hide TABLETKA"), window, toggle);
        auto *monitors = menu.addMenu(QObject::tr("Monitor"));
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
    app.removeNativeEventFilter(&powerEvents);
    return result;
}
