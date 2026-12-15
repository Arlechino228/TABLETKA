#pragma once
#include <QTimer>
#include <QFutureWatcher>
#include <QVariantMap>
class PowerService:public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(QVariantList history READ history NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY actionChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY actionChanged)
    QTimer timer;
    QFutureWatcher<QVariantMap> reader;
    QFutureWatcher<QString> operation;
    QVariantMap stats;
    QVariantList samples;
    QString feedback;
    bool executing=false,testing;
    void sample();
public:
    explicit PowerService(bool test);
    QVariantMap data() const {return stats;}
    QVariantList history() const {return samples;}
    QString message() const {return feedback;}
    bool busy() const {return executing;}
    Q_INVOKABLE void monitor(bool visible,int seconds);
    Q_INVOKABLE void execute(int action);
signals:
    void changed();
    void actionChanged();
};
