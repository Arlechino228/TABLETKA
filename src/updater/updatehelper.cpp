#include "linuxupdate.h"
#include "updateproduct.h"
#include "updateverification.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QProcess>
#include <QSaveFile>
#include <QSysInfo>
#include <QStandardPaths>
#include <cerrno>
#include <climits>
#include <QThread>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace {
QByteArray read(const QString &path, qint64 limit)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const auto bytes = file.read(limit + 1);
    return bytes.size() <= limit ? bytes : QByteArray{};
}

bool syncDirectory(const QString &path)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_DIRECTORY | O_RDONLY | O_CLOEXEC);
    if (fd < 0)
        return false;
    const bool success = ::fsync(fd) == 0;
    ::close(fd);
    return success;
}

bool save(const QString &path, const QByteArray &data)
{
    QSaveFile file(path);
    return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.commit()
        && syncDirectory(QFileInfo(path).absolutePath());
}

bool replace(const QString &from, const QString &to)
{
    if (::rename(QFile::encodeName(from).constData(), QFile::encodeName(to).constData()) != 0)
        return false;
    // Keep rename result separate from durability: recovery sees the same journal either way.
    syncDirectory(QFileInfo(from).absolutePath());
    syncDirectory(QFileInfo(to).absolutePath());
    return true;
}

bool backup(const QString &from, const QString &to)
{
    return ::link(QFile::encodeName(from).constData(), QFile::encodeName(to).constData()) == 0
        && syncDirectory(QFileInfo(to).absolutePath());
}

class ProcessHandle
{
public:
    explicit ProcessHandle(qint64 pid)
        : m_fd(pid > 0 && pid <= INT_MAX ? int(::syscall(SYS_pidfd_open, pid_t(pid), 0)) : -1) {}
    ~ProcessHandle() { if (m_fd >= 0) ::close(m_fd); }
    bool valid() const { return m_fd >= 0; }
    bool exited(int ms) const
    {
        pollfd fd{m_fd, POLLIN, 0};
        return m_fd >= 0 && ::poll(&fd, 1, ms) == 1;
    }
    void stop() const
    {
        if (m_fd >= 0)
            ::syscall(SYS_pidfd_send_signal, m_fd, SIGKILL, nullptr, 0);
    }
private:
    int m_fd;
};

QString executableVersion(const QString &path)
{
    QProcess process;
    process.start(path, {QStringLiteral("--version")});
    if (!process.waitForFinished(4000) || process.exitCode() != 0 || process.exitStatus() != QProcess::NormalExit)
        return {};
    const auto version = QString::fromUtf8(process.readAllStandardOutput()).trimmed();
    return Update::Version::parse(version).valid() ? version : QString{};
}

void record(const QDir &state, const QString &outcome, const QString &version, const QString &details)
{
    const auto history = state.filePath("history.json");
    QJsonArray rows = QJsonDocument::fromJson(read(history, 65536)).array();
    while (rows.size() >= 20)
        rows.removeFirst();
    rows.append(QJsonObject{{"status", outcome}, {"version", version}, {"details", details},
                            {"date", QDateTime::currentDateTimeUtc().toString(Qt::ISODate)}});
    save(history, QJsonDocument(rows).toJson(QJsonDocument::Compact));
}

bool packageManagerOwns(const QString &path)
{
    for (const auto &manager : {qMakePair(QStringLiteral("pacman"), QStringList{"-Qoq", "--"}),
                               qMakePair(QStringLiteral("dpkg-query"), QStringList{"-S", "--"}),
                               qMakePair(QStringLiteral("rpm"), QStringList{"-qf", "--"})}) {
        const auto executable = QStandardPaths::findExecutable(manager.first);
        if (executable.isEmpty())
            continue;
        QProcess query;
        query.start(executable, manager.second + QStringList{path});
        if (!query.waitForFinished(4000) || query.exitStatus() != QProcess::NormalExit
            || query.exitCode() == 0)
            return true;
    }
    return false;
}

class Transaction
{
public:
    const QString app = LinuxUpdate::localExecutable();
    const QDir state{LinuxUpdate::stateDirectory()};
    const QString old = state.filePath("backup");
    const QString next = state.filePath("candidate");
    const QString previous = state.filePath("previous");
    const QString health = state.filePath("healthy");
    const QString pending = LinuxUpdate::pendingPath();

    bool prepareState()
    {
        if (LinuxUpdate::installMode(app).isEmpty())
            return false;
        const QByteArray path = QFile::encodeName(state.absolutePath());
        if (::mkdir(path.constData(), 0700) != 0 && errno != EEXIST)
            return false;
        struct stat info{};
        return ::lstat(path.constData(), &info) == 0 && S_ISDIR(info.st_mode)
            && info.st_uid == geteuid() && !(info.st_mode & 0077);
    }

    bool finalize(const QString &version, const QString &action, bool healthy)
    {
        if (healthy && QFileInfo::exists(old) && !replace(old, previous))
            return false;
        if (!healthy && QFileInfo::exists(old)) {
            const QFileInfo current(app);
            const QFileInfo backupInfo(old);
            // rename of two names for the same inode is a no-op on Linux.
            struct stat a{}, b{};
            if (::stat(QFile::encodeName(current.filePath()).constData(), &a) == 0
                && ::stat(QFile::encodeName(backupInfo.filePath()).constData(), &b) == 0
                && a.st_dev == b.st_dev && a.st_ino == b.st_ino) {
                if (!QFile::remove(old))
                    return false;
            } else if (!replace(old, app)) {
                return false;
            }
        }
        if (!QFile::remove(pending))
            return false;
        syncDirectory(state.absolutePath());
        QFile::remove(next);
        QFile::remove(health);
        record(state, healthy ? action : QStringLiteral("reverted"), version,
               healthy ? QString{} : QStringLiteral("Installation was interrupted or the new process did not acknowledge startup."));
        return true;
    }

    bool isCandidateProcess(qint64 pid) const
    {
        if (pid <= 0 || pid > INT_MAX)
            return false;
        const QString process = QStringLiteral("/proc/%1/exe").arg(pid);
        struct stat running{}, candidate{};
        return ::stat(QFile::encodeName(process).constData(), &running) == 0
            && ::stat(QFile::encodeName(app).constData(), &candidate) == 0
            && running.st_dev == candidate.st_dev && running.st_ino == candidate.st_ino;
    }

    bool recover()
    {
        if (!QFileInfo::exists(pending))
            return true;
        const auto data = QJsonDocument::fromJson(read(pending, 4096)).object();
        const auto version = data.value("version").toString();
        if (!Update::Version::parse(version).valid())
            return false;
        const bool healthy = read(health, 256) == version.toUtf8();
        const qint64 pid = data.value("pid").toInteger();
        if (!healthy && isCandidateProcess(pid)) {
            ProcessHandle child(pid);
            if (child.valid() && isCandidateProcess(pid)) {
                child.stop();
                if (!child.exited(5000))
                    return false;
            }
        }
        return finalize(version, data.value("action").toString(), healthy);
    }

    bool apply(const QString &version, const QString &action)
    {
        QFile::remove(old);
        QFile::remove(health);
        QJsonObject journal{{"version", version}, {"action", action}};
        if (!backup(app, old) || !save(pending, QJsonDocument(journal).toJson()))
            return false;
        if (!replace(next, app)) {
            finalize(version, action, false);
            return false;
        }
        qint64 pid = 0;
        if (QProcess::startDetached(app, {"--update-health", version}, QFileInfo(app).absolutePath(), &pid)) {
            ProcessHandle child(pid);
            journal.insert("pid", pid);
            if (!save(pending, QJsonDocument(journal).toJson())) {
                child.stop();
                if (!child.valid() || child.exited(5000))
                    finalize(version, action, false);
                return false;
            }
            QElapsedTimer timeout;
            timeout.start();
            while (timeout.elapsed() < 15000 && !child.exited(100)) {
                if (!child.valid())
                    QThread::msleep(100);
                if (read(health, 256) == version.toUtf8())
                    return finalize(version, action, true);
            }
            child.stop();
            if (child.valid() && !child.exited(5000))
                return false;
        }
        finalize(version, action, false);
        return false;
    }
};
}

int main(int argc, char **argv)
{
    QCoreApplication application(argc, argv);
    const auto args = application.arguments();
    const auto action = args.value(1);
    Transaction tx;
    if (!tx.prepareState())
        return 1;
    QLockFile lock(tx.state.filePath("transaction.lock"));
    lock.setStaleLockTime(0);
    if (!lock.tryLock(0))
        return 1;

    const auto restart = [&] { QProcess::startDetached(tx.app, {}); };
    if (action == "recover") {
        if (!tx.recover())
            return 1;
        restart();
        return 0;
    }
    if ((action != "install" && action != "rollback") || QFileInfo::exists(tx.pending))
        return 1;

    ProcessHandle caller(args.value(2).toLongLong());
    if (packageManagerOwns(tx.app)) {
        record(tx.state, "failed", {}, "An installed package owns the executable or the package database did not respond.");
        if (!caller.valid() || caller.exited(30000))
            restart();
        return 1;
    }
    const QDir stage(args.value(3));
    const auto version = args.value(4);
    const auto tag = args.value(5);
    const auto tagVersion = tag.startsWith('v') ? tag.mid(1) : tag;
    const int selectedChannel = args.value(6).toInt();
    QFile::remove(tx.next);
    bool prepared = false;
    QString candidate = version;
    const auto current = Update::Version::parse(executableVersion(tx.app));
    if (action == "install") {
        const QByteArray manifest = read(stage.filePath("TABLETKA-update.json"), 65536);
        const QByteArray signature = read(stage.filePath("TABLETKA-update.sig"), 64);
        const auto archive = stage.filePath(Update::packageName());
        const auto key = QByteArray::fromHex(QByteArrayLiteral(TABLETKA_UPDATE_KEY));
        const auto package = Update::linuxPackage(manifest, version, tag, QSysInfo::currentCpuArchitecture(), LinuxUpdate::compatibleAbi());
        prepared = tagVersion == version && selectedChannel >= 0 && selectedChannel <= 2
            && Update::eligible(Update::Version::parse(version), current, selectedChannel)
            && Update::verifySignature(manifest, signature, key) && Update::verifyFile(archive, package)
            && LinuxUpdate::extractExecutable(archive, tx.next);
        // Only delete the files we use in a caller-owned temporary staging directory.
        const QFileInfo dir(stage.absolutePath());
        if (!dir.isSymLink() && dir.ownerId() == geteuid() && dir.fileName().startsWith("tabletka-download-")
            && dir.absolutePath() == QDir::tempPath()) {
            for (const auto &name : {Update::packageName(), QStringLiteral("TABLETKA-update.json"), QStringLiteral("TABLETKA-update.sig")})
                QFile::remove(stage.filePath(name));
            QDir().rmdir(stage.absolutePath());
        }
    } else if (current.valid() && QFileInfo(tx.previous).isExecutable() && !QFileInfo(tx.previous).isSymLink()) {
        candidate = executableVersion(tx.previous);
        prepared = !candidate.isEmpty() && backup(tx.previous, tx.next);
    }

    if (!caller.exited(30000) && caller.valid()) {
        QFile::remove(tx.next);
        record(tx.state, "failed", candidate, "TABLETKA did not exit in time.");
        return 1;
    }
    if (!prepared) {
        QFile::remove(tx.next);
        record(tx.state, "failed", candidate, "Signature, compatibility or local preparation was rejected.");
        restart();
        return 1;
    }
    if (tx.apply(candidate, action == "install" ? "installed" : "restored"))
        return 0;
    record(tx.state, "failed", candidate, "The installation did not complete.");
    if (!QFileInfo::exists(tx.pending))
        restart();
    return 1;
}
