#include "update/appupdater.h"
#include "updateproduct.h"
#include <QTest>
#include <QSignalSpy>
#include <QJsonDocument>
#include <QJsonObject>
#include <openssl/evp.h>

// Exercise the real network slots without contacting GitHub or starting an installer.
class Response : public QNetworkReply {
    QByteArray data;
    void finish(NetworkError code) {
        if (isFinished()) return;
        if (code != NoError) setError(code, "simulated failure");
        setFinished(true);
        emit finished();
    }
public:
    Response(const QNetworkRequest &request, QByteArray body, QObject *parent)
        : QNetworkReply(parent), data(body) {
        setRequest(request);
        setUrl(request.url());
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, 200);
        open(ReadOnly);
        QTimer::singleShot(0, this, [this] {
            if (isFinished()) return;
            if (data.isNull()) return finish(HostNotFoundError);
            emit readyRead();
            finish(NoError);
        });
    }
    void abort() override { finish(OperationCanceledError); }
    qint64 bytesAvailable() const override { return data.size()+QNetworkReply::bytesAvailable(); }
    qint64 readData(char *out, qint64 max) override {
        const auto n = qMin(max, qint64(data.size()));
        if (!n) return -1;
        memcpy(out, data.constData(), n);
        data.remove(0,n);
        return n;
    }
};
class Transport : public QNetworkAccessManager {
public:
    QHash<QString,QByteArray> files;
    QNetworkReply *createRequest(Operation, const QNetworkRequest &req, QIODevice*) override {
        return new Response(req, files.value(req.url().fileName()), this);
    }
};
class ClientTest : public QObject {
    Q_OBJECT
private slots:
    void flow() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        Transport net;
        const QString asset = Update::packageName("portable");
        UpdateTarget target{"",asset,"Local Development",dir.path()};
        target.compatiblePackage = [](const QByteArray &m,const QString &v,const QString &){
            return Update::windowsPackage(m,v,"portable");
        };
        const auto seed = QByteArray(32,'x');
        const std::unique_ptr<EVP_PKEY,decltype(&EVP_PKEY_free)> key(
            EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519,nullptr,
                reinterpret_cast<const unsigned char*>(seed.constData()),32), EVP_PKEY_free);
        QVERIFY(key);
        QByteArray pub(32,0);
        size_t len=32;
        QVERIFY(EVP_PKEY_get_raw_public_key(key.get(),reinterpret_cast<unsigned char*>(pub.data()),&len));
        AppUpdater updater(&net,pub,target);
        updater.setAutomaticCheck(false);
        updater.setChannel(2);
        QSignalSpy notices(&updater,&AppUpdater::updateAvailable);
        auto status=[&]{return updater.property("status").toString();};
        auto check=[&]{
            updater.check();
            QTRY_VERIFY(!updater.property("busy").toBool());
        };
        check();
        QVERIFY(status().startsWith("Connection error"));
        auto publish=[&](QString version, bool invalid=false){
            QJsonArray assets;
            for (const auto &name:QStringList{asset,"TABLETKA-update.json","TABLETKA-update.sig"})
                assets.append(QJsonObject{{"name",name}});
            net.files["releases"]=QJsonDocument(QJsonArray{QJsonObject{
                {"tag_name","v"+version},{"assets",assets},{"published_at","2026-01-02T00:00:00Z"}}}).toJson();
            const auto digest=QCryptographicHash::hash("abc",QCryptographicHash::Sha256).toHex();
            const QJsonObject entry{{"size",3},{"sha256",QString::fromLatin1(digest)}};
            auto body=QJsonDocument(QJsonObject{{"schema",1},{"version",version},{"notes","Changes"},
                {"packages",QJsonObject{{asset,entry}}}}).toJson();
            if(invalid) body="invalid";
            net.files["TABLETKA-update.json"]=body;
            QByteArray sig(64,0);
            size_t size=64;
            const std::unique_ptr<EVP_MD_CTX,decltype(&EVP_MD_CTX_free)> ctx(EVP_MD_CTX_new(),EVP_MD_CTX_free);
            QVERIFY(EVP_DigestSignInit(ctx.get(),nullptr,nullptr,nullptr,key.get()));
            QVERIFY(EVP_DigestSign(ctx.get(),reinterpret_cast<unsigned char*>(sig.data()),&size,
                reinterpret_cast<const unsigned char*>(body.constData()),body.size()));
            net.files["TABLETKA-update.sig"]=sig;
        };
        publish(TABLETKA_VERSION);
        check();
        QCOMPARE(status(),"You're up to date");
        QCOMPARE(updater.property("notes").toString(),"Changes");
        QVERIFY(!updater.canDownload());
        publish("9999.0.0",true);
        check();
        QVERIFY(!updater.manifestVerified());
        publish("9999.0.0");
        net.files["TABLETKA-update.sig"][0]^=1;
        check();
        QVERIFY(status().contains("signature"));
        QVERIFY(!updater.canDownload());
        publish("9999.0.0");
        updater.setSuspended(true);
        check();
        QCOMPARE(notices.size(),0);
        updater.setSuspended(false);
        check();
        QCOMPARE(notices.size(),1);
        QCOMPARE(status(),"Update available");
        QVERIFY(updater.canDownload());
        QVERIFY(!updater.canInstall());
        net.files[asset]="abc";
        updater.download();
        updater.cancel();
        QCOMPARE(status(),"Cancelled");
        for (const auto &bad: {QByteArray("ab"),QByteArray("abd")}) {
            net.files[asset]=bad;
            updater.download();
            QTRY_VERIFY(updater.canDownload());
            QVERIFY(!updater.property("ready").toBool());
        }
        net.files[asset]="abc";
        updater.download();
        QTRY_VERIFY(updater.property("ready").toBool());
        updater.install();
        QCOMPARE(status(),"Ready to install");
        updater.setAutomaticDownload(true);
        updater.setNotifications(false);
        publish("9999.1.0");
        check();
        QVERIFY(updater.property("ready").toBool());
        QCOMPARE(notices.size(),1);
        target.mode="portable";
        bool started=false;
        target.start=[&](auto,auto,auto,auto,auto){ started=true; return false; };
        AppUpdater portable(&net,pub,target);
        portable.check();
        QTRY_VERIFY(portable.property("ready").toBool());
        QVERIFY(!started);
        portable.install();
        QVERIFY(started);
        QCOMPARE(portable.property("status").toString(),"Installation failed");
    }
    void versions() {
        using Update::Version;
        QVERIFY(Version::parse("1.2.0-dev.10").compare(Version::parse("1.2.0-dev.9"))>0);
        QVERIFY(Version::parse("1.2.0-beta.1").compare(Version::parse("1.2.0-dev.10"))>0);
        QVERIFY(Version::parse("1.2.0").compare(Version::parse("1.2.0-beta.9"))>0);
        QTemporaryDir dir;
        QVERIFY(Update::installMode(dir.path()).isEmpty());
        QFile marker(dir.filePath("tabletka.portable"));
        QVERIFY(marker.open(QIODevice::WriteOnly));
        marker.write("TABLETKA");
        marker.close();
        QCOMPARE(Update::installMode(dir.path()),"portable");
        QVERIFY(marker.rename(dir.filePath("tabletka.inno")));
        QVERIFY(Update::installMode(dir.path()).isEmpty());
    }
};
QTEST_GUILESS_MAIN(ClientTest)
#include "tst_updateclient.moc"
