#pragma once

#include <QByteArray>
#include <QStringList>

namespace Update {
struct Version {
    QStringList core;
    QStringList pre;
    static Version parse(QString text);
    bool valid() const { return core.size() == 3; }
    int compare(const Version &other) const;
    int channel() const;
};

struct Package {
    QByteArray digest;
    qint64 size = 0;
};

bool verifySignature(const QByteArray &manifest, const QByteArray &signature, const QByteArray &key);
Package package(const QByteArray &manifest, const QString &version, const QString &name);
bool verifyFile(const QString &path, const Package &expected);
QString packageName(const QString &mode);
QString installMode(const QString &directory);
void acknowledgeStartup();
}
