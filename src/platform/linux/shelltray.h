#pragma once

#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

class ShellTray : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)

public:
    explicit ShellTray(QObject *parent = nullptr);
    bool active() const { return m_active; }
    void setActive(bool active);
    QVariantList items() const { return m_items; }
    Q_INVOKABLE void activate(const QString &item, int x, int y, bool menu);

Q_SIGNALS:
    void activeChanged();
    void itemsChanged();

private Q_SLOTS:
    void refresh();
    void scheduleRefresh();

private:
    bool m_active = false;
    bool m_refreshQueued = false;
    quint64 m_generation = 0;
    QVariantList m_items;
};
