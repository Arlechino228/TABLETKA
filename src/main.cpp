#include <LayerShellQt/Window>
#include <QApplication>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QQmlContext>
#include "linuxdesktop.h"
#include "appconfig.h"
#include "searchbackend.h"

int main(int argc, char *argv[])
{
    // The desktop control style used by the panel needs QtWidgets.
    QApplication app(argc, argv);
    // KGlobalAccel files the shortcut under this app in System Settings → Shortcuts.
    app.setDesktopFileName(QStringLiteral("dynamic-island"));
    app.setApplicationDisplayName(QStringLiteral("TABLETKA"));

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

    SearchBackend search(AppConfig::defaultPath());
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("tabletkaSearch"), &search);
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

    return app.exec();
}
