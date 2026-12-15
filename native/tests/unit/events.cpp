#include "../../src/events/EventManager.h"
#include <QCoreApplication>
int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    EventManager queue;
    queue.post("music","track");
    queue.post("notification","message",2);
    queue.post("notification","message",2);
    if(queue.current()["text"]!="message") return 1;
    queue.post("volume","10");
    queue.post("volume","20");
    queue.clear("notification");
    if(queue.current()["text"]!="20") return 2;
    queue.configure(true,false,1000,0);
    queue.post("music","skipped");
    queue.post("timer","done",4);
    if(!queue.current().isEmpty()) return 3;
    queue.configure(false,false,1000,0);
    if(queue.current()["text"]!="done") return 4;
    queue.clear("timer");
    if(!queue.current().isEmpty()) return 5;
    for(QString value:QStringList{"ON","OFF","ON"}){
        queue.post("lock0","CAPS LOCK "+value,3,"lock");
        if(queue.current()["text"]!="CAPS LOCK "+value) return 6;
    }
    queue.clear("lock0");
    queue.post("notification","Mail",2,"bell",123);
    if(queue.current()["toast"].toUInt()!=123) return 7;
    queue.clear("notification");
    queue.configure(false,false,3500,2);
    queue.post("charging","charging",3);
    queue.post("notification","message",2,"bell",456);
    queue.post("music","song",1);
    queue.post("lock0","CAPS",3);
    if(queue.current()["toast"].toUInt()!=456)return 8;
    queue.post("low","battery",4);
    if(queue.current()["type"]!="low") return 9;
    queue.post("timer","finished",4);
    return queue.current()["type"]!="timer";
}
