#include "../../src/performance/PerformanceManager.h"
int main(){
    PerformanceManager p;
    using Mode=PerformanceManager::Mode;
    if(p.mode(false,false,false,false,false)!=Mode::CompactIdle ||
       p.mode(false,false,true,true,false)!=Mode::WeatherAnimated ||
       p.mode(false,true,true,true,false)!=Mode::AudioReactive ||
       p.mode(true,true,true,true,false)!=Mode::SettingsActive)return 7;
    p.peek=true;
    if(p.mode(false,true,true,true,false)!=Mode::Peek || p.effectLimit(false)>12) return 9;
    p.peek=false;
    p.concealed=true;
    if(p.mode(false,true,true,true,false)!=Mode::Hidden || p.effectLimit(false) || p.animate()) return 10;
    p.concealed=false;
    for(int i=0;i<4;i++){
        p.profile=Profile(i);
        p.update(false,true,true);
        if(p.mode(true,true,true,true,true)!=Mode::DeepSleep)return 8;
        if(p.effectLimit(false) || p.animate() || p.state!=State::Gaming) return 1;
        p.update(true,true,true);
        if(p.state!=State::Hidden || p.animate()) return 2;
        p.update(false,false,false);
        if(p.state!=State::Recovery) return 3;
        p.update(false,false,false);
        if(p.effectLimit(true)!=(i==0?60:i==1?60:i==2?20:0)) return 6;
        if(p.state!=State::Idle || p.animate()!=(i<2)) return 4;
        p.update(false,false,true);
        if(p.state!=State::Active || p.animate()!=(i<3)) return 5;
    }
}
