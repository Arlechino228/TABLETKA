#pragma once
#include "edges.h"
#include "../src/power/PowerService.h"

inline void testRefinement(QQuickWindow *window,PowerService &power){
    auto prefs=window->findChild<QObject*>("preferences");
    auto timer=new QTimer(window);
    QObject::connect(timer,&QTimer::timeout,window,[=,&power,i=0]() mutable {
        auto fail=[i]{qInfo("Refinement check failed at %d",i);QCoreApplication::exit(165);};
        auto item=[window](QString name){return visibleItem(window->contentItem(),name);};
        auto dir=QCoreApplication::applicationDirPath();
        if(!prefs) return fail();
        if(i==0){
            prefs->setProperty("transitions",false);
            prefs->setProperty("autoExpand",false);
            window->setProperty("expanded",true);
        }else if(i==1){
            auto button=item("quickShutdown");
            if(!button || button->mapToScene(button->boundingRect().bottomRight()).y()>window->height()) return fail();
            window->grabWindow().save(dir+"/home-refined.png");
            if(!clickButton(window,"shutdownAction") || power.busy()) return fail();
        }else if(i==2){
            window->grabWindow().save(dir+"/confirm.png");
            if(!clickButton(window,"shutdownCancel") || power.busy() ||
               item("quickShutdown")->property("armed").toBool()) return fail();
        }else if(i==3 || i==6){
            if(!clickButton(window,"shutdownAction")) return fail();
        }else if(i==4 || i==7){
            if(!clickButton(window,"shutdownAction") || !power.canCancelShutdown()) return fail();
            if(i==7) timer->setInterval(2600);
        }else if(i==5){
            window->grabWindow().save(dir+"/cancel.png");
            if(!clickButton(window,"shutdownCancel") || power.busy()) return fail();
        }else if(i==8){
            if(power.busy() || power.message()!="Test mode" || item("quickShutdown")->property("failure").toString().isEmpty()) return fail();
            prefs->setProperty("quickShutdown",false);
            timer->setInterval(550);
        }else if(i==9){
            if(item("quickShutdown") || !clickButton(window,"nav-weather")) return fail();
        }else if(i==10){
            if(!item("changeCity") || !item("nav-home")) return fail();
            window->grabWindow().save(dir+"/weather-refined.png");
            window->setProperty("expanded",false);
            prefs->setProperty("weather",false);
            timer->setInterval(190);
        }else if(i<=39){
            const int n=i-11;
            if(n){
                auto shot=window->grabWindow();
                if(!item("wave") || !closedEdge(window,shot,true)) return fail();
                int top=-1,lo=shot.height(),hi=0;
                for(int x=shot.height()/2;x<shot.width()-shot.height()/2;++x){
                    int y=0;
                    while(y<shot.height() && shot.pixelColor(x,y).alpha()<80) ++y;
                    if(top<0) top=y;
                    if(y!=top) return fail();
                    y=shot.height()-1;
                    while(y>=0 && shot.pixelColor(x,y).alpha()<80) --y;
                    lo=std::min(lo,y);
                    hi=std::max(hi,y);
                }
                if(hi-lo<1) return fail();
                shot.save(dir+QString("/wave-%1.png").arg(n-1));
            }
            if(n==28) return QCoreApplication::quit();
            prefs->setProperty("style",n/4);
            prefs->setProperty("outline",bool(n%2));
            prefs->setProperty("effect",(n/2)%2);
            window->setProperty("sampleMask",4);
        }
        ++i;
    });
    timer->start(650);
}
