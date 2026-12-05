#pragma once

#include <QString>
#include <QVariantMap>

namespace CpuPolicy {
inline const QString systemRoot = QStringLiteral("/sys/devices/system/cpu/cpufreq");
QVariantMap read(const QString &root = systemRoot);
// The root is injectable for tests. The installed helper always uses systemRoot.
QString apply(const QString &root, const QVariantMap &values, bool checkWritable = true);
}
