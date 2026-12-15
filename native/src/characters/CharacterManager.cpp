#include "CharacterManager.h"
#include <QImageReader>
#include <QStandardPaths>
#include <QSaveFile>
#include <QSettings>
#include <QDir>
#include <QCursor>
#include <QGuiApplication>
#include <QScreen>
#include <windows.h>
CharacterManager::CharacterManager(){
    source=QSettings().value("avatarGif").toUrl();
    connect(&sample,&QTimer::timeout,this,[this]{
        LASTINPUTINFO info{sizeof(info)};
        bool idle=GetLastInputInfo(&info) && DWORD(GetTickCount()-info.dwTime)>60000;
        QPointF p;
        POINT mouse{};
        if(follow && !idle && anchor && GetCursorPos(&mouse)){
            QPoint current(mouse.x,mouse.y);
            if((current-last).manhattanLength()<4){
                still=std::min(still+sample.interval(),3000);
                if(still<1800) p=direction;
            }else{
            RECT bounds{};
            GetWindowRect(reinterpret_cast<HWND>(anchor->winId()),&bounds);
            still=0;
            last=current;
            auto delta=current-QPoint((bounds.left+bounds.right)/2,(bounds.top+bounds.bottom)/2);
            p=QPointF(delta)/std::max(95.*anchor->devicePixelRatio(),std::hypot(double(delta.x()),double(delta.y())));
            }
        }
        if(sleeping!=idle || (p.isNull() && p!=direction) || (p-direction).manhattanLength()>.055){sleeping=idle; direction=p; emit changed();}
        const int interval=idle ? 1500 : !follow || still>=1800 ? 300 : 66;
        if(sample.interval()!=interval) sample.setInterval(interval);
    });
}
void CharacterManager::observe(bool enabled,bool eyes,QWindow *window){
    anchor=window;
    if(!enabled || !eyes){ direction={}; sleeping=false; emit changed(); }
    follow=eyes;
    if(enabled) sample.start(250); else sample.stop();
}
QStringList CharacterManager::names() const {
    return {"Cat","Eyes","Robot","Ghost","Pixel Dog","Alien","Penguin","Slime","Pixel Dragon","Minimal Face","Custom GIF","Disabled","Rabbit","Cactus","Chick","Cloud","Octopus","Video Camera","Retro TV","Astronaut","Digital Eye","Flower","Bear","Fox","Rocket"};
}
QString CharacterManager::component(int index) const {
    auto list=names();
    list[0]="Pixel Cat"; list[1]="White Eyes"; list[2]="Mini Robot";
    if(index<0 || index>10) return {};
    return "qrc:/qml/characters/"+list[index].remove(' ')+".qml";
}
bool CharacterManager::importGif(QUrl url){
    QFile file(url.toLocalFile());
    if(!url.isLocalFile() || !file.open(QIODevice::ReadOnly) || file.size()>8388608) return false;
    auto bytes=file.readAll();
    if(!bytes.startsWith("GIF89a") && !bytes.startsWith("GIF87a")) return false;
    QImageReader reader(url.toLocalFile(),"gif");
    auto size=reader.size();
    if(!size.isValid() || size.width()>512 || size.height()>512 || reader.imageCount()>300 ||
       size.width()*size.height()*reader.imageCount()>16000000 || reader.read().isNull()) return false;
    auto folder=QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    QDir().mkpath(folder);
    QSaveFile out(folder+"/character.gif");
    if(!out.open(QIODevice::WriteOnly) || out.write(bytes)!=bytes.size() || !out.commit()) return false;
    source=QUrl(); emit changed();
    source=QUrl::fromLocalFile(out.fileName());
    QSettings().setValue("avatarGif",source); emit changed();
    return true;
}
