#pragma once

#include <QByteArray>
#include <QStringList>
#include <QUrl>
#include <QJsonArray>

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
QString packageName();
QStringList releaseCandidates(const QJsonArray &releases, int channel, const QString &asset);
QString selectRelease(const QJsonArray &releases, const Version &current, int channel, const QString &asset);
QUrl assetUrl(const QString &tag, const QString &name);
bool eligible(const Version &candidate, const Version &current, int channel);
Package linuxPackage(const QByteArray &manifest, const QString &version, const QString &tag,
                     const QString &architecture, const QString &abi);
}
