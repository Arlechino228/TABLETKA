#include "../../src/app/Countdown.h"
#include <QCoreApplication>
int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    Countdown t;
    t.start(5);
    if(t.remaining()!=300 || !t.running()) return 1;
    t.pause(); t.extend();
    if(t.running() || t.remaining()!=360) return 2;
    t.resume(); t.start(60);
    if(t.duration()!=3600 || !t.running()) return 3;
    t.reset();
    if(t.duration() || t.remaining() || t.running()) return 4;
    t.pomodoroStart();
    if(!t.running() || !t.pomodoro() || t.duration()!=1500 || t.phase()!="Focus") return 5;
    t.reset();
    return t.pomodoro() ? 6 : 0;
}
