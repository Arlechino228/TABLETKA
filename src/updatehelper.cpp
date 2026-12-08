#include "updateverification.h"
#include "updateproduct.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSettings>
#include <QTemporaryDir>
#include <QThread>
#include <archive.h>
#include <archive_entry.h>
#include <memory>

#ifdef Q_OS_WIN
#include <windows.h>
#else
#include <cerrno>
#include <csignal>
#endif

namespace {
QByteArray readFile(const QString &path, qint64 limit)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() > limit)
        return {};
    return file.readAll();
}

bool running(qint64 pid)
{
#ifdef Q_OS_WIN
    const auto process = OpenProcess(SYNCHRONIZE, FALSE, DWORD(pid));
    if (!process)
        return GetLastError() != ERROR_INVALID_PARAMETER;
    const bool active = WaitForSingleObject(process, 0) != WAIT_OBJECT_0;
    CloseHandle(process);
    return active;
#else
    return ::kill(pid_t(pid), 0) == 0 || errno != ESRCH;
#endif
}

void stop(qint64 pid)
{
#ifdef Q_OS_WIN
    if (const auto process = OpenProcess(PROCESS_TERMINATE, FALSE, DWORD(pid))) {
        TerminateProcess(process, 1);
        CloseHandle(process);
    }
#else
    ::kill(pid_t(pid), SIGKILL);
#endif
}

bool waitForExit(qint64 pid, int milliseconds)
{
    QElapsedTimer timer;
    timer.start();
    while (running(pid) && timer.elapsed() < milliseconds)
        QThread::msleep(100);
    return !running(pid);
}

bool copyTree(const QDir &source, const QDir &target)
{
    QDirIterator entries(source.path(), QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                         QDirIterator::Subdirectories);
    while (entries.hasNext()) {
        entries.next();
        const auto info = entries.fileInfo();
        const auto path = target.filePath(source.relativeFilePath(info.filePath()));
        if (info.isSymLink() || info.isJunction())
            return false;
        if (info.isDir() ? !QDir().mkpath(path) : !info.isFile() || !QFile::copy(info.filePath(), path))
            return false;
    }
    return true;
}

bool extract(const QString &path, const QDir &target)
{
    const std::unique_ptr<archive, decltype(&archive_read_free)> input(archive_read_new(), archive_read_free);
    if (!input)
        return false;
    archive_read_support_filter_gzip(input.get());
    archive_read_support_format_zip(input.get());
    archive_read_support_format_tar(input.get());
#ifdef Q_OS_WIN
    const int opened = archive_read_open_filename_w(input.get(), path.toStdWString().c_str(), 64 * 1024);
#else
    const int opened = archive_read_open_filename(input.get(), QFile::encodeName(path).constData(), 64 * 1024);
#endif
    if (opened != ARCHIVE_OK)
        return false;
    qint64 total = 0;
    int files = 0;
    archive_entry *entry = nullptr;
    int status;
    while ((status = archive_read_next_header(input.get(), &entry)) == ARCHIVE_OK) {
        const auto raw = archive_entry_pathname_utf8(entry);
        if (!raw || ++files > 20000 || archive_entry_symlink(entry) || archive_entry_hardlink(entry))
            return false;
        auto name = QString::fromUtf8(raw);
        if (name.endsWith(QLatin1Char('/')))
            name.chop(1);
        const auto parts = name.split(QLatin1Char('/'));
        if (parts.first() != QStringLiteral("TABLETKA") || name.contains(QLatin1Char('\\'))
            || name.contains(QLatin1Char(':')) || parts.contains(QString()) || parts.contains(QStringLiteral(".."))
            || parts.contains(QStringLiteral(".")))
            return false;
#ifdef Q_OS_WIN
        static const QRegularExpression reserved(QStringLiteral(
            "(?:[. ]$|[<>\"|?*\\x00-\\x1f]|^(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:[.]|$))"),
            QRegularExpression::CaseInsensitiveOption);
        for (const auto &part : parts) {
            if (reserved.match(part).hasMatch())
                return false;
        }
#endif
        const auto destination = target.filePath(parts.mid(1).join(QLatin1Char('/')));
        const auto type = archive_entry_filetype(entry);
        if (type == AE_IFDIR) {
            if (!QDir().mkpath(destination))
                return false;
            continue;
        }
        const auto size = archive_entry_size(entry);
        if (parts.size() < 2 || type != AE_IFREG || size < 0 || size > 2LL * 1024 * 1024 * 1024 - total
            || !QDir().mkpath(QFileInfo(destination).absolutePath()))
            return false;
        QFile output(destination);
        if (!output.open(QIODevice::WriteOnly | QIODevice::NewOnly))
            return false;
        QByteArray buffer(64 * 1024, Qt::Uninitialized);
        qint64 written = 0;
        for (;;) {
            const auto count = archive_read_data(input.get(), buffer.data(), buffer.size());
            if (count == 0)
                break;
            if (count < 0 || count > size - written || output.write(buffer.constData(), count) != count)
                return false;
            written += count;
        }
        if (written != size || !output.flush())
            return false;
#ifndef Q_OS_WIN
        if ((archive_entry_perm(entry) & 0100) && !output.setPermissions(output.permissions() | QFileDevice::ExeOwner))
            return false;
#endif
        total += written;
    }
    return status == ARCHIVE_EOF && files > 0;
}

void saveResult(const QString &file, const QByteArray &message, const QString &version)
{
    QSaveFile result(file);
    if (result.open(QIODevice::WriteOnly) && result.write(message) == message.size())
        result.commit();
#ifdef Q_OS_WIN
    const QFileInfo target(file);
    if (target.fileName() != QStringLiteral("update-result.txt"))
        return;
    const auto path = QDir(target.absolutePath()).filePath(QStringLiteral("history.json"));
    QLockFile lock(path + QStringLiteral(".lock"));
    if (!lock.tryLock(1000))
        return;
    auto history = QJsonDocument::fromJson(readFile(path, 65536)).array();
    while (history.size() >= 30)
        history.removeFirst();
    history.append(QJsonObject{{"date", QDateTime::currentDateTimeUtc().toString(Qt::ISODate)},
                               {"version", version}, {"status", QString::fromLatin1(message)}});
    const auto bytes = QJsonDocument(history).toJson(QJsonDocument::Compact);
    QSaveFile journal(path);
    if (journal.open(QIODevice::WriteOnly) && journal.write(bytes) == bytes.size())
        journal.commit();
#else
    Q_UNUSED(version)
#endif
}
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() != 6)
        return 1;
    const auto executable = args.at(1);
    const auto oldPid = args.at(2).toLongLong();
    const auto mode = args.at(3);
    const auto version = args.at(4);
    const auto result = args.at(5);
    const QDir stage(app.applicationDirPath());
    const QFileInfo program(executable);
    const QDir root(program.absolutePath());
    const auto restart = [&] { QProcess::startDetached(executable, {}, root.path()); };
    const auto fail = [&] {
        saveResult(result, "failed", version);
        restart();
        return 1;
    };
    if (oldPid <= 0 || !waitForExit(oldPid, 30000)) {
        saveResult(result, "failed", version);
        return 1;
    }
    const auto candidate = Update::Version::parse(version);
    const auto current = Update::Version::parse(QStringLiteral(TABLETKA_VERSION));
    if (mode.isEmpty() || Update::installMode(root.path()) != mode || !candidate.valid() || !current.valid()
        || candidate.compare(current) <= 0)
        return fail();
    QLockFile lock(root.absolutePath() + QStringLiteral(".update.lock"));
    if (!lock.tryLock(0))
        return 1;
    const auto manifest = readFile(stage.filePath(QStringLiteral("TABLETKA-update.json")), 64 * 1024);
    const auto signature = readFile(stage.filePath(QStringLiteral("TABLETKA-update.sig")), 64);
    const auto name = Update::packageName(mode);
    const auto path = stage.filePath(name);
    if (!Update::verifySignature(manifest, signature, QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY)))
        || !Update::verifyFile(path,
#ifdef Q_OS_WIN
                               Update::windowsPackage(manifest, version, mode)))
#else
                               Update::package(manifest, version, name)))
#endif
        return fail();

    QTemporaryDir transaction(root.absolutePath() + QStringLiteral(".update-XXXXXX"));
    if (!transaction.isValid())
        return fail();
    const auto backup = transaction.filePath(QStringLiteral("previous"));
    const auto replacement = transaction.filePath(QStringLiteral("replacement"));
    const bool installer = mode == QStringLiteral("inno");
    QVariantMap uninstallValues;
#ifdef Q_OS_WIN
    const auto registration = QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\TABLETKA_is1");
    if (installer) {
        QSettings uninstall(registration, QSettings::Registry64Format);
        for (const auto &key : uninstall.allKeys())
            uninstallValues.insert(key, uninstall.value(key));
        if (uninstall.status() != QSettings::NoError || uninstallValues.isEmpty())
            return fail();
    }
#endif
    bool applied = false;
    if (installer) {
        if (!QDir().mkpath(backup) || !copyTree(root, QDir(backup)))
            return fail();
        QProcess setup;
        setup.start(path, {QStringLiteral("/VERYSILENT"), QStringLiteral("/SUPPRESSMSGBOXES"),
                           QStringLiteral("/NORESTART"), QStringLiteral("/NOCLOSEAPPLICATIONS"),
                           QStringLiteral("/TABLETKAUPDATE=1"), QStringLiteral("/DIR=") + root.path()});
        if (setup.waitForStarted()) {
            if (!setup.waitForFinished(180000)) {
                setup.kill();
                setup.waitForFinished();
            } else {
                applied = setup.exitStatus() == QProcess::NormalExit && setup.exitCode() == 0;
            }
        }
    } else {
        if (!QDir().mkpath(replacement) || !extract(path, QDir(replacement))
            || !QFileInfo(QDir(replacement).filePath(program.fileName())).isExecutable()
            || !QFileInfo::exists(QDir(replacement).filePath(QStringLiteral("tabletka.portable"))))
            return fail();
        if (!QDir().rename(root.path(), backup))
            return fail();
        applied = QDir().rename(replacement, root.path());
    }

    if (applied) {
        const auto marker = transaction.filePath(QStringLiteral("healthy"));
        qint64 pid = 0;
        if (QProcess::startDetached(executable, {QStringLiteral("--update-health"), marker, version}, root.path(), &pid)) {
            QElapsedTimer timer;
            timer.start();
            while (running(pid) && timer.elapsed() < 20000) {
                if (readFile(marker, 128) == version.toUtf8()) {
                    saveResult(result, "installed", version);
                    return 0;
                }
                QThread::msleep(100);
            }
            if (running(pid)) {
                stop(pid);
                if (!waitForExit(pid, 5000)) {
                    transaction.setAutoRemove(false);
                    return fail();
                }
            }
        }
    }

    if ((QFileInfo::exists(root.path()) && !QDir().rename(root.path(), transaction.filePath(QStringLiteral("failed"))))
        || !QDir().rename(backup, root.path())) {
        transaction.setAutoRemove(false);
        return fail();
    }
#ifdef Q_OS_WIN
    if (installer) {
        QSettings uninstall(registration, QSettings::Registry64Format);
        for (const auto &key : uninstall.allKeys()) {
            if (!uninstallValues.contains(key))
                uninstall.remove(key);
        }
        for (auto it = uninstallValues.cbegin(); it != uninstallValues.cend(); ++it)
            uninstall.setValue(it.key(), it.value());
        uninstall.sync();
        if (uninstall.status() != QSettings::NoError) {
            transaction.setAutoRemove(false);
            return fail();
        }
    }
#endif
    saveResult(result, "rolled-back", version);
    restart();
    return 1;
}
