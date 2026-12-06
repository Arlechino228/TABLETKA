#include "appupdater.h"
#include "updateproduct.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkReply>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrentRun>

namespace {
const auto repository = QStringLiteral("Arlechino228/TABLETKA");
const auto manifestName = QStringLiteral("TABLETKA-update.json");
const auto signatureName = QStringLiteral("TABLETKA-update.sig");

QString settingsPath(const QString &file)
{
    const auto directory = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(directory);
    return QDir(directory).filePath(file);
}

QString updateCache()
{
    return QDir(QStandardPaths::writableLocation(QStandardPaths::CacheLocation)).filePath(QStringLiteral("application-updates"));
}

bool writeFile(const QString &path, const QByteArray &bytes)
{
    QFile file(path);
    return file.open(QIODevice::WriteOnly | QIODevice::NewOnly) && file.write(bytes) == bytes.size() && file.flush();
}
}

AppUpdater::AppUpdater(QObject *parent)
    : QObject(parent), m_settings(settingsPath(QStringLiteral("updater.ini")), QSettings::IniFormat),
      m_mode(Update::installMode(QCoreApplication::applicationDirPath())), m_name(Update::packageName(m_mode))
{
    readInstallResult();
    QTimer::singleShot(std::chrono::seconds(3), this, &AppUpdater::readInstallResult);
    auto *cleanup = new QFutureWatcher<void>(this);
    connect(cleanup, &QFutureWatcher<void>::finished, cleanup, &QObject::deleteLater);
    cleanup->setFuture(QtConcurrent::run([] {
        const QDir cache(updateCache());
        const auto entries = cache.entryInfoList({QStringLiteral("update-*")}, QDir::Dirs | QDir::NoSymLinks);
        for (const auto &entry : entries) {
            if (!entry.isJunction() && entry.lastModified().daysTo(QDateTime::currentDateTime()) > 1)
                QDir(entry.absoluteFilePath()).removeRecursively();
        }
    }));

    const auto poll = [this] { if (automaticCheck()) check(); };
    auto *timer = new QTimer(this);
    timer->setInterval(std::chrono::hours(6));
    connect(timer, &QTimer::timeout, this, poll);
    timer->start();
    QTimer::singleShot(std::chrono::seconds(30), this, poll);
}

void AppUpdater::readInstallResult()
{
    QFile result(settingsPath(QStringLiteral("update-result.txt")));
    if (result.open(QIODevice::ReadOnly)) {
        const auto outcome = result.read(128).trimmed();
        result.close();
        result.remove();
        if (outcome == "rolled-back")
            m_status = tr("The update failed. The previous application files were restored.");
        else if (outcome == "failed")
            m_status = tr("The update could not be applied. Check the installation folder and its update backup.");
        else if (outcome == "installed")
            m_status = tr("Update installed.");
        Q_EMIT changed();
    }
}

QString AppUpdater::currentVersion() const { return QStringLiteral(TABLETKA_VERSION); }
bool AppUpdater::automaticCheck() const { return m_settings.value(QStringLiteral("check"), true).toBool(); }
bool AppUpdater::automaticDownload() const { return m_settings.value(QStringLiteral("download"), false).toBool(); }
bool AppUpdater::automaticInstall() const { return m_settings.value(QStringLiteral("install"), false).toBool(); }
bool AppUpdater::notifications() const { return m_settings.value(QStringLiteral("notifications"), true).toBool(); }
int AppUpdater::channel() const { return qBound(0, m_settings.value(QStringLiteral("channel"), 0).toInt(), 2); }
void AppUpdater::setAutomaticCheck(bool value) { set(QStringLiteral("check"), value); }
void AppUpdater::setAutomaticDownload(bool value) { set(QStringLiteral("download"), value); }
void AppUpdater::setAutomaticInstall(bool value) { set(QStringLiteral("install"), value); }
void AppUpdater::setNotifications(bool value) { set(QStringLiteral("notifications"), value); }
void AppUpdater::setChannel(int value)
{
    if (!m_busy && value != channel()) {
        clearOffer();
        set(QStringLiteral("channel"), qBound(0, value, 2));
        if (automaticCheck())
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
    m_tag.clear();
    m_version.clear();
    m_notes.clear();
    m_status.clear();
    Q_EMIT changed();
}

void AppUpdater::fail(const QString &message)
{
    m_status = message;
    m_busy = false;
    Q_EMIT changed();
}

QUrl AppUpdater::assetUrl(const QString &tag, const QString &name) const
{
    return QUrl(QStringLiteral("https://github.com/%1/releases/download/%2/%3")
                .arg(repository, QString::fromLatin1(QUrl::toPercentEncoding(tag)), name));
}

QNetworkReply *AppUpdater::request(const QUrl &url)
{
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "TABLETKA/" TABLETKA_VERSION);
    request.setTransferTimeout(30000);
    request.setMaximumRedirectsAllowed(5);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::UserVerifiedRedirectPolicy);
    auto *reply = m_network.get(request);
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
        bytes->append(reply->readAll());
        if (bytes->size() > limit && reply->isRunning())
            reply->abort();
    };
    connect(reply, &QNetworkReply::readyRead, this, read);
    connect(reply, &QNetworkReply::finished, this, [this, reply, bytes, read, limit, next = std::move(next)] {
        read();
        if (reply->error() != QNetworkReply::NoError || bytes->size() > limit
            || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200) {
            fail(tr("Could not retrieve update information from GitHub."));
            return;
        }
        next(std::move(*bytes));
    });
}

void AppUpdater::check()
{
    if (m_busy || m_ready)
        return;
    clearOffer();
    const auto key = QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY));
    if (key.size() != 32 || m_name.isEmpty() || !Update::Version::parse(currentVersion()).valid()) {
        fail(tr("This build is not configured for signed updates on this platform."));
        return;
    }
    m_busy = true;
    m_status = tr("Checking for updates…");
    Q_EMIT changed();
    get(QUrl(QStringLiteral("https://api.github.com/repos/%1/releases?per_page=100").arg(repository)),
        8 * 1024 * 1024, [this, key](const QByteArray &bytes) {
        const auto releases = QJsonDocument::fromJson(bytes);
        if (!releases.isArray()) {
            fail(tr("GitHub returned an invalid release list."));
            return;
        }
        auto best = Update::Version::parse(currentVersion());
        QJsonObject selected;
        for (const auto &item : releases.array()) {
            const auto release = item.toObject();
            const auto candidate = Update::Version::parse(release.value(QStringLiteral("tag_name")).toString());
            if (release.value(QStringLiteral("draft")).toBool() || !candidate.valid()
                || candidate.channel() > channel() || candidate.compare(best) <= 0
                || (candidate.channel() == 0 && release.value(QStringLiteral("prerelease")).toBool()))
                continue;
            QStringList names;
            for (const auto &asset : release.value(QStringLiteral("assets")).toArray())
                names.append(asset.toObject().value(QStringLiteral("name")).toString());
            if (!names.contains(m_name) || !names.contains(manifestName) || !names.contains(signatureName))
                continue;
            best = candidate;
            selected = release;
        }
        if (selected.isEmpty()) {
            fail(tr("No newer published package was found for this channel."));
            return;
        }
        m_tag = selected.value(QStringLiteral("tag_name")).toString();
        const auto version = m_tag.startsWith(QLatin1Char('v')) ? m_tag.mid(1) : m_tag;
        get(assetUrl(m_tag, manifestName), 64 * 1024, [this, version, key](QByteArray manifest) {
            get(assetUrl(m_tag, signatureName), 64, [this, version, key, manifest = std::move(manifest)](QByteArray signature) {
                if (!Update::verifySignature(manifest, signature, key)) {
                    fail(tr("The release signature is invalid. No package was accepted."));
                    return;
                }
                m_package = Update::package(manifest, version, m_name);
                if (!m_package.size) {
                    fail(tr("The signed release does not describe this package."));
                    return;
                }
                m_manifest = manifest;
                m_signature = signature;
                m_version = version;
                m_notes = QJsonDocument::fromJson(manifest).object().value(QStringLiteral("notes")).toString();
                m_busy = false;
                m_status = canInstall() ? tr("An update is available.")
                                       : tr("Use your existing package manager or installation method to update.");
                Q_EMIT changed();
                if (notifications() && m_settings.value(QStringLiteral("lastNotified")).toString() != m_tag) {
                    m_settings.setValue(QStringLiteral("lastNotified"), m_tag);
                    Q_EMIT updateAvailable(m_version);
                }
                if (automaticDownload() && canInstall())
                    download();
            });
        });
    });
}

void AppUpdater::download()
{
    if (!canDownload())
        return;
    const auto cache = updateCache();
    QDir().mkpath(cache);
    m_stage = std::make_shared<QTemporaryDir>(QDir(cache).filePath(QStringLiteral("update-XXXXXX")));
    auto file = std::make_shared<QFile>(m_stage->filePath(m_name));
    if (!m_stage->isValid() || !file->open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        fail(tr("The update download directory could not be created."));
        return;
    }
    m_busy = true;
    m_progress = 0;
    m_status = tr("Downloading the signed release package…");
    Q_EMIT changed();
    auto hash = std::make_shared<QCryptographicHash>(QCryptographicHash::Sha256);
    auto *reply = request(assetUrl(m_tag, m_name));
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
        m_progress = double(file->size()) / double(m_package.size);
        Q_EMIT changed();
    };
    connect(reply, &QNetworkReply::readyRead, this, read);
    connect(reply, &QNetworkReply::finished, this, [this, reply, file, hash, read] {
        read();
        const auto size = file->size();
        const bool flushed = file->flush();
        file->close();
        if (reply->error() != QNetworkReply::NoError || !flushed || file->property("writeFailed").toBool()
            || reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() != 200
            || size != m_package.size || hash->result() != m_package.digest
            || !writeFile(m_stage->filePath(manifestName), m_manifest)
            || !writeFile(m_stage->filePath(signatureName), m_signature)) {
            m_stage.reset();
            m_progress = 0;
            fail(tr("The download failed integrity verification or could not be saved."));
            return;
        }
        m_busy = false;
        m_ready = true;
        m_status = canInstall() ? tr("Package verified and ready to install.")
                               : tr("Package verified. Use your existing installation method.");
        Q_EMIT changed();
        if (automaticInstall() && canInstall())
            install();
    });
}

void AppUpdater::install()
{
    if (!m_ready || m_busy || !canInstall())
        return;
    const auto root = QCoreApplication::applicationDirPath();
    const auto executable = QCoreApplication::applicationFilePath();
    const auto result = settingsPath(QStringLiteral("update-result.txt"));
    const auto stage = m_stage;
    m_busy = true;
    m_status = tr("Preparing installation. TABLETKA will restart.");
    Q_EMIT changed();
    auto *watcher = new QFutureWatcher<QString>(this);
    connect(watcher, &QFutureWatcher<QString>::finished, this, [this, watcher, stage, executable, result] {
        const auto helper = watcher->result();
        watcher->deleteLater();
        if (helper.isEmpty() || !QProcess::startDetached(helper, {executable, QString::number(QCoreApplication::applicationPid()),
                                                             m_mode, m_version, result}, stage->path())) {
            m_ready = false;
            m_stage.reset();
            m_progress = 0;
            fail(tr("Could not start the update installer. TABLETKA was left open."));
            return;
        }
        stage->setAutoRemove(false);
        QCoreApplication::quit();
    });
    watcher->setFuture(QtConcurrent::run([stage, root] {
#ifdef Q_OS_WIN
        const auto name = QStringLiteral("tabletka-update-helper.exe");
        const QDir application(root);
        for (const auto &dll : application.entryList({QStringLiteral("*.dll")}, QDir::Files)) {
            if (!QFile::copy(application.filePath(dll), stage->filePath(dll)))
                return QString();
        }
#else
        const auto name = QStringLiteral("tabletka-update-helper");
#endif
        const auto helper = stage->filePath(name);
        return QFile::copy(QDir(root).filePath(name), helper) ? helper : QString();
    }));
}
