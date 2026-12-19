#include "fullscreenwatcher.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonArray>
#include <QDBusServiceWatcher>
#include <QStandardPaths>

static bool isDesktopBrowser(QString app)
{
    if (app.isEmpty() || app.contains('/') || app.contains('\\') || app.size() > 255)
        return false;
    if (!app.endsWith(QLatin1String(".desktop")))
        app += QStringLiteral(".desktop");
    const auto path = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, app);
    if (path.isEmpty())
        return false;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return false;
    bool entry = false;
    for (const auto &raw : file.read(65536).split('\n')) {
        const auto line = raw.trimmed();
        if (line.startsWith('['))
            entry = line == "[Desktop Entry]";
        if (entry && line.startsWith("Categories="))
            return line.mid(11).split(';').contains("WebBrowser");
    }
    return false;
}

namespace
{
const QString kService = QStringLiteral("io.github.alnyz.DynamicIsland");
const QString kPath = QStringLiteral("/FullScreen");
const QString kScriptName = QStringLiteral("dynamic-island-fullscreen");

QDBusMessage scripting(const QString &method)
{
    return QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting"), QStringLiteral("org.kde.kwin.Scripting"), method);
}
}

FullScreenWatcher::FullScreenWatcher(QObject *parent)
    : QObject(parent)
{
    auto *watcher = new QDBusServiceWatcher(QStringLiteral("org.kde.KWin"), QDBusConnection::sessionBus(),
                                            QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] {
        unloadScript();
        if (m_enabled)
            loadScript();
    });
}

FullScreenWatcher::~FullScreenWatcher()
{
    unloadScript();
}

void FullScreenWatcher::setEnabled(bool on)
{
    if (on == m_enabled)
        return;
    m_enabled = on;
    if (on)
        loadScript();
    else
        unloadScript();
    Q_EMIT enabledChanged();
}

void FullScreenWatcher::setScreenName(const QString &name)
{
    if (name == m_screen)
        return;
    m_screen = name;
    Q_EMIT screenNameChanged();
    update();
}

void FullScreenWatcher::reportActivated(const QString &output, bool fullScreen, const QString &resourceClass)
{
    if (resourceClass.isEmpty() || resourceClass == QLatin1String("dynamic-island"))
        return;
    m_output = output;
    m_fullScreen = fullScreen;
    update();
    Q_EMIT switched();
}

void FullScreenWatcher::reportFullScreen(const QString &output, bool fullScreen)
{
    m_output = output;
    m_fullScreen = fullScreen;
    update();
}

void FullScreenWatcher::reportRunningApps(const QString &json)
{
    QStringList apps;
    for (const auto &entry : QJsonDocument::fromJson(json.toUtf8()).array())
        apps.append(entry.toString());
    if (apps == m_runningApps)
        return;
    m_runningApps = apps;
    Q_EMIT runningAppsChanged();
}

void FullScreenWatcher::reportForeground(const QString &json)
{
    auto state = QJsonDocument::fromJson(json.toUtf8()).toVariant().toMap();
    if (!state.isEmpty()) {
        const auto app = state.value(QStringLiteral("app")).toString();
        const auto key = QStringLiteral("desktopBrowser");
        state.insert(key, m_foreground.contains(key) && app == m_foreground.value(QStringLiteral("app")).toString()
                     ? m_foreground.value(key).toBool() : isDesktopBrowser(app));
    }
    if (state.isEmpty() || state == m_foreground)
        return;
    m_foreground = state;
    Q_EMIT foregroundChanged();
}

void FullScreenWatcher::setTrackCursor(bool on)
{
    if (m_trackCursor == on)
        return;
    m_trackCursor = on;
    Q_EMIT trackCursorChanged();
}

bool FullScreenWatcher::reportCursor(const QString &x, const QString &y)
{
    if (!m_trackCursor)
        return false;
    bool validX = false;
    bool validY = false;
    const int cursorX = x.toInt(&validX);
    const int cursorY = y.toInt(&validY);
    const QPoint position(cursorX, cursorY);
    if (validX && validY && (!m_cursorAvailable || m_cursor != position)) {
        m_cursor = position;
        m_cursorAvailable = true;
        Q_EMIT cursorChanged();
    }
    return true;
}

void FullScreenWatcher::update()
{
    const bool on = m_fullScreen && (m_screen.isEmpty() || m_output == m_screen);
    if (on == m_active)
        return;
    m_active = on;
    Q_EMIT activeChanged();
}

void FullScreenWatcher::loadScript()
{
    auto bus = QDBusConnection::sessionBus();
    // Another running island owns the name; its script must stay loaded.
    if (!bus.registerService(kService)) {
        qWarning("FullScreenWatcher: could not take %s on the session bus", qPrintable(kService));
        return;
    }
    if (!bus.registerObject(kPath, this, QDBusConnection::ExportScriptableSlots)) {
        bus.unregisterService(kService);
        return;
    }
    m_loaded = true;
    // KWin loads scripts from a file, so the bundled one is copied out first.
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
    QDir().mkpath(dir);
    const QString path = dir + QStringLiteral("/fullscreen.js");
    QFile::remove(path);
    if (!QFile::copy(QStringLiteral(":/data/kwin/fullscreen.js"), path)) {
        qWarning("FullScreenWatcher: could not write %s", qPrintable(path));
        return;
    }
    // A script left over from a crash would still call the old instance.
    bus.call(scripting(QStringLiteral("unloadScript")) << kScriptName);
    const QDBusReply<int> id = bus.call(scripting(QStringLiteral("loadScript")) << path << kScriptName);
    if (!id.isValid() || id.value() < 0) {
        qWarning("FullScreenWatcher: KWin did not load the script");
        return;
    }
    bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/Scripting/Script") + QString::number(id.value()),
                                            QStringLiteral("org.kde.kwin.Script"), QStringLiteral("run")));
}

void FullScreenWatcher::unloadScript()
{
    if (!m_loaded)
        return;
    m_loaded = false;
    auto bus = QDBusConnection::sessionBus();
    bus.call(scripting(QStringLiteral("unloadScript")) << kScriptName);
    bus.unregisterObject(kPath);
    bus.unregisterService(kService);
    m_foreground.clear();
    m_output.clear();
    m_fullScreen = false;
    update();
    Q_EMIT foregroundChanged();
}
