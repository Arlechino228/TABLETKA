#include "appupdater.h"
#include "linuxupdate.h"
#include "updateproduct.h"

#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>
#include <QTemporaryDir>
#include <QStandardPaths>
#include <QSysInfo>
#include <QTest>
#include <cstring>
#include <openssl/evp.h>

namespace {
struct Response {
    QByteArray bytes;
    QNetworkReply::NetworkError error = QNetworkReply::NoError;
    int status = 200;
};

class Reply : public QNetworkReply
{
public:
    Reply(const QNetworkRequest &request, Response response, QObject *parent)
        : QNetworkReply(parent), m_response(std::move(response))
    {
        setRequest(request);
        setUrl(request.url());
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, m_response.status);
        open(QIODevice::ReadOnly);
        QTimer::singleShot(0, this, [this] {
            if (isFinished())
                return;
            Q_EMIT readyRead();
            finish(m_response.error);
        });
    }
    void abort() override { finish(OperationCanceledError); }
    qint64 bytesAvailable() const override
    {
        return m_response.bytes.size() - m_read + QNetworkReply::bytesAvailable();
    }

protected:
    qint64 readData(char *data, qint64 max) override
    {
        const auto count = qMin(max, m_response.bytes.size() - m_read);
        if (!count)
            return -1;
        std::memcpy(data, m_response.bytes.constData() + m_read, size_t(count));
        m_read += count;
        return count;
    }

private:
    void finish(NetworkError error)
    {
        if (isFinished())
            return;
        if (error != NoError)
            setError(error, QStringLiteral("Simulated network interruption"));
        setFinished(true);
        Q_EMIT finished();
    }
    Response m_response;
    qint64 m_read = 0;
};

class Transport : public QNetworkAccessManager
{
public:
    QList<Response> responses;
    int requests = 0;
    bool https = true;
protected:
    QNetworkReply *createRequest(Operation, const QNetworkRequest &request, QIODevice *) override
    {
        ++requests;
        https = https && request.url().scheme() == QStringLiteral("https");
        return new Reply(request, responses.isEmpty() ? Response{{}, QNetworkReply::HostNotFoundError, 0}
                                                       : responses.takeFirst(), this);
    }
};
}

class AppUpdaterTest : public QObject
{
    Q_OBJECT

    static UpdateTarget fixture()
    {
        auto target = LinuxUpdate::target(QStringLiteral("/non-installed-fixture"));
        target.mode = QStringLiteral("local-desktop");
        return target;
    }

private Q_SLOTS:
    void initTestCase()
    {
        // Keep updater preferences from every test process in a disposable directory.
        QVERIFY(m_config.isValid());
        qputenv("XDG_CONFIG_HOME", m_config.path().toUtf8());
    }

    void noKey()
    {
        Transport transport;
        AppUpdater updater(&transport, {}, fixture());
        updater.check();
        QCOMPARE(transport.requests, 0);
        QVERIFY(updater.property("status").toString().contains("no trusted update signing key"));
        QVERIFY(!updater.canDownload());
    }

    void offlineAndEmptyReleaseList()
    {
        Transport transport;
        AppUpdater updater(&transport, QByteArray(32, 't'), fixture());
        updater.check();
        QTRY_VERIFY(!updater.property("busy").toBool());
        QVERIFY(updater.property("status").toString().contains("request failed"));
        transport.responses.append({"[]"});
        updater.check();
        QTRY_VERIFY(!updater.property("busy").toBool());
        QVERIFY(updater.property("status").toString().contains("No compatible signed release"));
        QVERIFY(transport.https);
    }

    void signedRelease_data()
    {
        QTest::addColumn<QString>("version");
        QTest::addColumn<bool>("isUpdate");
        QTest::newRow("newer") << QStringLiteral("9999.0.0") << true;
        QTest::newRow("installed") << QStringLiteral(TABLETKA_VERSION) << false;
    }

    void signedRelease()
    {
        if (LinuxUpdate::compatibleAbi().isEmpty() || QSysInfo::currentCpuArchitecture() != "x86_64")
            QSKIP("Signed Linux offer requires an ABI-compatible Linux x86_64 build");
        const auto key = std::unique_ptr<EVP_PKEY, decltype(&EVP_PKEY_free)>(
            EVP_PKEY_Q_keygen(nullptr, nullptr, "ED25519"), EVP_PKEY_free);
        QVERIFY(key);
        QByteArray publicKey(32, Qt::Uninitialized);
        size_t size = 32;
        QVERIFY(EVP_PKEY_get_raw_public_key(key.get(), reinterpret_cast<unsigned char *>(publicKey.data()), &size));
        QFETCH(QString, version);
        QFETCH(bool, isUpdate);
        const QString tag = QStringLiteral("v") + version;
        const auto asset = Update::packageName();
        QJsonArray assets;
        for (const auto &name : {asset, QStringLiteral("TABLETKA-update.json"), QStringLiteral("TABLETKA-update.sig")})
            assets.append(QJsonObject{{"name", name}});
        const QByteArray release = QJsonDocument(QJsonArray{QJsonObject{{"tag_name", tag}, {"assets", assets}}}).toJson();
        const QByteArray expected("complete");
        const auto digest = QCryptographicHash::hash(expected, QCryptographicHash::Sha256).toHex();
        const QJsonObject description{{"size", expected.size()}, {"sha256", QString::fromLatin1(digest)},
            {"platform", "linux"}, {"architecture", "x86_64"}, {"type", "local-desktop"},
            {"abi", LinuxUpdate::compatibleAbi()}, {"settingsEpoch", TABLETKA_SETTINGS_EPOCH},
            {"url", Update::assetUrl(tag, asset).toString()}};
        const auto manifest = QJsonDocument(QJsonObject{{"schema", 1}, {"version", version},
            {"channel", QStringList{"stable", "beta", "development"}.at(Update::Version::parse(version).channel())}, {"packages", QJsonObject{{asset, description}}}}).toJson();
        const auto context = std::unique_ptr<EVP_MD_CTX, decltype(&EVP_MD_CTX_free)>(EVP_MD_CTX_new(), EVP_MD_CTX_free);
        QVERIFY(context);
        QCOMPARE(EVP_DigestSignInit(context.get(), nullptr, nullptr, nullptr, key.get()), 1);
        QByteArray signature(64, Qt::Uninitialized);
        size = 64;
        QCOMPARE(EVP_DigestSign(context.get(), reinterpret_cast<unsigned char *>(signature.data()), &size,
                                 reinterpret_cast<const unsigned char *>(manifest.constData()), manifest.size()), 1);
        Transport transport;
        transport.responses = {{release}, {manifest}, {signature},
                               {"short", QNetworkReply::RemoteHostClosedError}, {expected}, {expected}};
        AppUpdater updater(&transport, publicKey, fixture());
        updater.setChannel(2);
        updater.check();
        QTRY_VERIFY(updater.manifestVerified());
        QCOMPARE(updater.property("availableVersion").toString(), version);
        if (!isUpdate) {
            QVERIFY(!updater.canDownload());
            QVERIFY(updater.property("status").toString().contains("latest compatible release"));
            return;
        }
        QTRY_VERIFY(updater.canDownload());
        updater.download();
        QTRY_VERIFY(!updater.property("busy").toBool());
        QVERIFY(!updater.property("ready").toBool());
        updater.download();
        updater.cancel();
        QTRY_VERIFY(!updater.property("busy").toBool());
        QCOMPARE(updater.property("status").toString(), "Cancelled.");
        QVERIFY(!updater.property("ready").toBool());
        updater.download();
        QTRY_VERIFY(updater.property("ready").toBool());
        QVERIFY(transport.https);
    }

private:
    QTemporaryDir m_config;
};

QTEST_GUILESS_MAIN(AppUpdaterTest)
#include "tst_appupdater.moc"
