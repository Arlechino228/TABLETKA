#include "ChargingEventService.h"
#include <QCoreApplication>
#include <windows.h>
ChargingEventService::ChargingEventService(EventManager &manager):events(manager){update(true);}
void ChargingEventService::watch(QWindow *window){
    auto h=reinterpret_cast<HWND>(window->winId());
    for(auto id:{&GUID_ACDC_POWER_SOURCE,&GUID_BATTERY_PERCENTAGE_REMAINING}){
        if(auto token=RegisterPowerSettingNotification(h,id,DEVICE_NOTIFY_WINDOW_HANDLE)) registrations<<token;
    }
    QCoreApplication::instance()->installNativeEventFilter(this);
}
ChargingEventService::~ChargingEventService(){
    QCoreApplication::instance()->removeNativeEventFilter(this);
    for(auto h:registrations) UnregisterPowerSettingNotification(h);
}
bool ChargingEventService::nativeEventFilter(const QByteArray&,void *msg,qintptr*){
    if(static_cast<MSG*>(msg)->message==WM_POWERBROADCAST) update(false);
    return false;
}
void ChargingEventService::update(bool initial){
    SYSTEM_POWER_STATUS s{};
    if(!GetSystemPowerStatus(&s)) return;
    int next=s.BatteryLifePercent<=100 && s.BatteryFlag!=128 ? s.BatteryLifePercent : -1;
    bool charge=s.BatteryFlag!=255 && (s.BatteryFlag&8);
    if(!initial && next>=0){
        QString pct="   "+QString::number(next)+"%";
        if(s.ACLineStatus==1 && ac==0) events.post("charging",(charge?"Charging":next==100?"Fully charged":"Plugged in")+pct,3,"battery");
        else if(s.ACLineStatus==0 && ac==1){
            auto time=s.BatteryLifeTime;
            events.post("battery","On battery"+pct+(time==DWORD(-1)?QString():QString("   ·   %1 h %2 min").arg(time/3600).arg(time/60%60)),3,"battery");
        }else if(next==100 && level>=0 && level<100) events.post("charged","Fully charged"+pct,3,"battery");
        if(s.ACLineStatus==0 && next<=15 && (level>15 || ac==1 || (next<=5 && level>5)))
            events.post("low","Low battery"+pct,4,"battery");
    }
    if(level==next && ac==s.ACLineStatus && charge==filling) return;
    ac=s.ACLineStatus; level=next; filling=charge; emit changed();
}
