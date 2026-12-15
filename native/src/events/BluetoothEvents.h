#pragma once
#include "EventManager.h"
#include <memory>
class BluetoothEvents:public QObject {
    EventManager &events;
    struct Watch;
    std::unique_ptr<Watch> classic,le;
public:
    BluetoothEvents(EventManager &e,bool enabled);
    ~BluetoothEvents();
};
