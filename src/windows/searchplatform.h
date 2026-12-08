#pragma once

#include <QVariantList>
#include <atomic>

namespace WindowsSearch {
QVariantList applications(const std::atomic_bool &cancel);
QStringList indexedFiles(const QString &name, const QStringList &roots, int limit, const std::atomic_bool &cancel);
bool launch(const QString &id);
bool openSettings(const QString &page);
}
