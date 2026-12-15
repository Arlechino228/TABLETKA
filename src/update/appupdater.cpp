#include "appupdater.h"
#include "updateproduct.h"
#include <QSysInfo>
#include <QUrl>

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

namespace {
const auto repository = QStringLiteral("Arlechino228/TABLETKA");
const auto manifestName = QStringLiteral("TABLETKA-update.json");
const auto signatureName = QStringLiteral("TABLETKA-update.sig");

bool writeFile(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    return file.open(QIODevice::WriteOnly | QIODevice::NewOnly) && file.write(bytes) == bytes.size() && file.flush();
}
}

AppUpdater::AppUpdater(QNetworkAccessManager *transport, QByteArray key, UpdateTarget target, QObject *parent)
    : QObject(parent), m_settings(QDir(target.stateDirectory).filePath("updater.ini"), QSettings::IniFormat),
      m_network(transport ? transport : new QNetworkAccessManager(this)), m_key(std::move(key)),
      m_target(std::move(target))
{
    QDir().mkpath(m_target.stateDirectory);
    m_status = tr("Ready to check");
    const auto readResult = [this] {
        const auto records = history();
        if (m_busy || records.isEmpty() || m_status != tr("Ready to check"))
            return;
        const auto result = records.last().toMap().value("status").toString();
        if (result == "failed" || result == "rolled-back") {
            m_status = tr("Installation failed");
            Q_EMIT changed();
        }
    };
    readResult();
    QTimer::singleShot(3000, this, readResult);
    const auto poll = [this] { pollIfDue(); };
    connect(&m_timer, &QTimer::timeout, this, poll);
    m_timer.start(std::chrono::hours(1));
    QTimer::singleShot(std::chrono::seconds(30), this, poll);
}

QString AppUpdater::platform() const { return QSysInfo::prettyProductName(); }
QString AppUpdater::architecture() const { return QSysInfo::currentCpuArchitecture(); }
QString AppUpdater::installation() const
{
    return m_target.installation;
}
QString AppUpdater::checkedAt() const
{
    return m_settings.value(QStringLiteral("checked")).toDateTime().toLocalTime().toString(Qt::ISODate);
}
QVariantList AppUpdater::history() const
{
    QFile file(QDir(m_target.stateDirectory).filePath(QStringLiteral("history.json")));
    if (!file.open(QIODevice::ReadOnly) || file.size() > 65536)
        return {};
    return QJsonDocument::fromJson(file.readAll()).array().toVariantList();
}
bool AppUpdater::canRollback() const
{
    return !m_target.start && canInstall() && !m_busy
        && QFileInfo(QDir(m_target.stateDirectory).filePath(QStringLiteral("previous"))).isExecutable();
}

int AppUpdater::interval() const { return qBound(1, m_settings.value("interval", 24).toInt(), 168); }
void AppUpdater::setInterval(int hours) { set("interval", qBound(1, hours, 168)); }
void AppUpdater::reset()
{
    if (m_busy)
        return;
    for (const auto &key : {"channel", "check", "download", "notifications", "interval"})
        m_settings.remove(key);
    clearOffer();
    Q_EMIT preferencesChanged();
}
QString AppUpdater::currentVersion() const { return QStringLiteral(TABLETKA_VERSION); }
bool AppUpdater::automaticCheck() const { return m_settings.value(QStringLiteral("check"), true).toBool(); }
bool AppUpdater::automaticDownload() const { return m_settings.value(QStringLiteral("download"), false).toBool(); }
bool AppUpdater::notifications() const { return m_settings.value(QStringLiteral("notifications"), true).toBool(); }
int AppUpdater::channel() const
{
    const auto version = Update::Version::parse(currentVersion());
    const int defaultChannel = version.valid() ? version.channel() : 0;
    return qBound(0, m_settings.value(QStringLiteral("channel"), defaultChannel).toInt(), 2);
}
void AppUpdater::setAutomaticCheck(bool value) { set(QStringLiteral("check"), value); }
void AppUpdater::setAutomaticDownload(bool value) { set(QStringLiteral("download"), value); }
void AppUpdater::setNotifications(bool value) { set(QStringLiteral("notifications"), value); }
void AppUpdater::setChannel(int value)
{
    if (!m_busy && value != channel()) {
        clearOffer();
        set(QStringLiteral("channel"), qBound(0, value, 2));
        if (automaticCheck() && !m_suspended)
            check();
    }
}

void AppUpdater::set(const QString &key, const QVariant &value)
{
    m_settings.setValue(key, value);
    Q_EMIT preferencesChanged();
}

void AppUpdater::clearOffer()
{
    m_stage.reset();
    m_ready = false;
    m_progress = 0;
    m_package = {};
    m_manifest.clear();
    m_signature.clear();
    m_tag.clear();
    m_version.clear();
    m_notes.clear();
    m_status = tr("Ready to check");
    m_speed = 0;
    m_pending = m_newer = false;
    m_published.clear();
    Q_EMIT changed();
}

void AppUpdater::fail(const QString &message)
{
    m_status = m_cancelled ? tr("Cancelled") : message;
    m_cancelled = false;
    m_busy = false;
    Q_EMIT changed();
}

QNetworkReply *AppUpdater::request(const QUrl &url)
{
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "TABLETKA/" TABLETKA_VERSION);
    request.setTransferTimeout(30000);
    request.setMaximumRedirectsAllowed(5);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::UserVerifiedRedirectPolicy);
    if (url.host() == QStringLiteral("api.github.com") && !m_etag.isEmpty())
        request.setRawHeader("If-None-Match", m_etag);
    auto *reply = m_network->get(request);
    m_reply = reply;
    reply->setReadBufferSize(256 * 1024);
    connect(reply, &QNetworkReply::redirected, reply, [reply](const QUrl &next) {
        if (next.scheme() == QStringLiteral("https") && next.userInfo().isEmpty()
            && (next.host() == QStringLiteral("github.com")
                || next.host() == QStringLiteral("release-assets.githubusercontent.com")
                || next.host() == QStringLiteral("objects.githubusercontent.com")))
            Q_EMIT reply->redirectAllowed();
        else
            reply->abort();
    });
    connect(reply, &QNetworkReply::finished, reply, &QObject::deleteLater);
    return reply;
}

void AppUpdater::get(const QUrl &url, qsizetype limit, std::function<void(QByteArray)> next)
{
    auto *reply = request(url);
    auto bytes = std::make_shared<QByteArray>();
    auto read = [reply, bytes, limit] {
        bytes->append(reply->read(qMax<qsizetype>(0, limit + 1 - bytes->size())));
        if (bytes->size() > limit && reply->isRunning())
            reply->abort();
    };
    connect(reply, &QNetworkReply::readyRead, this, read);
    connect(reply, &QNetworkReply::finished, this, [this, reply, bytes, read, limit, next = std::move(next)] {
        read();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const bool releases = reply->request().url().host() == QStringLiteral("api.github.com");
        if (!m_cancelled && releases && status == 304 && !m_releaseCache.isEmpty()) {
            next(m_releaseCache);
            return;
        }
        if (m_cancelled || reply->error() != QNetworkReply::NoError || bytes->size() > limit
            || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200) {
            fail(tr("Connection error - ") + (status == 403 || status == 429
                 ? tr("GitHub denied or rate-limited the request (HTTP %1).").arg(status)
                 : tr("GitHub update request failed (HTTP %1): %2").arg(status).arg(reply->errorString())));
            return;
        }
        if (releases && QJsonDocument::fromJson(*bytes).isArray()) {
            m_etag = reply->rawHeader("ETag");
            m_releaseCache = *bytes;
        }
        next(std::move(*bytes));
    });
}

void AppUpdater::check()
{
    if (m_busy)
        return;
    clearOffer();
    const auto key = m_key;
    if (key.size() != 32) {
        fail(tr("This build has no trusted update signing key. Install a build configured with the release public key."));
        return;
    }
    if (!m_target.compatiblePackage || !Update::Version::parse(currentVersion()).valid()) {
        fail(tr("This build is not configured for signed updates on this platform."));
        return;
    }
    m_settings.setValue(QStringLiteral("checked"), QDateTime::currentDateTimeUtc());
    m_busy = true;
    m_status = tr("Checking for updates");
    Q_EMIT changed();
    get(QUrl(QStringLiteral("https://api.github.com/repos/%1/releases?per_page=100").arg(repository)),
        8 * 1024 * 1024, [this, key](const QByteArray &bytes) {
        const auto releases = QJsonDocument::fromJson(bytes);
        if (!releases.isArray()) {
            fail(tr("GitHub returned an invalid release list."));
            return;
        }
        m_tag = Update::selectRelease(releases.array(), {}, channel(), m_target.asset);
        if (m_tag.isEmpty()) {
            fail(tr("No compatible signed Windows x64 release found."));
            return;
        }
        for (const auto &item : releases.array()) {
            const auto release = item.toObject();
            if (release.value("tag_name").toString() == m_tag)
                m_published = release.value("published_at").toString().left(10);
        }
        const auto version = m_tag.startsWith(QLatin1Char('v')) ? m_tag.mid(1) : m_tag;
        get(Update::assetUrl(m_tag, manifestName), 64 * 1024, [this, version, key](QByteArray manifest) {
            get(Update::assetUrl(m_tag, signatureName), 64, [this, version, key, manifest = std::move(manifest)](QByteArray signature) {
                if (!Update::verifySignature(manifest, signature, key)) {
                    fail(tr("The release signature is invalid. No package was accepted."));
                    return;
                }
                m_package = m_target.compatiblePackage(manifest, version, m_tag);
                if (!m_package.size) {
                    fail(tr("The signed release does not describe this package."));
                    return;
                }
                m_manifest = manifest;
                m_signature = signature;
                m_version = version;
                m_notes = QJsonDocument::fromJson(manifest).object().value(QStringLiteral("notes")).toString();
                m_busy = false;
                m_newer = Update::eligible(Update::Version::parse(version),
                                           Update::Version::parse(currentVersion()), channel());
                m_status = m_newer ? tr("Update available") : tr("You're up to date");
                m_pending = m_newer;
                Q_EMIT changed();
                offerActions();
            });
        });
    });
}

void AppUpdater::setSuspended(bool value)
{
    if (m_suspended == value) return;
    m_suspended = value;
    if (!value) {
        offerActions();
        pollIfDue();
    }
}

void AppUpdater::pollIfDue()
{
    const auto last = m_settings.value("checked").toDateTime();
    if (!m_suspended && automaticCheck() && !m_ready && !m_busy && m_key.size() == 32 &&
        (!last.isValid() || last.secsTo(QDateTime::currentDateTimeUtc()) >= interval() * 3600))
        check();
}

void AppUpdater::offerActions()
{
    if (!m_pending || m_suspended || m_busy)
        return;
    m_pending = false;
    const auto key = QStringLiteral("notified/") + m_version;
    if (notifications() && !m_settings.value(key).toBool()
        && m_settings.value("lastNotified").toString() != m_tag) {
        m_settings.setValue(key, true);
        m_settings.setValue("lastNotified", m_tag);
        Q_EMIT updateAvailable(m_version);
    }
    if (automaticDownload())
        download();
}

void AppUpdater::download()
{
    if (!canDownload())
        return;
    m_stage = std::make_shared<QTemporaryDir>(QDir(QDir::tempPath()).filePath(QStringLiteral("tabletka-download-XXXXXX")));
    auto file = std::make_shared<QFile>(m_stage->filePath(m_target.asset));
    if (!m_stage->isValid() || !file->open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        fail(tr("The update download directory could not be created."));
        return;
    }
    m_busy = true;
    m_progress = 0;
    m_pending = false;
    m_speed = 0;
    m_elapsed.start();
    m_status = tr("Downloading");
    Q_EMIT changed();
    auto hash = std::make_shared<QCryptographicHash>(QCryptographicHash::Sha256);
    auto *reply = request(Update::assetUrl(m_tag, m_target.asset));
    auto read = [this, reply, file, hash] {
        const auto bytes = reply->readAll();
        if (bytes.isEmpty())
            return;
        if (bytes.size() > m_package.size - file->size() || file->write(bytes) != bytes.size()) {
            file->setProperty("writeFailed", true);
            if (reply->isRunning())
                reply->abort();
            return;
        }
        hash->addData(bytes);
        m_speed = file->size() * 1000.0 / qMax<qint64>(1, m_elapsed.elapsed());
        m_progress = double(file->size()) / double(m_package.size);
        Q_EMIT changed();
    };
    connect(reply, &QNetworkReply::readyRead, this, read);
    connect(reply, &QNetworkReply::finished, this, [this, reply, file, hash, read] {
        read();
        const auto size = file->size();
        const bool flushed = file->flush();
        file->close();
        if (m_cancelled || reply->error() != QNetworkReply::NoError || !flushed || file->property("writeFailed").toBool()
            || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200
            || size != m_package.size) {
            m_stage.reset();
            m_progress = 0;
            fail(reply->error() != QNetworkReply::NoError ? tr("Connection error - download interrupted")
                                                         : tr("Incomplete or oversized download"));
            return;
        }
        m_status = tr("Verifying signature");
        Q_EMIT changed();
        QTimer::singleShot(0, this, [this, hash] {
            if (!Update::verifySignature(m_manifest, m_signature, m_key) || hash->result() != m_package.digest
                || !writeFile(m_stage->filePath(manifestName), m_manifest)
                || !writeFile(m_stage->filePath(signatureName), m_signature)) {
                m_stage.reset();
                m_progress = 0;
                fail(tr("Package verification failed"));
                return;
            }
            m_busy = false;
            m_ready = true;
            m_status = tr("Ready to install");
            Q_EMIT changed();
        });
    });
}

void AppUpdater::cancel()
{
    if (!m_busy || !m_reply || !m_reply->isRunning())
        return;
    m_cancelled = true;
    m_reply->abort();
}

void AppUpdater::install()
{
    if (m_ready && !m_busy && canInstall())
        startHelper(QStringLiteral("install"));
}

void AppUpdater::rollback()
{
    if (canRollback())
        startHelper(QStringLiteral("rollback"));
}

void AppUpdater::restart()
{
    if (!m_busy)
        Q_EMIT restartRequested();
}

void AppUpdater::startHelper(const QString &action)
{
    const auto directory = m_stage ? m_stage->path() : QString{};
    const bool started = m_target.start
        ? m_target.start(action, directory, m_version, m_tag, channel())
        : QProcess::startDetached(m_target.helper, {action,
            QString::number(QCoreApplication::applicationPid()), m_stage ? m_stage->path() : QString{},
            m_version, m_tag, QString::number(channel())});
    if (!started) {
        fail(tr("Installation failed"));
        return;
    }
    if (m_stage && action == QLatin1String("install"))
        m_stage->setAutoRemove(false);
    m_busy = true;
    m_status = tr("Installing");
    Q_EMIT changed();
    QTimer::singleShot(200, qApp, &QCoreApplication::quit);
}
