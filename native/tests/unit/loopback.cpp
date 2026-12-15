#include "../../src/audio/ReactiveAudio.h"
#include <QCoreApplication>

int main(int argc,char **argv){
    QCoreApplication app(argc,argv);
    PlaybackHint h{"Chrome",true,true};
    if(h.classify("chrome.exe",false,true)!=Activity::Video ||
       h.classify("Telegram.exe",false,true)!=Activity::Notification ||
       h.classify("Discord.exe",false,true)!=Activity::Communication ||
       h.classify("chrome.exe",true,true)!=Activity::SystemSound ||
       h.classify("other.exe",false,true)!=Activity::Unknown ||
       h.classify("Spotify.exe",false,false)!=Activity::Silence ||
       h.classify("Spotify.exe",false,true)!=Activity::Music) return 3;
    h.include={"telegram.exe"};
    if(h.classify("Telegram.exe",false,true)!=Activity::Notification) return 7;
    h.playing=false;
    if(h.classify("chrome.exe",false,true)!=Activity::Silence)return 4;
    h.include={"other.exe"};
    if(h.classify("other.exe",false,true)!=Activity::Music)return 5;
    h.exclude=h.include;
    if(h.classify("other.exe",false,true)!=Activity::Unknown)return 6;
    ReactiveAudio audio;
    bool started=false;
    QObject::connect(&audio,&ReactiveAudio::stateChanged,&app,[&]{
        if(audio.status()=="WASAPI loopback"){
            started=true;
            QTimer::singleShot(350,&app,[&]{
                audio.configure(false,30,1,.65);
                QTimer::singleShot(1100,&app,[&]{
                    app.exit(audio.level()==0 && audio.status()=="Stopped" ? 0 : 1);
                });
            });
        }
    });
    QTimer::singleShot(5000,&app,[&]{app.exit(started?2:77);});
    audio.configure(true,30,1,.65);
    return app.exec();
}
