#pragma once
#include "EventManager.h"
#include <QSettings>
#include <memory>
class NotificationService:public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool connected READ connected NOTIFY changed)
    Q_PROPERTY(int unread READ unread NOTIFY changed)
    Q_PROPERTY(QStringList apps READ apps NOTIFY changed)
    Q_PROPERTY(QVariantList items READ items NOTIFY changed)
    Q_PROPERTY(QStringList blocked READ blocked NOTIFY changed)
    struct Native;
    EventManager &events;
    QSettings settings;
    QStringList excluded=settings.value("excludedApps").toStringList();
    std::unique_ptr<Native> native;
    QVariantList history;
    QString message;
    bool listening=false,hidden=true,dnd=false,viewing=false;
    QTimer reconcile;
    quint64 generation=0;
    bool fetching=false;
    void refresh();
    void subscribe();
    void receive(unsigned id);
public:
    explicit NotificationService(EventManager &e);
    ~NotificationService();
    bool connected() const {return listening;}
    QString status() const {return message;}
    QStringList blocked() const {return excluded;}
    int unread() const;
    QStringList apps() const;
    QVariantList items() const;
    Q_INVOKABLE void request();
    Q_INVOKABLE void disconnectListener();
    Q_INVOKABLE void configure(bool privateMode,bool quiet,bool open);
    Q_INVOKABLE void block(QString app);
    Q_INVOKABLE void clear(QString app);
signals:
    void changed();
};
