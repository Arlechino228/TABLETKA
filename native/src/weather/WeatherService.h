#pragma once
#include <QNetworkAccessManager>
#include <QSettings>
#include <QTimer>
#include <QFutureWatcher>
class WeatherService:public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(bool confirmed READ confirmed NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(QVariantList cities READ cities NOTIFY changed)
    Q_PROPERTY(bool automatic READ automatic NOTIFY changed)
    Q_PROPERTY(QString location READ location NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    QSettings store;
    QNetworkAccessManager net;
    QNetworkReply *request=nullptr;
    QFutureWatcher<QVariantMap> gps;
    QTimer timer,validity;
    bool useGps=store.value("autoWeather",false).toBool();
    QVariantMap cache=store.value("forecastV2").toMap();
    QVariantMap city=useGps?QVariantMap{}:store.value("city").toMap();
    QVariantList results;
    QString message;
    bool paused=true;
    qint64 lastFix=0;
    void fetch(QUrl url,bool search);
    void update(bool force=false);
    void locate();
    void fail(QString reason);
    void cancel();
public:
    WeatherService();
    bool confirmed() const;
    QVariantMap data() const {return cache;}
    QVariantList cities() const {return results;}
    QString status() const {return message;}
    bool automatic() const {return useGps;}
    bool busy() const {return request || gps.isRunning();}
    QString location() const {return useGps?"Current location":city.value("name").toString();}
    Q_INVOKABLE void search(QString name);
    Q_INVOKABLE void setAutomatic(bool enabled);
    Q_INVOKABLE void select(QVariantMap place);
    Q_INVOKABLE void suspend(bool pause);
    Q_INVOKABLE void refresh();
signals:
    void changed();
};
