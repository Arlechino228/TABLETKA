#pragma once
#include <QObject>
#include <QNetworkAccessManager>
#include <QUrl>
#include <QMap>
#include <QVariantList>
class LyricsService:public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList lines READ lines NOTIFY changed)
    Q_PROPERTY(bool timed READ timed NOTIFY changed)
    Q_PROPERTY(QString message READ message NOTIFY changed)
    QString key,path,notice;
    QNetworkAccessManager network;
    QNetworkReply *pending=nullptr;
    void lookup(QString title,QString artist);
    QStringList text;
    QList<qint64> times;
    bool read(QString file);
public:
    QStringList lines() const {return text;}
    bool timed() const {return !times.isEmpty();}
    QString message() const {return notice;}
    Q_INVOKABLE int line(double seconds) const;
    Q_INVOKABLE void track(QString title,QString artist);
    Q_INVOKABLE void suspend();
    Q_INVOKABLE void load(QUrl url);
    void parse(QString content);
signals:
    void changed();
};
