#pragma once
#include <QObject>
#include <QThread>
#include <QTimer>
#include <QVariantMap>
#include <functional>
#include "../events/Dispatch.h"

struct Backend {
    std::function<void()> changed;
    virtual QVariantMap run(bool active,bool details,QString command,QVariantMap args)=0;
    virtual ~Backend()=default;
};
Backend *networkBackend();
Backend *bluetoothBackend();
Backend *mixerBackend();

class NativePanel: public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY updated)
    Q_PROPERTY(bool busy READ busy NOTIFY updated)
    Q_PROPERTY(QString message READ message NOTIFY updated)
    QThread thread;
    QObject *worker=new QObject;
    Backend *backend;
    QTimer debounce,timeout;
    bool active=false,details=false;
    int pending=0,epoch=0;
    QVariantMap snapshot;
    QString status;
    std::shared_ptr<Dispatch<NativePanel>> sink=std::make_shared<Dispatch<NativePanel>>(this);
    void submit(QString command={},QVariantMap args={});
public:
    explicit NativePanel(Backend *impl);
    ~NativePanel();
    QVariantMap data() const {return snapshot;}
    bool busy() const {return pending>0;}
    QString message() const {return status;}
    Q_INVOKABLE void configure(bool open,bool expanded);
    Q_INVOKABLE void act(QString command,QVariantMap args={});
    Q_INVOKABLE void permission(QString kind);
    void refresh();
signals:
    void updated();
};
