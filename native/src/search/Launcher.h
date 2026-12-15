#pragma once
#include <QFutureWatcher>
#include <QSettings>
class Launcher:public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList results READ results NOTIFY changed)
    QSettings store;
    QStringList pins=store.value("favorites").toStringList(),recent=store.value("recent").toStringList();
    QVariantList catalog,filtered;
    QFutureWatcher<QVariantList> scan;
    QString query;
    int group=0;
    bool started=false;
    void filter();
public:
    Launcher();
    QVariantList results() const {return filtered;}
    Q_INVOKABLE void search(QString text,int category,bool test);
    Q_INVOKABLE bool open(int index);
    Q_INVOKABLE void pin(int index);
signals:
    void changed();
};
