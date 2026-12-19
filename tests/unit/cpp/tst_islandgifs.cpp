#include "islandgifs.h"

#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QTemporaryDir>
#include <QtTest>

class IslandGifTest : public QObject
{
    Q_OBJECT

private slots:
    void importsTransparentAnimation()
    {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString path = tmp.filePath("local.dat");
        QVERIFY(QFile::copy(QFINDTESTDATA("../../fixtures/island-animation.gif"), path));
        const QString library = tmp.filePath("library");
        const auto result = IslandGifs::importLocal(QUrl::fromLocalFile(path), library);
        QVERIFY2(!result.contains("error"), qPrintable(result.value("error").toString()));
        const QString id = result.value("asset").toString();
        QCOMPARE(id.size(), 64);
        QCOMPARE(IslandGifs::importLocal(QUrl::fromLocalFile(path), library), result);
        QVERIFY(QFile::remove(path));
        QImageReader reader(library + "/" + id + ".gif");
        QCOMPARE(reader.imageCount(), 3);
        const QImage first = reader.read();
        QVERIFY(!first.isNull());
        QCOMPARE(first.pixelColor(0, 0).alpha(), 0);
        const QImage second = reader.read();
        QVERIFY(!second.isNull());
        QVERIFY(first != second);
    }

    void rejectsInvalidInput()
    {
        QTemporaryDir tmp;
        const QString library = tmp.filePath("library");
        QFile fixture(QFINDTESTDATA("../../fixtures/island-animation.gif"));
        QVERIFY(fixture.open(QIODevice::ReadOnly));
        const QByteArray valid = fixture.readAll();
        QByteArray oversized = valid;
        oversized[7] = 9;
        QByteArray corrupt = valid;
        // The global palette ends at byte 25 in this fixture. Damage the next block marker.
        corrupt[25] = char(0xff);
        for (const auto &data : QList<QByteArray>{"not an image", valid.chopped(1), oversized, corrupt,
                                                 QByteArray(12 * 1024 * 1024 + 1, 'x')}) {
            QFile file(tmp.filePath("invalid.gif"));
            QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
            QCOMPARE(file.write(data), data.size());
            file.close();
            const auto result = IslandGifs::importLocal(QUrl::fromLocalFile(file.fileName()), library);
            QVERIFY(result.contains("error"));
        }
        QVERIFY(IslandGifs::importLocal(QUrl("https://example.invalid/a.gif"), library).contains("error"));
        QVERIFY(!QFileInfo::exists(library));
        IslandGifs gifs;
        QVERIFY(gifs.source("../outside").isEmpty());
    }
};

QTEST_GUILESS_MAIN(IslandGifTest)
#include "tst_islandgifs.moc"
