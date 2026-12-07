#include "linuxupdate.h"
#include "updateproduct.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QSysInfo>
#include <archive.h>
#include <archive_entry.h>
#include <memory>
#include <unistd.h>

namespace LinuxUpdate {
QString localExecutable()
{
    return QDir::home().filePath(QStringLiteral(".local/bin/dynamic-island"));
}

QString helperPath()
{
    return QDir::home().filePath(QStringLiteral(".local/bin/tabletka-update-helper"));
}

QString stateDirectory()
{
    return QDir(QFileInfo(localExecutable()).absolutePath()).filePath(QStringLiteral(".tabletka-update"));
}

QString pendingPath()
{
    return QDir(stateDirectory()).filePath(QStringLiteral("pending.json"));
}

QString compatibleAbi()
{
    const auto distro = QSysInfo::productType();
    if (distro != QStringLiteral(TABLETKA_UPDATE_DISTRO)
        || (distro != QStringLiteral("manjaro") && distro != QStringLiteral("arch")))
        return {};
    return QStringLiteral(TABLETKA_UPDATE_ABI);
}

QString installMode(const QString &executable)
{
    const QFileInfo target(executable);
    const QFileInfo helper(helperPath());
    const QFileInfo parent(target.absolutePath());
    if (geteuid() == 0 || target.absoluteFilePath() != localExecutable()
        || target.canonicalFilePath() != localExecutable() || !target.isFile() || !target.isExecutable()
        || target.ownerId() != geteuid() || parent.ownerId() != geteuid() || !parent.isWritable()
        || helper.canonicalFilePath() != helperPath() || !helper.isFile() || !helper.isExecutable()
        || helper.ownerId() != geteuid())
        return {};
    return QStringLiteral("local-desktop");
}

bool recoverBeforeStartup(const QStringList &arguments)
{
    if (installMode(arguments.value(0)).isEmpty() || !QFileInfo::exists(pendingPath())
        || arguments.contains(QStringLiteral("--update-health")))
        return false;
    if (!QProcess::startDetached(helperPath(), {QStringLiteral("recover")}))
        qCritical("TABLETKA pending update: could not start the recovery helper");
    return true;
}

void acknowledgeStartup(const QStringList &arguments)
{
    const auto index = arguments.indexOf(QStringLiteral("--update-health"));
    if (index < 0 || arguments.value(index + 1) != QStringLiteral(TABLETKA_VERSION)
        || installMode(arguments.value(0)).isEmpty() || !QFileInfo::exists(pendingPath()))
        return;
    QFile journal(pendingPath());
    if (!journal.open(QIODevice::ReadOnly) || journal.size() > 4096
        || QJsonDocument::fromJson(journal.readAll()).object().value("version").toString() != QStringLiteral(TABLETKA_VERSION))
        return;
    const auto marker = QDir(stateDirectory()).filePath(QStringLiteral("healthy"));
    QSaveFile file(marker);
    if (file.open(QIODevice::WriteOnly) && file.write(TABLETKA_VERSION) == qstrlen(TABLETKA_VERSION))
        file.commit();
}

bool extractExecutable(const QString &path, const QString &target)
{
    // Based on the Windows branch archive reader, restricted to one installed file.
    const std::unique_ptr<archive, decltype(&archive_read_free)> input(archive_read_new(), archive_read_free);
    if (!input)
        return false;
    archive_read_support_filter_gzip(input.get());
    archive_read_support_format_tar(input.get());
    if (archive_read_open_filename(input.get(), QFile::encodeName(path).constData(), 64 * 1024) != ARCHIVE_OK)
        return false;

    const QString wanted = QStringLiteral("TABLETKA/dynamic-island");
    QSet<QString> seen;
    qint64 total = 0;
    archive_entry *entry = nullptr;
    int status;
    QSaveFile output(target);
    while ((status = archive_read_next_header(input.get(), &entry)) == ARCHIVE_OK) {
        const auto raw = archive_entry_pathname_utf8(entry);
        if (!raw || archive_entry_symlink(entry) || archive_entry_hardlink(entry))
            return false;
        QString name = QString::fromUtf8(raw);
        if (name.endsWith('/'))
            name.chop(1);
        if (seen.contains(name) || seen.size() >= 4)
            return false;
        seen.insert(name);
        const auto type = archive_entry_filetype(entry);
        if (name == QStringLiteral("TABLETKA") && type == AE_IFDIR)
            continue;
        if (type != AE_IFREG || (name != wanted && name != QStringLiteral("TABLETKA/LICENSE")
                                 && name != QStringLiteral("TABLETKA/VERSION")))
            return false;
        const auto size = archive_entry_size(entry);
        if (size <= 0 || size > 256LL * 1024 * 1024 - total)
            return false;
        total += size;
        if (name == wanted) {
            if (!(archive_entry_perm(entry) & 0100) || !output.open(QIODevice::WriteOnly)
                || !output.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner))
                return false;
        }
        QByteArray buffer(65536, Qt::Uninitialized);
        qint64 written = 0;
        for (;;) {
            const auto count = archive_read_data(input.get(), buffer.data(), buffer.size());
            if (!count)
                break;
            if (count < 0 || count > size - written || (name == wanted && output.write(buffer.constData(), count) != count))
                return false;
            written += count;
        }
        if (written != size)
            return false;
    }
    return status == ARCHIVE_EOF && seen.contains(wanted) && output.commit();
}
}
