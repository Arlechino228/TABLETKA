#pragma once

#include <QString>

struct UpdateTarget;

namespace LinuxUpdate {
UpdateTarget target(const QString &executable);
QString localExecutable();
QString helperPath();
QString stateDirectory();
QString compatibleAbi();
QString installMode(const QString &executable);
QString pendingPath();
bool recoverBeforeStartup(const QStringList &arguments);
void acknowledgeStartup(const QStringList &arguments);
bool extractExecutable(const QString &archive, const QString &target);
}
