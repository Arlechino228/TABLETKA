#include "appupdater.h"
#include "linuxupdate.h"
#include <QCoreApplication>
#include <QSysInfo>

UpdateTarget LinuxUpdate::target(const QString &executable)
{
    const auto mode = installMode(executable);
    UpdateTarget target{mode, Update::packageName(),
        mode.isEmpty() ? QCoreApplication::translate("AppUpdater", "External, package-managed or build-tree installation")
                       : QCoreApplication::translate("AppUpdater", "Local CMake Desktop installation"),
        stateDirectory(), helperPath(), {}};
    if (!compatibleAbi().isEmpty() && QSysInfo::currentCpuArchitecture() == QStringLiteral("x86_64")) {
        target.compatiblePackage = [](const QByteArray &manifest, const QString &version, const QString &tag) {
            return Update::linuxPackage(manifest, version, tag, QSysInfo::currentCpuArchitecture(), compatibleAbi());
        };
    }
    return target;
}
