#include "windowsupdatetarget.h"

#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QScopeGuard>
#include <QStandardPaths>

UpdateTarget windowsUpdateTarget()
{
    const QDir application(QCoreApplication::applicationDirPath());
    const auto mode = Update::installMode(application.path());
    const auto helper = QStringLiteral("tabletka-update-helper.exe");
    const auto state = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    const auto installation = mode == QStringLiteral("inno")
        ? QObject::tr("Inno Setup installation")
        : mode == QStringLiteral("portable") ? QObject::tr("Portable installation")
                                             : QObject::tr("External or build-tree installation");
    UpdateTarget target{QFileInfo::exists(application.filePath(helper)) ? mode : QString{},
                        Update::packageName(mode), installation, state, {}, {}, {}};
    if (!target.asset.isEmpty()) {
        target.compatiblePackage = [mode](const QByteArray &manifest, const QString &version, const QString &) {
            return Update::windowsPackage(manifest, version, mode.isEmpty() ? QStringLiteral("portable") : mode);
        };
    }
    target.start = [application, mode, helper, state](const QString &action, const QString &directory,
                                                      const QString &version, const QString &, int) {
        if (action != QStringLiteral("install") || directory.isEmpty() || !QDir().mkpath(state))
            return false;
        const QDir stage(directory);
        QStringList staged;
        auto cleanup = qScopeGuard([&staged] {
            for (const auto &file : staged)
                QFile::remove(file);
        });
        for (const auto &dll : application.entryList({QStringLiteral("*.dll")}, QDir::Files)) {
            if (!QFile::copy(application.filePath(dll), stage.filePath(dll)))
                return false;
            staged.append(stage.filePath(dll));
        }
        const auto stagedHelper = stage.filePath(helper);
        if (!QFile::copy(application.filePath(helper), stagedHelper))
            return false;
        staged.append(stagedHelper);
        if (!QProcess::startDetached(stagedHelper,
            {QCoreApplication::applicationFilePath(), QString::number(QCoreApplication::applicationPid()),
             mode, version, QDir(state).filePath(QStringLiteral("update-result.txt"))}, directory))
            return false;
        cleanup.dismiss();
        return true;
    };
    return target;
}
