#include "shelltray.h"

#include <QDBusConnection>
#include <QDBusArgument>
#include <QBuffer>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QUrl>
#include <QtEndian>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QTimer>
#include <algorithm>
#include <memory>

namespace
{
const QString watcher = QStringLiteral("org.kde.StatusNotifierWatcher");
const QString watcherPath = QStringLiteral("/StatusNotifierWatcher");
const QString itemInterface = QStringLiteral("org.kde.StatusNotifierItem");
const QString properties = QStringLiteral("org.freedesktop.DBus.Properties");

QString trayPixmap(const QVariant &value)
{
    if (value.metaType() != QMetaType::fromType<QDBusArgument>())
        return {};
    const auto images = qvariant_cast<QDBusArgument>(value);
    if (images.currentSignature() != QLatin1String("a(iiay)"))
        return {};
    QImage best;
    int score = 0;
    images.beginArray();
    while (!images.atEnd()) {
        int width, height;
        QByteArray pixels;
        images.beginStructure();
        images >> width >> height >> pixels;
        images.endStructure();
        if (width <= 0 || height <= 0 || width > 256 || height > 256 || pixels.size() != width * height * 4)
            continue;
        const int distance = std::abs(std::max(width, height) - 48);
        if (!best.isNull() && distance >= score)
            continue;
        QImage icon(width, height, QImage::Format_ARGB32);
        for (int y = 0; y < height; ++y) {
            auto *line = reinterpret_cast<QRgb *>(icon.scanLine(y));
            for (int x = 0; x < width; ++x)
                line[x] = qFromBigEndian<quint32>(pixels.constData() + 4 * (y * width + x));
        }
        best = icon;
        score = distance;
    }
    images.endArray();
    if (best.isNull())
        return {};
    QByteArray png;
    QBuffer buffer(&png);
    buffer.open(QIODevice::WriteOnly);
    if (!best.save(&buffer, "PNG"))
        return {};
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(png.toBase64());
}

QDBusMessage itemCall(const QString &id, const QString &interface, const QString &method)
{
    const auto slash = id.indexOf(u'/');
    return QDBusMessage::createMethodCall(slash < 0 ? id : id.left(slash),
        slash < 0 ? QStringLiteral("/StatusNotifierItem") : id.mid(slash), interface, method);
}
}

ShellTray::ShellTray(QObject *parent) : QObject(parent)
{
    auto bus = QDBusConnection::sessionBus();
    auto *owner = new QDBusServiceWatcher(watcher, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(owner, &QDBusServiceWatcher::serviceOwnerChanged, this, &ShellTray::scheduleRefresh);
    for (const auto &signal : {QStringLiteral("StatusNotifierItemRegistered"), QStringLiteral("StatusNotifierItemUnregistered")})
        bus.connect(watcher, watcherPath, watcher, signal, this, SLOT(scheduleRefresh()));
    for (const auto &signal : {QStringLiteral("NewIcon"), QStringLiteral("NewTitle"), QStringLiteral("NewStatus"),
                               QStringLiteral("NewAttentionIcon")})
        bus.connect({}, {}, itemInterface, signal, this, SLOT(scheduleRefresh()));
}

void ShellTray::setActive(bool active)
{
    if (m_active == active)
        return;
    m_active = active;
    Q_EMIT activeChanged();
    refresh();
}

void ShellTray::scheduleRefresh()
{
    if (!m_active || m_refreshQueued)
        return;
    m_refreshQueued = true;
    QTimer::singleShot(75, this, [this] {
        m_refreshQueued = false;
        refresh();
    });
}

void ShellTray::refresh()
{
    const auto generation = ++m_generation;
    if (!m_active) {
        m_items.clear();
        Q_EMIT itemsChanged();
        return;
    }
    auto message = QDBusMessage::createMethodCall(watcher, watcherPath, properties, QStringLiteral("Get"));
    message << watcher << QStringLiteral("RegisteredStatusNotifierItems");
    auto *call = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
    connect(call, &QDBusPendingCallWatcher::finished, this, [this, call, generation] {
        const QDBusPendingReply<QDBusVariant> reply = *call;
        call->deleteLater();
        if (generation != m_generation)
            return;
        const auto ids = reply.isValid() ? reply.value().variant().toStringList() : QStringList{};
        if (ids.isEmpty()) {
            m_items.clear();
            Q_EMIT itemsChanged();
            return;
        }
        auto rows = std::make_shared<QVariantList>();
        auto pending = std::make_shared<qsizetype>(ids.size());
        for (const auto &id : ids) {
            auto message = itemCall(id, properties, QStringLiteral("GetAll"));
            message << itemInterface;
            auto *item = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(message), this);
            connect(item, &QDBusPendingCallWatcher::finished, this, [this, item, id, generation, rows, pending] {
                const QDBusPendingReply<QVariantMap> reply = *item;
                item->deleteLater();
                if (generation != m_generation)
                    return;
                const auto data = reply.isValid() ? reply.value() : QVariantMap{};
                if (!data.isEmpty() && data.value("Status").toString() != QLatin1String("Passive")) {
                    const bool attention = data.value("Status").toString() == QLatin1String("NeedsAttention");
                    auto icon = data.value(attention ? "AttentionIconName" : "IconName").toString();
                    auto source = QString{};
                    if (QFileInfo(icon).isAbsolute() && QFileInfo(icon).isReadable()) {
                        source = QUrl::fromLocalFile(icon).toString();
                        icon.clear();
                    }
                    if (source.isEmpty() && (icon.isEmpty() || QIcon::fromTheme(icon).isNull())) {
                        source = trayPixmap(data.value(attention ? "AttentionIconPixmap" : "IconPixmap"));
                        if (source.isEmpty() && attention)
                            source = trayPixmap(data.value("IconPixmap"));
                        const auto normal = data.value("IconName").toString();
                        icon = source.isEmpty() ? (QIcon::fromTheme(normal).isNull()
                            ? QStringLiteral("application-x-executable") : normal) : QString{};
                    }
                    rows->append(QVariantMap{{"id", id}, {"name", data.value("Title", id)}, {"icon", icon},
                                            {"iconSource", source}, {"menu", data.value("ItemIsMenu").toBool()}});
                }
                if (--*pending == 0) {
                    std::sort(rows->begin(), rows->end(), [](const QVariant &a, const QVariant &b) {
                        return a.toMap().value("id").toString() < b.toMap().value("id").toString();
                    });
                    m_items = *rows;
                    Q_EMIT itemsChanged();
                }
            });
        }
    });
}

void ShellTray::activate(const QString &id, int x, int y, bool menu)
{
    const auto found = std::find_if(m_items.cbegin(), m_items.cend(), [&id](const QVariant &item) {
        return item.toMap().value("id").toString() == id;
    });
    if (found == m_items.cend())
        return;
    auto message = itemCall(id, itemInterface, menu || found->toMap().value("menu").toBool()
                            ? QStringLiteral("ContextMenu") : QStringLiteral("Activate"));
    message << x << y;
    QDBusConnection::sessionBus().asyncCall(message);
}
