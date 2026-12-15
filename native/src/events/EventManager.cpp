#include "EventManager.h"
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
static int toggles(){
    return (GetKeyState(VK_CAPITAL)&1) | ((GetKeyState(VK_NUMLOCK)&1)<<1) | ((GetKeyState(VK_SCROLL)&1)<<2);
}
void EventManager::watchLocks(int mask){
    enabledLocks=mask;
    previous=toggles();
    if(mask) locks.start(180); else locks.stop();
}
EventManager::EventManager(){
    connect(&locks,&QTimer::timeout,this,[this]{
        int state=toggles(),diff=(state^previous)&enabledLocks;
        previous=state;
        const QString labels[]={"CAPS","NUM","SCROLL"};
        for(int i=0;i<3;i++) if(diff&(1<<i))
            post("lock"+QString::number(i),labels[i]+((state&(1<<i))?" LOCK ON":" LOCK OFF"),3,"lock");
    });
    clock.start(); expiry.setSingleShot(true);
    connect(&expiry,&QTimer::timeout,this,&EventManager::advance);
}
void EventManager::advance(){
    active.clear();
    while(!paused && !queue.isEmpty()){
        auto next=queue.takeFirst();
        if(clock.elapsed()-next["time"].toLongLong()>60000 && next["priority"].toInt()<6) continue;
        active=next; expiry.start(active["type"]=="notification" ? qBound(4000,duration,6000) : duration); break;
    }
    emit changed();
}
void EventManager::configure(bool suspended,bool keep,int ms,int priority){
    duration=qBound(1000,ms,12000); priorityMode=priority; defer=keep;
    if(suspended==paused) return;
    paused=suspended;
    if(paused){
        expiry.stop(); active.clear();
        if(!defer) queue.clear();
        emit changed();
    }else advance();
}
void EventManager::clear(QString type){
    queue.removeIf([&](auto &v){return v.value("type")==type;});
    if(type=="notification") seen.clear();
    if(active.value("type")==type) advance();
}
void EventManager::post(QString type,QString text,int priority,QString icon,uint toast){
    if(text.isEmpty() || (paused && !defer && priority<4)) return;
    text=text.simplified().left(112);
    auto key=type+"|"+(toast?QString::number(toast):text);
    bool lock=type.startsWith("lock");
    if(type=="device" && icon=="bluetooth") key=text.section("   ",0,0).section(' ',0,1);
    if(!lock && clock.elapsed()-seen.value(key,-5000)<1500) return;
    if(seen.size()>=128) seen.clear();
    seen[key]=clock.elapsed();
    if(type=="notification" && active.value("type")=="notification" && toast && active["toast"].toUInt()==toast) return;
    if(type=="low") priority=6;
    else if(priority>=4) priority=7;
    else if(type=="notification") priority=priorityMode==1 ? 5 : 4;
    else if(type=="charging" || type=="battery" || type=="charged") priority=3;
    else if(lock || icon=="usb") priority=2;
    else if(type=="music") priority=priorityMode==2 ? 2 : 1;
    QVariantMap event{{"toast",toast},{"type",type},{"text",text},{"priority",priority},{"icon",icon},{"time",clock.elapsed()}};
    if(lock || type=="volume" || type=="music"){
        queue.removeIf([&](auto &e){return e.value("type")==type;});
        if(active.value("type")==type){active=event;expiry.start(duration);emit changed();return;}
    }
    auto pos=std::find_if(queue.begin(),queue.end(),[&](auto &e){return e.value("priority").toInt()<priority;});
    queue.insert(pos,event);
    if(queue.size()>16) queue.removeLast();
    if(!paused && (active.isEmpty() || priority>active.value("priority").toInt())) advance();
}
