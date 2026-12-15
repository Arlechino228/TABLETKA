#pragma once
#include <QThread>
#include <QTimer>
#include <QVariantMap>
class MediaService : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    QThread thread;
    QObject *worker=new QObject;
    QTimer tick;
    QVariantMap snapshot;
    bool pending=false, observing=false;
public:
    MediaService();
    ~MediaService();
    QVariantMap data() const {return snapshot;}
    Q_INVOKABLE void enable(bool active,bool visible);
    Q_INVOKABLE void command(QString action,double value=0);
signals:
    void changed();
};
