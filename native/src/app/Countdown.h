#pragma once
#include <QTimer>
#include <QDateTime>
#include <QElapsedTimer>

class Countdown : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool pomodoro READ pomodoro NOTIFY changed)
    Q_PROPERTY(QString phase READ phase NOTIFY changed)
    bool cycle=false,rest=false;
    int sessions=0;
    Q_PROPERTY(int remaining READ remaining NOTIFY changed)
    Q_PROPERTY(int duration READ duration NOTIFY changed)
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(QString end READ end NOTIFY changed)
    QElapsedTimer clock;
    QTimer alarm, repaint;
    int total=0;
    qint64 left=0;
    qint64 milliseconds() const { return qMax<qint64>(0,left-(running()?clock.elapsed():0)); }
public:
    Countdown(){
        alarm.setSingleShot(true);
        alarm.setTimerType(Qt::PreciseTimer);
        connect(&alarm,&QTimer::timeout,this,[this]{
            if(cycle){
                rest=!rest;
                if(rest) ++sessions;
                begin(rest ? (sessions%4==0 ? 15 : 5) : 25);
            } else reset();
            emit finished();
        });
        connect(&repaint,&QTimer::timeout,this,&Countdown::changed);
    }
    bool running() const {return alarm.isActive();}
    int duration() const {return total;}
    int remaining() const {return int((milliseconds()+999)/1000);}
    QString end() const {return QDateTime::currentDateTime().addMSecs(milliseconds()).toString("HH:mm");}
    Q_INVOKABLE void display(bool visible){
        if(visible && running()) repaint.start(1000);
        else repaint.stop();
    }
    bool pomodoro() const {return cycle;}
    QString phase() const {return !cycle ? "" : rest ? "Break" : "Focus";}
    Q_INVOKABLE void pomodoroStart(){cycle=true; rest=false; sessions=0; begin(25);}
    Q_INVOKABLE void start(int minutes){cycle=false; begin(minutes);}
    void begin(int minutes){
        if(minutes<1 || minutes>1440) return;
        alarm.stop(); total=minutes*60;
        left=total*1000;
        resume();
    }
    Q_INVOKABLE void resume(){
        if(!left || running()) return;
        clock.restart(); alarm.start(int(left)); emit changed();
    }
    Q_INVOKABLE void pause(){
        left=milliseconds(); alarm.stop(); repaint.stop(); emit changed();
    }
    Q_INVOKABLE void extend(){
        if(!total || total>=86400) return;
        auto active=running();
        pause(); left+=60000; total+=60;
        if(active) resume(); else emit changed();
    }
    Q_INVOKABLE void reset(){
        cycle=false; alarm.stop(); repaint.stop(); left=total=0; emit changed();
    }
signals:
    void changed();
    void finished();
};
