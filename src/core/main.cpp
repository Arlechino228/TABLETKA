#include <LayerShellQt/Window>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QQmlContext>
#include <QTimer>
#include <QIcon>
#include <cstdio>
#include "linuxdesktop.h"
#include "appconfig.h"
#include "searchbackend.h"
#include "appupdater.h"
#include "linuxupdate.h"
#include "updateproduct.h"

int main(int argc, char *argv[])
{
    if (argc == 2 && QByteArray(argv[1]) == "--version") {
        std::puts(TABLETKA_VERSION);
        return 0;
    }
    // The desktop control style used by the panel needs QtWidgets.
    QApplication app(argc, argv);
    if (QIcon::fallbackThemeName().isEmpty())
        QIcon::setFallbackThemeName(QStringLiteral("breeze"));
    // KGlobalAccel files the shortcut under this app in System Settings → Shortcuts.
    app.setDesktopFileName(QStringLiteral("dynamic-island"));
    app.setApplicationDisplayName(QStringLiteral("TABLETKA"));
    app.setApplicationVersion(QStringLiteral(TABLETKA_VERSION));
    QStringList startupArgs = app.arguments();
    startupArgs[0] = QCoreApplication::applicationFilePath();
    if (LinuxUpdate::recoverBeforeStartup(startupArgs))
        return 0;

    // Leave the desktop service running if its surface is temporarily hidden.
    app.setQuitOnLastWindowClosed(false);

    app.setWindowIcon(QIcon(QStringLiteral(":/data/tabletka.svg")));
    const QStringList commands{QStringLiteral("launch"), QStringLiteral("settings"), QStringLiteral("toggle"),
                               QStringLiteral("restart"), QStringLiteral("quit"), QStringLiteral("search")};
    QString command = QStringLiteral("launch");
    for (const auto &candidate : commands) {
        if (app.arguments().contains(QStringLiteral("--") + candidate))
            command = candidate;
    }
    LinuxDesktop desktop;
    if (!desktop.acquire())
        return LinuxDesktop::forward(command) ? 0 : 1;
    if (command == QLatin1String("quit"))
        return 0;
    desktop.setup();

    AppUpdater updater(nullptr, QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY)),
                       LinuxUpdate::target(QCoreApplication::applicationFilePath()));
    QObject::connect(&updater, &AppUpdater::restartRequested, &desktop, [&desktop] {
        desktop.activate(QStringLiteral("restart"));
    });
    QObject::connect(&updater, &AppUpdater::updateAvailable, &desktop, &LinuxDesktop::notifyUpdate);
    SearchBackend search(AppConfig::defaultPath());
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("tabletkaSearch"), &search);
    engine.rootContext()->setContextProperty(QStringLiteral("tabletkaUpdater"), &updater);
    engine.rootContext()->setContextProperty(QStringLiteral("linuxDesktop"), &desktop);
    engine.loadFromModule("Island", "Main");
    if (engine.rootObjects().isEmpty())
        return 1;

    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (!window)
        return 1;
    auto *layer = LayerShellQt::Window::get(window);
    // KWin maps unknown scopes to a normal window, which Show Desktop hides.
    layer->setCloseOnDismissed(false);
    layer->setScope(QStringLiteral("dock"));
    layer->setLayer(LayerShellQt::Window::LayerTop);
    layer->setAnchors(LayerShellQt::Window::AnchorTop);
    // -1 ignores other docks' reserved space, so a top panel doesn't push the island below it.
    layer->setExclusiveZone(-1);
    layer->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    layer->setMargins({0, 0, 0, 0});
    window->setProperty("configured", true);
    if (command != QLatin1String("launch") && command != QLatin1String("restart"))
        desktop.activate(command);

    if (startupArgs.contains(QStringLiteral("--trace"))) {
        QTimer::singleShot(700, window, [window] {
            auto *settings = window->findChild<QObject *>(QStringLiteral("integratedSettings"));
            std::fprintf(stderr, "TABLETKA window visible=%d settings-active=%d settings-loaded=%d\n",
                         window->isVisible(), settings && settings->property("active").toBool(),
                         settings && settings->property("item").value<QObject *>() != nullptr);
        });
    }

    QTimer::singleShot(1000, &app, [startupArgs] { LinuxUpdate::acknowledgeStartup(startupArgs); });
    return app.exec();
}
