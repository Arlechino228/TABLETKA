#pragma once
#include <QAbstractNativeEventFilter>
#include <QWindow>
#include "EventManager.h"
class ChargingEventService:public QObject,public QAbstractNativeEventFilter {
    Q_OBJECT
    Q_PROPERTY(int percent READ percent NOTIFY changed)
    Q_PROPERTY(bool charging READ charging NOTIFY changed)
    EventManager &events;
    int level=-1,ac=-1;
    bool filling=false;
    QList<void*> registrations;
    void update(bool initial);
public:
    explicit ChargingEventService(EventManager &manager);
    ~ChargingEventService();
    void watch(QWindow *window);
    int percent() const {return level;}
    bool charging() const {return filling;}
    bool nativeEventFilter(const QByteArray&,void*,qintptr*) override;
signals:
    void changed();
};
