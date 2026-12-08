#include "updateverification.h"

#include <QCryptographicHash>
#include <QFile>
#include <QTemporaryDir>
#include <QTest>
#include <QJsonDocument>
#include <QJsonObject>
#include "linuxupdate.h"

class UpdateVerificationTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void semanticVersions()
    {
        const QStringList ordered{
            "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2",
            "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "10.0.0"
        };
        for (qsizetype i = 1; i < ordered.size(); ++i)
            QVERIFY(Update::Version::parse(ordered.at(i - 1)).compare(Update::Version::parse(ordered.at(i))) < 0);
        QCOMPARE(Update::Version::parse("v1.2.3+build.1").compare(Update::Version::parse("1.2.3+other")), 0);
        for (const auto version : {"01.2.3", "1.2.3-beta.01", "1.2.3-", "1.2.3+meta.", "1.2", "1.2.3\n"})
            QVERIFY(!Update::Version::parse(QString::fromLatin1(version)).valid());
        QCOMPARE(Update::Version::parse("1.0.0").channel(), 0);
        QCOMPARE(Update::Version::parse("1.0.0-rc.1").channel(), 1);
        QCOMPARE(Update::Version::parse("1.0.0-dev.1").channel(), 2);
    }

    void releaseSelection()
    {
        const auto asset = Update::packageName();
        QJsonArray assets;
        for (const auto &name : {asset, QStringLiteral("TABLETKA-update.json"), QStringLiteral("TABLETKA-update.sig")})
            assets.append(QJsonObject{{"name", name}});
        auto windowsAssets = assets;
        windowsAssets.replace(0, QJsonObject{{"name", "TABLETKA-Setup-x64.exe"}});
        const QJsonArray releases{QJsonObject{{"tag_name", "v2.1.0"}, {"assets", windowsAssets}},
                                  QJsonObject{{"tag_name", "v2.0.0-beta.2"}, {"assets", assets}},
                                  QJsonObject{{"tag_name", "v1.1.0"}, {"assets", assets}},
                                  QJsonObject{{"tag_name", "v3.0.0"}, {"assets", QJsonArray{}}},
                                  QJsonObject{{"tag_name", "v4.0.0"}, {"draft", true}, {"assets", assets}}};
        QCOMPARE(Update::selectRelease(releases, Update::Version::parse("1.0.0"), 0, asset), "v1.1.0");
        QCOMPARE(Update::selectRelease(releases, Update::Version::parse("1.0.0"), 0,
                                       "TABLETKA-Setup-x64.exe"), "v2.1.0");
        QCOMPARE(Update::selectRelease(releases, Update::Version::parse("1.0.0"), 1, asset), "v2.0.0-beta.2");
        QVERIFY(Update::selectRelease(releases, Update::Version::parse("2.0.0"), 2, asset).isEmpty());
        QVERIFY(Update::selectRelease({}, Update::Version::parse("1.0.0"), 2, asset).isEmpty());
        QVERIFY(Update::selectRelease(releases, Update::Version::parse("1.0.0"), 2, "windows.exe").isEmpty());
    }

    void linuxCompatibility()
    {
        const auto asset = Update::packageName();
        QJsonObject package{{"size", 3}, {"sha256", QString(64, 'a')}, {"platform", "linux"},
            {"architecture", "x86_64"}, {"type", "local-desktop"}, {"abi", "fixture"}, {"settingsEpoch", 1},
            {"url", Update::assetUrl("v2.0.0", asset).toString()}};
        const auto manifest = [&](const QJsonObject &entry) {
            return QJsonDocument(QJsonObject{{"schema", 1}, {"version", "2.0.0"}, {"channel", "stable"},
                                            {"packages", QJsonObject{{asset, entry}}}}).toJson();
        };
        QCOMPARE(Update::linuxPackage(manifest(package), "2.0.0", "v2.0.0", "x86_64", "fixture").size, 3);
        QVERIFY(!Update::linuxPackage(manifest(package), "2.0.0", "v2.0.0", "arm64", "fixture").size);
        QVERIFY(!Update::linuxPackage(manifest(package), "2.0.0", "v2.0.0", "x86_64", "unmatched").size);
        package["settingsEpoch"] = 2;
        QVERIFY(!Update::linuxPackage(manifest(package), "2.0.0", "v2.0.0", "x86_64", "fixture").size);
        QVERIFY(!Update::linuxPackage("{broken", "2.0.0", "v2.0.0", "x86_64", "fixture").size);
    }

    void developmentToBetaUsesSemVer()
    {
        const auto installed = Update::Version::parse("1.2.0-dev.2");
        QVERIFY(!Update::eligible(Update::Version::parse("1.2.0-beta.1"), installed, 1));
        QVERIFY(Update::eligible(Update::Version::parse("1.2.1-beta.1"), installed, 1));
    }

    void mixedPlatformManifest()
    {
        const auto linuxAsset = Update::packageName();
        const QString setup = "TABLETKA-Setup-x64.exe";
        const QString portable = "TABLETKA-Portable-x64.zip";
        const QString tag = "v1.2.0-beta.1";
        const QString version = "1.2.0-beta.1";
        const QJsonObject windowsSetup{{"size", 11}, {"sha256", QString(64, 'b')}, {"platform", "windows"}};
        const QJsonObject windowsPortable{{"size", 12}, {"sha256", QString(64, 'c')}, {"platform", "windows"}};
        const QJsonObject linuxEntry{{"size", 13}, {"sha256", QString(64, 'a')}, {"platform", "linux"},
            {"architecture", "x86_64"}, {"type", "local-desktop"}, {"abi", "fixture"}, {"settingsEpoch", 1},
            {"url", Update::assetUrl(tag, linuxAsset).toString()}};
        QJsonObject packages{{setup, windowsSetup}, {portable, windowsPortable},
            {"TABLETKA-Linux-x86_64-Desktop-1.2.0-beta.1.tar.gz", QJsonObject{{"size", 42}}}};
        const auto manifest = [&] {
            return QJsonDocument(QJsonObject{{"schema", 1}, {"version", version}, {"channel", "beta"},
                {"packages", packages}}).toJson();
        };
        QVERIFY(!Update::linuxPackage(manifest(), version, tag, "x86_64", "fixture").size);
        packages.insert(linuxAsset, linuxEntry);
        QCOMPARE(Update::linuxPackage(manifest(), version, tag, "x86_64", "fixture").size, 13);
        QCOMPARE(Update::package(manifest(), version, setup).size, 11);
        QCOMPARE(Update::package(manifest(), version, portable).size, 12);
        QJsonObject wrongPlatform = linuxEntry;
        wrongPlatform.insert("platform", "windows");
        packages.insert(linuxAsset, wrongPlatform);
        QVERIFY(!Update::linuxPackage(manifest(), version, tag, "x86_64", "fixture").size);
    }

    void signature()
    {
        // RFC 8032 test vector 2, one byte message.
        const auto key = QByteArray::fromHex("3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c");
        const auto signature = QByteArray::fromHex(
            "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da"
            "085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00");
        QVERIFY(Update::verifySignature(QByteArray::fromHex("72"), signature, key));
        QVERIFY(!Update::verifySignature(QByteArray::fromHex("73"), signature, key));
        QVERIFY(!Update::verifySignature(QByteArray::fromHex("72"), signature, {}));
        QVERIFY(!Update::verifySignature(QByteArray::fromHex("72"), signature.chopped(1), key));
    }

    void packageIntegrity()
    {
        const QByteArray body("abc");
        const auto digest = QCryptographicHash::hash(body, QCryptographicHash::Sha256);
        const QByteArray manifest = "{\"schema\":1,\"version\":\"2.0.0\","
            "\"packages\":{\"file.zip\":{\"size\":3,\"sha256\":\"" + digest.toHex() + "\"}}}";
        const auto package = Update::package(manifest, "2.0.0", "file.zip");
        QCOMPARE(package.size, 3);
        QVERIFY(!Update::package(manifest, "2.0.1", "file.zip").size);
        QVERIFY(!Update::package(manifest, "2.0.0", "other.zip").size);
        QTemporaryDir directory;
        QFile file(directory.filePath("file.zip"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(body), 3);
        file.close();
        QVERIFY(Update::verifyFile(file.fileName(), package));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        QCOMPARE(file.write("abd"), 3);
        file.close();
        QVERIFY(!Update::verifyFile(file.fileName(), package));
        QVERIFY(file.resize(2));
        QVERIFY(!Update::verifyFile(file.fileName(), package));
    }
};

QTEST_GUILESS_MAIN(UpdateVerificationTest)
#include "tst_updateverification.moc"
