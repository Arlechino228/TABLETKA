#pragma once
#include "EventManager.h"
#include <QAbstractNativeEventFilter>
#include <QWindow>
#include <memory>
class DeviceEventService:public QObject,public QAbstractNativeEventFilter {
    Q_OBJECT
    EventManager &events;
    struct Native;
    std::unique_ptr<Native> native;
public:
    explicit DeviceEventService(EventManager &manager);
    ~DeviceEventService();
    void volume(int level,bool mute);
    void watch(QWindow *window);
    bool nativeEventFilter(const QByteArray&,void*,qintptr*) override;
signals:
    void outputChanged();
    void connectivityChanged();
};
