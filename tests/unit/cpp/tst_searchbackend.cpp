#include "searchbackend.h"

#include <QApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <algorithm>
#include <QProcess>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>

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

    void desktop(const QString &root, const QString &id, const QByteArray &name, const QByteArray &extra = {})
    {
        write(root + "/applications/" + id + ".desktop",
              "[Desktop Entry]\nType=Application\nName=" + name + "\nExec=/usr/bin/touch "
              + path("launched").toUtf8() + "\n" + extra);
    }

private Q_SLOTS:
    void initTestCase()
    {
        QVERIFY(m_temp.isValid());
        qputenv("XDG_DATA_HOME", path("data").toUtf8());
        qputenv("XDG_DATA_DIRS", path("system").toUtf8());
        qputenv("XDG_CACHE_HOME", path("cache").toUtf8());
        qputenv("XDG_CONFIG_HOME", path("config").toUtf8());
        qputenv("XDG_CURRENT_DESKTOP", "KDE");
        write("icons/browser.svg", "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\">"
                                  "<rect width=\"16\" height=\"16\" fill=\"blue\"/></svg>");
        desktop("data", "firefox", "Search Fixture Firefox", "Keywords=browser;web;\nStartupWMClass=ShellFixtureBrowser\nIcon="
                + path("icons/browser.svg").toUtf8() + "\n");
        desktop("system", "firefox", "Search Fixture Duplicate");
        desktop("data", "dolphin", "Search Fixture Dolphin", "Comment=Browse directories\n");
        desktop("data", "other", "Search Fixture Other", "OnlyShowIn=GNOME;\n");
        desktop("data", "nodisplay", "Search Fixture NoDisplay", "NoDisplay=true\n");
        desktop("data", "missing", "Search Fixture Missing", "TryExec=tabletka-nonexistent-binary\n");
        desktop("system", "masked", "Search Fixture Hidden");
        desktop("data", "masked", "Search Fixture Hidden", "Hidden=true\n");
        write("files/visible-report.txt", "fixture");
        write("files/.private/hidden-report.txt", "fixture");
        write("config/baloofilerc", "[Basic Settings]\nIndexing-Enabled=false\n");

        QProcess cache;
        cache.start("kbuildsycoca6", {"--noincremental"});
        QVERIFY2(cache.waitForFinished(10000), qPrintable(cache.errorString()));
        QCOMPARE(cache.exitCode(), 0);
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

    void shellFindsDesktopIconByWindowClass()
    {
        SearchBackend search(path("shell.ini"));
        const auto running = search.desktopApps({QStringLiteral("unresolved\tShellFixtureBrowser")});
        QCOMPARE(running.size(), 1);
        const auto app = running.first().toMap();
        QCOMPARE(app.value("id").toString(), QStringLiteral("firefox.desktop"));
        QCOMPARE(app.value("windowId").toString(), QStringLiteral("unresolved"));
        QCOMPARE(QUrl(app.value("iconSource").toString()).toLocalFile(), path("icons/browser.svg"));
        search.toggleFavorite(QStringLiteral("firefox.desktop"));
        QCOMPARE(search.pinnedApps().first().toMap().value("iconSource"), app.value("iconSource"));
    }

    void applicationsFavoritesAndLaunch()
    {
        const auto config = path("preferences.ini");
        {
            SearchBackend search(config);
            search.setOption("delay", 0);
            search.query("app:Search Fixture", "Files");
            QTRY_VERIFY(!search.busy());
            QStringList ids;
            for (const auto &result : search.results())
                ids.append(result.toMap().value("id").toString());
            QCOMPARE(ids.join(", "), QStringLiteral("dolphin.desktop, firefox.desktop"));
            const auto one = search.results().at(0).toMap();
            const auto two = search.results().at(1).toMap();
            QCOMPARE(one.value("id").toString(), "dolphin.desktop");
            QCOMPARE(two.value("id").toString(), "firefox.desktop");

            search.toggleFavorite("dolphin.desktop");
            search.toggleFavorite("firefox.desktop");
            search.moveFavorite("firefox.desktop", "dolphin.desktop");
            search.query("", "All");
            QTRY_VERIFY(!search.busy());
            QCOMPARE(search.results().first().toMap().value("id").toString(), "firefox.desktop");

            QSignalSpy launched(&search, &SearchBackend::launched);
            search.activate(two);
            QTRY_COMPARE(launched.size(), 1);
            QTRY_VERIFY(QFile::exists(path("launched")));
        }
        SearchBackend restored(config);
        QCOMPARE(restored.options().value("delay").toInt(), 0);
        restored.query("", "All");
        QTRY_VERIFY(!restored.busy());
        QCOMPARE(restored.results().first().toMap().value("group").toString(), "Favorites");
        const auto restoredRows = restored.results();
        QVERIFY(std::any_of(restoredRows.cbegin(), restoredRows.cend(), [](const QVariant &entry) {
            return entry.toMap().value("group") == QStringLiteral("Recent");
        }));
        restored.clearHistory();
        restored.setOption("history", false);
        restored.toggleFavorite("dolphin.desktop");
        QTRY_VERIFY(!restored.busy());
        QCOMPARE(restored.results().size(), 1);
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

QTEST_MAIN(SearchBackendTest)
#include "tst_searchbackend.moc"
