#include "updateverification.h"

#include <QCryptographicHash>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTemporaryDir>
#include <QTest>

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

    void releaseSelection()
    {
        const QJsonArray assets{QJsonObject{{"name", "TABLETKA-Portable-x64.zip"}},
                                QJsonObject{{"name", "TABLETKA-update.json"}},
                                QJsonObject{{"name", "TABLETKA-update.sig"}}};
        const QJsonArray releases{QJsonObject{{"tag_name", "v1.2.0-beta.1"}, {"assets", assets}},
            QJsonObject{{"tag_name", "v1.2.1-beta.1"}, {"assets", assets}}};
        const auto installed = Update::Version::parse("1.2.0-dev.2");
        QCOMPARE(Update::selectRelease(releases, installed, 1, "TABLETKA-Portable-x64.zip"), "v1.2.1-beta.1");
        QVERIFY(Update::selectRelease(releases, installed, 0, "TABLETKA-Portable-x64.zip").isEmpty());
        QVERIFY(Update::selectRelease(releases, installed, 1, "TABLETKA-Setup-x64.exe").isEmpty());
    }

#ifdef Q_OS_WIN
    void devFiveUpgrade()
    {
        const auto installed = Update::Version::parse("1.2.0-dev.5");
        const QJsonArray assets{QJsonObject{{"name", "TABLETKA-Setup-x64.exe"}},
                                QJsonObject{{"name", "TABLETKA-update.json"}},
                                QJsonObject{{"name", "TABLETKA-update.sig"}}};
        const QJsonArray releases{QJsonObject{{"tag_name", "v1.2.0-dev.6"}, {"assets", assets}}};
        QCOMPARE(Update::selectRelease(releases, installed, 2, "TABLETKA-Setup-x64.exe"), "v1.2.0-dev.6");
        const QString dir = qEnvironmentVariable("TABLETKA_TEST_PACKAGES");
        if (dir.isEmpty())
            return;
        QFile file(dir + "/TABLETKA-update-windows.json");
        QVERIFY(file.open(QIODevice::ReadOnly));
        const auto manifest = file.readAll();
        const auto version = qEnvironmentVariable("TABLETKA_TEST_VERSION");
        for (const auto &mode : {QStringLiteral("inno"), QStringLiteral("portable")}) {
            const auto expected = Update::windowsPackage(manifest, version, mode);
            QVERIFY(expected.size > 0);
            QVERIFY(Update::verifyFile(dir + "/" + Update::packageName(mode), expected));
        }
    }

    void mixedWindowsManifest()
    {
        const QString version = QStringLiteral("1.2.1-beta.1");
        const auto zip = Update::packageName("portable");
        const auto setup = Update::packageName("inno");
        const QJsonObject package{{"size", 3}, {"sha256", QString(64, 'a')},
                                  {"platform", "windows"}, {"architecture", "x86_64"}};
        auto portable = package;
        auto installer = package;
        portable.insert("type", "portable");
        installer.insert("type", "inno");
        QJsonObject packages{{zip, portable}, {setup, installer},
                             {"TABLETKA-Linux-x86_64.tar.gz", QJsonObject{{"platform", "linux"}}}};
        const auto manifest = [&] {
            return QJsonDocument(QJsonObject{{"schema", 1}, {"version", version},
                                             {"channel", "beta"}, {"packages", packages}}).toJson();
        };
        QCOMPARE(Update::windowsPackage(manifest(), version, "portable").size, 3);
        QCOMPARE(Update::windowsPackage(manifest(), version, "inno").size, 3);
        portable.insert("architecture", "arm64");
        packages.insert(zip, portable);
        QVERIFY(!Update::windowsPackage(manifest(), version, "portable").size);
        packages.insert(setup, package);
        QVERIFY(!Update::windowsPackage(manifest(), version, "inno").size);
    }
#endif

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
    }
};

QTEST_GUILESS_MAIN(UpdateVerificationTest)
#include "tst_updateverification.moc"
