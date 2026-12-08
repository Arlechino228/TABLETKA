#include "searchbackend.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QTemporaryDir>
#include <QTest>

class SearchBackendTest : public QObject
{
    Q_OBJECT

private:
    QTemporaryDir m_temp;

    QString path(const QString &name) const { return m_temp.filePath(name); }

    void write(const QString &name, const QByteArray &text)
    {
        const auto fullPath = path(name);
        QVERIFY(QDir().mkpath(QFileInfo(fullPath).absolutePath()));
        QFile file(fullPath);
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(text), text.size());
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_temp.isValid());
        write("files/visible-report.txt", "fixture");
        write("files/.private/hidden-report.txt", "fixture");
    }

    void calculator()
    {
        QCOMPARE(SearchBackend::calculate("25*18"), "450");
        QCOMPARE(SearchBackend::calculate("1500/12"), "125");
        QCOMPARE(SearchBackend::calculate("15% din 240"), "36");
        QCOMPARE(SearchBackend::calculate("sqrt(144)"), "12");
        QCOMPARE(SearchBackend::calculate("2^8"), "256");
        QCOMPARE(SearchBackend::calculate("(45+15)*3"), "180");
        QCOMPARE(SearchBackend::calculate("-2^2"), "-4");
        QCOMPARE(SearchBackend::calculate("2^3^2"), "512");
        for (const auto *expression : {"(2", "1/0", "sqrt(-1)", "1; touch /tmp/a", "a=2", "4**2", ""})
            QVERIFY(SearchBackend::calculate(QString::fromLatin1(expression)).isEmpty());
        QVERIFY(SearchBackend::calculate(QString(200, '(')).isEmpty());
    }

    void relevance()
    {
        QVERIFY(SearchBackend::relevance("fire", "Firefox", true)
                > SearchBackend::relevance("fire", "Open Firefox", true));
        QVERIFY(SearchBackend::relevance("friefox", "Firefox", true) > 0);
        QVERIFY(SearchBackend::relevance("friefox", "Firefox", false) == 0);
        QCOMPARE(SearchBackend::relevance("zz", "Firefox", true), 0);
    }

    void nativeCatalogAndFavorites()
    {
        const auto config = path("apps.ini");
        QString id;
        {
            SearchBackend search(config);
            search.setOption("delay", 0);
            search.query("", "Apps");
            QTRY_VERIFY(!search.busy());
            if (search.results().isEmpty())
                QSKIP("No AppsFolder or Start Menu entries in this test account");
            const auto first = search.results().first().toMap();
            QCOMPARE(first.value("kind").toString(), "Apps");
            QVERIFY(!first.value("name").toString().isEmpty());
            id = first.value("id").toString();
            QVERIFY(id.startsWith("app:") || id.startsWith("link:"));
            search.toggleFavorite(id);
        }
        SearchBackend restored(config);
        restored.query("", "All");
        QTRY_VERIFY(!restored.busy());
        QVERIFY(!restored.results().isEmpty());
        const auto favorite = restored.results().first().toMap();
        QCOMPARE(favorite.value("id").toString(), id);
        QCOMPARE(favorite.value("group").toString(), "Favorites");
    }

    void fileSearchAndCancellation()
    {
        SearchBackend search(path("files.ini"));
        search.setOption("directories", QStringList{path("files")});
        search.setOption("delay", 0);
        search.query("file:.txt", "All");
        QTRY_VERIFY(!search.busy());
        QCOMPARE(search.results().size(), 1);
        QCOMPARE(search.results().first().toMap().value("name").toString(), "visible-report.txt");

        search.setOption("hidden", true);
        QTRY_VERIFY(!search.busy());
        QCOMPARE(search.results().size(), 2);

        search.query("file:report", "All");
        QCoreApplication::processEvents();
        search.query("calc:2^8", "All");
        QTRY_VERIFY(!search.busy());
        QCOMPARE(search.results().size(), 1);
        QCOMPARE(search.results().first().toMap().value("id").toString(), "256");
        search.query("file:report", "All");
        search.stop();
        QTest::qWait(100);
        QVERIFY(search.results().isEmpty());
    }
};

QTEST_GUILESS_MAIN(SearchBackendTest)
#include "tst_searchbackend.moc"
