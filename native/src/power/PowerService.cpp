#include "PowerService.h"
#include "BatteryReader.h"
#include <QtConcurrent/QtConcurrentRun>
#include <windows.h>
#include <powrprof.h>
static QString perform(int action){
    auto error=[](DWORD code){return "Windows error "+QString::number(code);};
    if(action==4) return LockWorkStation()?QString():error(GetLastError());
    HANDLE token=nullptr;
    if(!OpenProcessToken(GetCurrentProcess(),TOKEN_ADJUST_PRIVILEGES|TOKEN_QUERY,&token)) return error(GetLastError());
    TOKEN_PRIVILEGES request{},previous{};
    request.PrivilegeCount=1;
    request.Privileges[0].Attributes=SE_PRIVILEGE_ENABLED;
    DWORD size=0;
    if(!LookupPrivilegeValueW(nullptr,L"SeShutdownPrivilege",&request.Privileges[0].Luid) ||
       !AdjustTokenPrivileges(token,FALSE,&request,sizeof(previous),&previous,&size) || GetLastError()!=ERROR_SUCCESS){
        auto code=GetLastError(); CloseHandle(token); return error(code);
    }
    BOOL ok=action<2 ? ExitWindowsEx(action==0?EWX_POWEROFF:EWX_REBOOT,SHTDN_REASON_MAJOR_OTHER|SHTDN_REASON_FLAG_PLANNED)
                    : SetSuspendState(action==3,FALSE,FALSE);
    auto code=GetLastError();
    AdjustTokenPrivileges(token,FALSE,&previous,0,nullptr,nullptr);
    CloseHandle(token);
    return ok?QString():error(code);
}
PowerService::PowerService(bool test):testing(test){
    shutdownDelay.setSingleShot(true);
    shutdownDelay.setTimerType(Qt::PreciseTimer);
    connect(&shutdownDelay,&QTimer::timeout,this,[this]{
        emit actionChanged();
        runAction(0);
    });
    connect(&timer,&QTimer::timeout,this,&PowerService::sample);
    connect(&reader,&QFutureWatcherBase::finished,this,[this]{
        stats=reader.result();
        if(stats.contains("watts")){
            samples.append(stats["watts"]);
            if(samples.size()>48) samples.removeFirst();
        }
        emit changed();
    });
    connect(&operation,&QFutureWatcherBase::finished,this,[this]{
        feedback=operation.result(); executing=false; emit actionChanged();
    });
}
void PowerService::sample(){
    if(!reader.isRunning()) reader.setFuture(QtConcurrent::run(readBattery));
}
void PowerService::monitor(bool visible,int seconds){
    timer.stop();
    if(visible){sample();timer.start(qBound(2,seconds,60)*1000);}
}
void PowerService::execute(int action){
    if(testing || executing || action<0 || action>4 || !timer.isActive()) return;
    if(action==2 && !stats.value("sleep").toBool()) return;
    if(action==3 && !stats.value("hibernate").toBool()) return;
    executing=true;
    feedback=QStringList{"Shutting down…","Restarting…","Sleeping…","Hibernating…","Locking…"}[action];
    emit actionChanged();
    QTimer::singleShot(420,this,[this,action]{runAction(action);});
}

void PowerService::quickShutdown(){
    if(executing) return;
    executing=true;
    feedback=QStringLiteral("Shutting down");
    shutdownDelay.start(2000);
    emit actionChanged();
}

void PowerService::cancelShutdown(){
    if(!shutdownDelay.isActive()) return;
    shutdownDelay.stop();
    executing=false;
    feedback.clear();
    emit actionChanged();
}

void PowerService::runAction(int action){
    if(testing){
        executing=false;
        feedback=QStringLiteral("Test mode");
        emit actionChanged();
        return;
    }
    operation.setFuture(QtConcurrent::run(perform,action));
}

