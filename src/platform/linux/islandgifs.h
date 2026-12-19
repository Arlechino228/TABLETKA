#pragma once

#include <QObject>
#include <QUrl>
#include <QVariantMap>
#include <qqmlintegration.h>

class IslandGifs : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    using QObject::QObject;

    bool busy() const { return m_busy; }
    Q_INVOKABLE void importFile(const QUrl &source);
    Q_INVOKABLE QUrl source(const QString &asset) const;
    static QVariantMap importLocal(const QUrl &source, const QString &directory);

signals:
    void busyChanged();
    void imported(const QString &asset, const QString &error);

private:
    bool m_busy = false;
};
