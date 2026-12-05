#include "poweractions.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QXmlStreamReader>
#include <functional>

namespace {
constexpr auto login = "org.freedesktop.login1";
constexpr auto manager = "org.freedesktop.login1.Manager";
constexpr auto properties = "org.freedesktop.DBus.Properties";
constexpr auto screensaver = "org.freedesktop.ScreenSaver";
constexpr auto shutdown = "org.kde.Shutdown";

struct Action {
    const char *id;
    const char *method;
    bool confirm;
};
constexpr Action actions[] = {
    {"shutdown", "PowerOff", true}, {"restart", "Reboot", true},
    {"sleep", "Suspend", false}, {"hibernate", "Hibernate", true},
    {"lock", "Lock", false}, {"logout", "logout", true},
};

struct Provider {
    const char *name;
    const char *path;
};
constexpr Provider providers[] = {
    {"org.freedesktop.UPower.PowerProfiles", "/org/freedesktop/UPower/PowerProfiles"},
    {"net.hadess.PowerProfiles", "/net/hadess/PowerProfiles"},
};

QDBusMessage request(const QString &service, const QString &path, const QString &iface, const QString &method)
{
    return QDBusMessage::createMethodCall(service, path, iface, method);
}

void call(QObject *owner, const QDBusConnection &bus, const QDBusMessage &message,
          std::function<void(const QDBusMessage &)> done, int timeout = 2500)
{
    auto *watcher = new QDBusPendingCallWatcher(bus.asyncCall(message, timeout), owner);
    QObject::connect(watcher, &QDBusPendingCallWatcher::finished, owner, [watcher, done] {
        done(watcher->reply());
        watcher->deleteLater();
    });
}

QString pathFor(const QString &action)
{
    return action == QLatin1String("lock") ? QStringLiteral("/ScreenSaver") : QStringLiteral("/Shutdown");
}

bool exposesMethod(const QString &xml, const QString &interface, const QString &method)
{
    QXmlStreamReader reader(xml);
    bool matching = false;
    while (!reader.atEnd()) {
        reader.readNext();
        if (reader.isStartElement() && reader.name() == QLatin1String("interface"))
            matching = reader.attributes().value(QLatin1String("name")) == interface;
        if (reader.isEndElement() && reader.name() == QLatin1String("interface"))
            matching = false;
        if (matching && reader.isStartElement() && reader.name() == QLatin1String("method")
            && reader.attributes().value(QLatin1String("name")) == method)
            return true;
    }
    return false;
}
}

PowerActions::PowerActions(QObject *parent) : QObject(parent)
{
    for (const auto &provider : providers) {
        QDBusConnection::systemBus().connect(provider.name, provider.path, properties, QStringLiteral("PropertiesChanged"),
                                             this, SLOT(profilesChanged(QString,QVariantMap,QStringList)));
        auto *watcher = new QDBusServiceWatcher(provider.name, QDBusConnection::systemBus(),
                                               QDBusServiceWatcher::WatchForOwnerChange, this);
        connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this] { refreshProfiles(); });
    }
}

void PowerActions::refreshProfiles()
{
    readProfiles(0, m_generation);
}

void PowerActions::refresh()
{
    const int generation = ++m_generation;
    m_actions.clear();
    m_profiles.clear();
    m_activeProfile.clear();
    m_provider = -1;
    m_error.clear();
    Q_EMIT changed();

    for (const auto &action : ::actions) {
        const QString id = QString::fromLatin1(action.id);
        const bool session = id == QLatin1String("lock") || id == QLatin1String("logout");
        auto message = session
            ? request(id == QLatin1String("lock") ? screensaver : shutdown, pathFor(id),
                      QStringLiteral("org.freedesktop.DBus.Introspectable"), QStringLiteral("Introspect"))
            : request(login, QStringLiteral("/org/freedesktop/login1"), manager, QStringLiteral("Can") + action.method);
        call(this, session ? QDBusConnection::sessionBus() : QDBusConnection::systemBus(), message,
             [this, generation, id, action, session](const QDBusMessage &reply) {
            if (generation != m_generation || reply.type() != QDBusMessage::ReplyMessage || reply.arguments().isEmpty())
                return;
            const QString value = reply.arguments().first().toString();
            const bool available = session
                ? exposesMethod(value, id == QLatin1String("lock") ? screensaver : shutdown, action.method)
                : value == QLatin1String("yes") || value == QLatin1String("challenge");
            if (available) {
                m_actions.append(id);
                Q_EMIT changed();
            }
        });
    }
    readProfiles(0, generation);
}

void PowerActions::readProfiles(int provider, int generation)
{
    const auto &endpoint = providers[provider];
    auto message = request(endpoint.name, endpoint.path, properties, QStringLiteral("GetAll"));
    message << QString::fromLatin1(endpoint.name);
    call(this, QDBusConnection::systemBus(), message, [this, provider, generation](const QDBusMessage &reply) {
        if (generation != m_generation)
            return;
        const auto entries = reply.arguments();
        const auto values = entries.isEmpty() ? QVariantMap{} : qdbus_cast<QVariantMap>(entries.first());
        if (!values.contains(QStringLiteral("Profiles"))) {
            if (provider == 0)
                readProfiles(1, generation);
            else {
                m_provider = -1;
                m_profiles.clear();
                m_activeProfile.clear();
                Q_EMIT changed();
            }
            return;
        }
        m_provider = provider;
        m_profiles.clear();
        const auto choices = qdbus_cast<QList<QVariantMap>>(values.value(QStringLiteral("Profiles")));
        for (const auto &choice : choices)
            m_profiles.append(choice.value(QStringLiteral("Profile")).toString());
        m_activeProfile = values.value(QStringLiteral("ActiveProfile")).toString();
        Q_EMIT changed();
    });
}

void PowerActions::profilesChanged(const QString &interface, const QVariantMap &values, const QStringList &invalidated)
{
    if (m_provider < 0 || interface != QLatin1String(providers[m_provider].name))
        return;
    if (values.contains(QStringLiteral("Profiles")) || invalidated.contains(QStringLiteral("Profiles"))
        || invalidated.contains(QStringLiteral("ActiveProfile"))) {
        readProfiles(m_provider, m_generation);
    } else if (values.contains(QStringLiteral("ActiveProfile"))) {
        m_activeProfile = values.value(QStringLiteral("ActiveProfile")).toString();
        Q_EMIT changed();
    }
}

void PowerActions::perform(const QString &id, bool confirmed)
{
    for (const auto &action : ::actions) {
        if (id != QLatin1String(action.id))
            continue;
        if (m_busy || !m_actions.contains(id) || (action.confirm && !confirmed))
            return;
        const bool lock = id == QLatin1String("lock");
        const bool session = lock || id == QLatin1String("logout");
        auto message = session
            ? request(lock ? screensaver : shutdown, pathFor(id), lock ? screensaver : shutdown, action.method)
            : request(login, QStringLiteral("/org/freedesktop/login1"), manager, action.method);
        if (!session)
            message << true; // Allow logind to ask via the desktop's authentication agent.
        m_error.clear();
        m_busy = true;
        Q_EMIT changed();
        call(this, session ? QDBusConnection::sessionBus() : QDBusConnection::systemBus(), message,
             [this](const QDBusMessage &reply) {
            m_busy = false;
            if (reply.type() == QDBusMessage::ErrorMessage)
                m_error = tr("The system could not complete that action.");
            Q_EMIT changed();
        }, 120000);
        return;
    }
}

void PowerActions::setProfile(const QString &profile)
{
    if (m_busy || m_provider < 0 || profile == m_activeProfile || !m_profiles.contains(profile))
        return;
    const auto endpoint = providers[m_provider];
    auto message = request(endpoint.name, endpoint.path, properties, QStringLiteral("Set"));
    message << QString::fromLatin1(endpoint.name) << QStringLiteral("ActiveProfile") << QVariant::fromValue(QDBusVariant(profile));
    message.setInteractiveAuthorizationAllowed(true);
    m_error.clear();
    m_busy = true;
    Q_EMIT changed();
    call(this, QDBusConnection::systemBus(), message, [this](const QDBusMessage &reply) {
        m_busy = false;
        if (reply.type() == QDBusMessage::ErrorMessage)
            m_error = tr("The system could not change the power profile.");
        else if (m_provider >= 0)
            readProfiles(m_provider, m_generation);
        Q_EMIT changed();
    }, 120000);
}
