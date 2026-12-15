#pragma once
#include <QObject>
#include <memory>
#include <mutex>

// Serialize native callbacks onto the owner's Qt thread. Drop callbacks after teardown.
template<class T> struct Dispatch {
    T *owner;
    std::mutex guard;
    explicit Dispatch(T *target):owner(target){}
    void close(){std::lock_guard lock(guard); owner=nullptr;}
    template<class F> void send(F f){
        std::lock_guard lock(guard);
        if(owner) QMetaObject::invokeMethod(owner,[p=owner,f]{f(*p);},Qt::QueuedConnection);
    }
};
