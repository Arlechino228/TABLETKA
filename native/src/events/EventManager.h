#pragma once
#include <QTimer>
#include <QElapsedTimer>
#include <QVariantMap>
class EventManager:public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap current READ current NOTIFY changed)
    QTimer locks;
    int enabledLocks=0,previous=0;
    QTimer expiry;
    QElapsedTimer clock;
    QVariantMap active;
    QList<QVariantMap> queue;
    QHash<QString,qint64> seen;
    bool paused=false,defer=false;
    int duration=3500,priorityMode=0;
    void advance();
public:
    EventManager();
    Q_INVOKABLE void watchLocks(int mask);
    QVariantMap current() const { return active; }
    void post(QString type,QString text,int priority=1,QString icon="bell",uint toast=0);
    Q_INVOKABLE void configure(bool suspended,bool keep,int ms,int priority);
    Q_INVOKABLE void clear(QString type);
signals:
    void changed();
};
