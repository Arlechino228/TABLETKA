#pragma once
#include <QObject>
#include <QWindow>
#include <QScreen>
#include <QTimer>
#include <QAbstractNativeEventFilter>
#include "../performance/PerformanceManager.h"

class Desktop : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT
    Q_PROPERTY(bool suspended READ suspended NOTIFY changed)
    Q_PROPERTY(bool motion READ motion NOTIFY changed)
    Q_PROPERTY(QString clock READ clock NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)
    Q_PROPERTY(bool autostart READ autostart WRITE setAutostart NOTIFY startupChanged)
    Q_PROPERTY(bool shortcut READ shortcut NOTIFY shortcutChanged)
    Q_PROPERTY(QVariantMap foregroundInfo READ foregroundInfo NOTIFY foregroundChanged)
    QVariantMap info;
    QStringList extraBrowsers;
    bool game=false;
    QTimer fallback;
    PerformanceManager policy;
    QTimer minute,ambient,sleepDelay;
    bool deep=false;
    quint64 lastCpu=0,lastTick=0;
    bool hidden=false, active=false, registered=false;
    void *foreground=nullptr, *resize=nullptr;
public:
    void inspectWindow(WId handle);
    QVariantMap foregroundInfo() const { return info; }
    Q_INVOKABLE void browsers(QStringList names);
    Q_INVOKABLE void presentation(bool peek,bool concealed);
    Q_INVOKABLE void passInput(QWindow *window,bool enabled);
    Q_INVOKABLE void silhouette(QWindow *window);
    Q_INVOKABLE bool pointerIn(QRect bounds) const;
    Q_INVOKABLE void restore();
    explicit Desktop(bool test);
    ~Desktop();
    bool nativeEventFilter(const QByteArray&,void*,qintptr*) override;
    bool suspended() const { return policy.sleeping(policy.state); }
    bool motion() const { return policy.animate(); }
    bool autostart() const;
    void setAutostart(bool enabled);
    Q_INVOKABLE void restoreKey(int index);
    bool shortcut() const { return registered; }
    QString clock() const;
    QString status() const;
    Q_INVOKABLE QVariantMap calendar(int offset) const;
    Q_INVOKABLE QString stamp(double seconds) const;
    Q_INVOKABLE QString resources();
    Q_INVOKABLE QString activity(bool settings,bool music,bool weather,bool character) const;
    Q_INVOKABLE void scheduleAmbient(int ms);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void place(QWindow *window, QRect bounds, double radius, bool split);
    Q_INVOKABLE int effectLimit(bool pauseGaming) const {return policy.effectLimit(pauseGaming);}
    Q_INVOKABLE int battery() const;
    Q_INVOKABLE QVariantMap power() const;
    Q_INVOKABLE void position(QWindow *window,QWindow *anchor);
    Q_INVOKABLE void configureComposition(QWindow *window);
    Q_INVOKABLE bool underPointer(QWindow *window) const;
    Q_INVOKABLE bool pressed() const;
    Q_INVOKABLE void configure(bool expanded,int profile);
    Q_INVOKABLE void toggle();
signals:
    void foregroundChanged();
    void restored();
    void shortcutChanged();
    void changed();
    void preferences();
    void startupChanged();
    void pulse();
    void clockReset();
};






