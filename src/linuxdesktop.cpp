#include "linuxdesktop.h"

#include <KGlobalAccel>
#include <QAction>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QIcon>
#include <QGuiApplication>
#include <QMenu>
#include <QProcess>

namespace
{
const QString service = QStringLiteral("org.tabletka.Desktop");
const QString path = QStringLiteral("/Desktop");
}

LinuxDesktop::LinuxDesktop(QObject *parent) : QObject(parent) {}

LinuxDesktop::~LinuxDesktop()
{
    m_tray.hide();
    m_tray.setContextMenu(nullptr);
    delete m_menu;
    if (m_restarting) {
        QDBusConnection::sessionBus().unregisterService(service);
        QProcess::startDetached(QCoreApplication::applicationFilePath(), {});
    }
}

bool LinuxDesktop::acquire()
{
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return true;
    return bus.registerObject(path, this, QDBusConnection::ExportScriptableSlots) && bus.registerService(service);
}

bool LinuxDesktop::forward(const QString &action)
{
    auto message = QDBusMessage::createMethodCall(service, path, service, QStringLiteral("activate"));
    message << action;
    return QDBusConnection::sessionBus().call(message, QDBus::Block, 3000).type() == QDBusMessage::ReplyMessage;
}

void LinuxDesktop::setup()
{
    auto bus = QDBusConnection::sessionBus();
    const QString locker = QStringLiteral("org.freedesktop.ScreenSaver");
    const QString lockerPath = QStringLiteral("/ScreenSaver");
    bus.connect(locker, lockerPath, locker, QStringLiteral("ActiveChanged"), this, SLOT(setLocked(bool)));
    auto *query = new QDBusPendingCallWatcher(bus.asyncCall(QDBusMessage::createMethodCall(
        locker, lockerPath, locker, QStringLiteral("GetActive"))), this);
    connect(query, &QDBusPendingCallWatcher::finished, this, [this, query] {
        const QDBusPendingReply<bool> reply = *query;
        if (reply.isValid())
            setLocked(reply.value());
        query->deleteLater();
    });

    m_menu = new QMenu;
    const auto item = [this](const QString &label, const QString &command) {
        m_menu->addAction(label, this, [this, command] { activate(command); });
    };
    item(tr("Launch TABLETKA"), QStringLiteral("launch"));
    item(tr("Open Settings"), QStringLiteral("settings"));
    item(tr("Toggle Visibility"), QStringLiteral("toggle"));
    item(tr("Toggle Interaction"), QStringLiteral("interaction"));
    item(tr("Toggle Mini Mode"), QStringLiteral("mini"));
    item(tr("Restart TABLETKA"), QStringLiteral("restart"));
    item(tr("Quit TABLETKA"), QStringLiteral("quit"));
    m_tray.setIcon(QIcon(QStringLiteral(":/data/tabletka.svg")));
    m_tray.setToolTip(QStringLiteral("TABLETKA"));
    m_tray.setContextMenu(m_menu);
    connect(&m_tray, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason) {
        if (reason == QSystemTrayIcon::Trigger)
            activate(QStringLiteral("toggle"));
    });
    m_tray.show();

    struct Shortcut { const char *command; const char *label; Qt::Key key; };
    const Shortcut shortcuts[] = {
        {"search", QT_TR_NOOP("Open TABLETKA Search"), Qt::Key_Space},
        {"toggle", QT_TR_NOOP("Toggle TABLETKA visibility"), Qt::Key_T},
        {"settings", QT_TR_NOOP("Open TABLETKA settings"), Qt::Key_S},
        {"mini", QT_TR_NOOP("Toggle TABLETKA mini mode"), Qt::Key_M},
        {"interaction", QT_TR_NOOP("Toggle TABLETKA interaction"), Qt::Key_I},
        {"restore", QT_TR_NOOP("Restore TABLETKA preferred position"), Qt::Key_R}
    };
    auto *accel = KGlobalAccel::self();
    for (const auto &shortcut : shortcuts) {
        auto *action = new QAction(tr(shortcut.label), this);
        action->setObjectName(QStringLiteral("smart-") + QLatin1String(shortcut.command));
        const QKeySequence proposed(Qt::META | Qt::ALT | shortcut.key);
        const QKeySequence fallback(Qt::META | Qt::ALT | Qt::SHIFT | shortcut.key);
        const QList keys{KGlobalAccel::isGlobalShortcutAvailable(proposed) ? proposed : fallback};
        accel->setDefaultShortcut(action, keys);
        accel->setShortcut(action, keys, KGlobalAccel::Autoloading);
        m_shortcuts.append(action);
        connect(action, &QAction::triggered, this, [this, command = QString::fromLatin1(shortcut.command)] {
            activate(command);
        });
    }
    connect(accel, &KGlobalAccel::globalShortcutChanged, this, [this](QAction *action) {
        if (m_shortcuts.contains(action))
            Q_EMIT shortcutStatusChanged();
    });
}

QString LinuxDesktop::shortcutStatus() const
{
    QStringList lines{tr("Change shortcuts in System Settings → Shortcuts → TABLETKA.")};
    for (auto *action : m_shortcuts) {
        const auto assigned = KGlobalAccel::self()->shortcut(action);
        QStringList keys;
        for (const auto &key : assigned) {
            if (!key.isEmpty())
                keys.append(key.toString(QKeySequence::NativeText));
        }
        lines.append(action->text() + QStringLiteral(" — ")
                     + (keys.isEmpty() ? tr("Unassigned") : keys.join(QStringLiteral(", "))));
    }
    return lines.join(QLatin1Char('\n'));
}

QString LinuxDesktop::searchShortcut() const
{
    for (auto *action : m_shortcuts) {
        if (action->objectName() == QLatin1String("smart-search")) {
            for (const auto &key : KGlobalAccel::self()->shortcut(action)) {
                if (!key.isEmpty())
                    return key.toString(QKeySequence::NativeText);
            }
        }
    }
    return tr("Unassigned");
}

void LinuxDesktop::notifyUpdate(const QString &version)
{
    m_tray.showMessage(tr("TABLETKA update available"), tr("Version %1 is available in Settings → Updates.").arg(version));
}

void LinuxDesktop::activate(const QString &action)
{
    if (action == QLatin1String("quit") || action == QLatin1String("restart")) {
        m_restarting = action == QLatin1String("restart");
        QCoreApplication::quit();
    } else {
        Q_EMIT command(action);
    }
}

void LinuxDesktop::setLocked(bool locked)
{
    if (locked == m_locked)
        return;
    m_locked = locked;
    Q_EMIT lockedChanged();
}

bool LinuxDesktop::wayland() const
{
    return QGuiApplication::platformName().startsWith(QLatin1String("wayland"));
}
