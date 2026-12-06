#include "systemservices.h"

#include <QAbstractNativeEventFilter>
#include <QApplication>
#include <QMenu>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QScreen>
#include <QStyle>
#include <QSystemTrayIcon>
#include <QTimer>
#include <windows.h>

namespace {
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
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("TABLETKA"));
    app.setApplicationDisplayName(QStringLiteral("TABLETKA"));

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
    place();
    window->show();

    // Change the native Z-order without recreating the Qt surface and losing its input region.
    SetWindowPos(reinterpret_cast<HWND>(window->winId()), HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);

    QSystemTrayIcon tray(app.style()->standardIcon(QStyle::SP_ComputerIcon));
    QMenu menu;
    if (QSystemTrayIcon::isSystemTrayAvailable()) {
        app.setQuitOnLastWindowClosed(false);
        tray.setToolTip(QStringLiteral("TABLETKA"));
        const auto toggle = [window] {
            const bool show = !window->isVisible();
            window->setProperty("platformHidden", !show);
            window->setVisible(show);
            if (show) {
                SetWindowPos(reinterpret_cast<HWND>(window->winId()), HWND_TOPMOST, 0, 0, 0, 0,
                             SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            }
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
    }

    const int result = app.exec();
    app.removeNativeEventFilter(&powerEvents);
    return result;
}
