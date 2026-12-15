#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Storage.Streams.h>
#include "../audio/Endpoint.h"
#include "MediaService.h"
#include <QImage>
#include <QBuffer>
#include <mutex>

using namespace winrt::Windows::Media::Control;
using namespace winrt::Windows::Storage::Streams;
using Manager=GlobalSystemMediaTransportControlsSessionManager;
using Session=GlobalSystemMediaTransportControlsSession;
using Status=GlobalSystemMediaTransportControlsSessionPlaybackStatus;

static QString artwork(IRandomAccessStreamReference ref){
    if(!ref) return {};
    auto stream=ref.OpenReadAsync().get();
    if(!stream.Size() || stream.Size()>5000000) return {};
    DataReader reader(stream);
    QByteArray bytes(int(stream.Size()),Qt::Uninitialized);
    if(reader.LoadAsync(bytes.size()).get()!=bytes.size()) return {};
    reader.ReadBytes(winrt::array_view<uint8_t>((uint8_t*)bytes.data(),(uint8_t*)bytes.data()+bytes.size()));
    auto img=QImage::fromData(bytes);
    if(img.isNull()) return {};
    QBuffer buf;
    buf.open(QIODevice::WriteOnly);
    img.scaled(256,256,Qt::KeepAspectRatio,Qt::SmoothTransformation).save(&buf,"PNG");
    return "data:image/png;base64,"+QString::fromLatin1(buf.data().toBase64());
}
static thread_local Manager manager{nullptr};
static std::mutex listenerLock;
static MediaService *listener=nullptr;
static thread_local Manager::CurrentSessionChanged_revoker sessions;
static thread_local Session::MediaPropertiesChanged_revoker properties;
static thread_local Session::PlaybackInfoChanged_revoker playback;
static thread_local Session watched{nullptr};
static auto refreshTrack=[](auto const&,auto const&){
    std::lock_guard lock(listenerLock);
    if(auto target=listener)
        QMetaObject::invokeMethod(target,[target]{target->command({});},Qt::QueuedConnection);
};
static QVariantMap readSession(QString action,double value,QVariantMap old){

    QVariantMap out;
    endpoint(out,action,value);
    try {
        if(!manager){
            manager=Manager::RequestAsync().get();
            sessions=manager.CurrentSessionChanged(winrt::auto_revoke,refreshTrack);
        }
        auto session=manager.GetCurrentSession();
        if(session!=watched){
            properties.revoke(); playback.revoke();
            watched=session;
            if(watched) playback=watched.PlaybackInfoChanged(winrt::auto_revoke,refreshTrack);
            if(watched) properties=watched.MediaPropertiesChanged(winrt::auto_revoke,refreshTrack);
        }
        if(!session){out["notice"]="No active media session"; return out;}
        auto info=session.GetPlaybackInfo();
        auto controls=info.Controls();
        auto timeline=session.GetTimelineProperties();
        bool playing=info.PlaybackStatus()==Status::Playing;
        out["playing"]=playing;
        out["source"]=QString::fromWCharArray(session.SourceAppUserModelId().c_str());
        if(auto type=info.PlaybackType()) out["video"]=int(type.Value())==2;
        out["toggle"]=controls.IsPlayPauseToggleEnabled() || (playing?controls.IsPauseEnabled():controls.IsPlayEnabled());
        out["next"]=controls.IsNextEnabled();
        out["previous"]=controls.IsPreviousEnabled();
        auto start=timeline.StartTime().count();
        auto length=timeline.EndTime().count()-start;
        double seconds=double(length)/1e7;
        double pos=double(timeline.Position().count()-start)/1e7;
        if(playing){
            auto rate=info.PlaybackRate();
            double elapsed=std::chrono::duration<double>(winrt::clock::now()-timeline.LastUpdatedTime()).count();
            if(elapsed>=0 && elapsed<86400) pos+=elapsed*(rate?rate.Value():1);
        }
        if(seconds>0 && seconds<604800){
            out["duration"]=seconds;
            out["position"]=qBound(0.,pos,seconds);
            out["seek"]=controls.IsPlaybackPositionEnabled();
        }
        auto meta=session.TryGetMediaPropertiesAsync().get();
        out["title"]=QString::fromWCharArray(meta.Title().c_str());
        out["artist"]=QString::fromWCharArray(meta.Artist().c_str());
        out["album"]=QString::fromWCharArray(meta.AlbumTitle().c_str());
        bool same=out["title"]==old["title"] && out["artist"]==old["artist"] && out["album"]==old["album"];
        if(same) out["cover"]=old["cover"];
        else try {out["cover"]=artwork(meta.Thumbnail());} catch(winrt::hresult_error const&){}
        bool ok=true;
        if(same && out.value(action).toBool()){
            if(action=="next") ok=session.TrySkipNextAsync().get();
            if(action=="previous") ok=session.TrySkipPreviousAsync().get();
            if(action=="toggle") ok=controls.IsPlayPauseToggleEnabled()?session.TryTogglePlayPauseAsync().get():
                playing?session.TryPauseAsync().get():session.TryPlayAsync().get();
            if(action=="seek"){
                auto lo=timeline.MinSeekTime().count(),hi=timeline.MaxSeekTime().count();
                auto target=start+qint64(value*length);
                if(hi>lo) target=std::clamp(target,lo,hi);
                ok=session.TryChangePlaybackPositionAsync(target).get();
            }
        }
        if(!ok) out["notice"]="Command rejected by player";
    } catch(winrt::hresult_error const& e){
        manager=nullptr;
        out["notice"]=QString::fromWCharArray(e.message().c_str());
    }
    return out;
}
MediaService::MediaService(){
    listener=this;

    connect(&thread,&QThread::finished,worker,&QObject::deleteLater);
    connect(&thread,&QThread::started,worker,[]{winrt::init_apartment();});
    connect(&thread,&QThread::finished,worker,[]{sessions.revoke(); properties.revoke(); playback.revoke(); watched=nullptr; manager=nullptr; winrt::uninit_apartment();});
    connect(&tick,&QTimer::timeout,this,[this]{command({});});
}
MediaService::~MediaService(){
    {std::lock_guard lock(listenerLock); listener=nullptr;}
    if(!thread.isRunning()) delete worker; else {thread.quit(); thread.wait();}}
void MediaService::enable(bool active,bool visible){
    observing=visible;
    if(visible){
        if(!thread.isRunning()){worker->moveToThread(&thread); thread.start();}
        if(active) tick.start(1000); else tick.stop();
        command({});
    } else {
        tick.stop();
        if(!snapshot.isEmpty()){snapshot.clear(); emit changed();}
    }
}
void MediaService::command(QString action,double value){
    if(!observing || (pending && action.isEmpty())) return;
    pending=true;
    QMetaObject::invokeMethod(worker,[this,action,value,old=snapshot]{
        auto result=readSession(action,qBound(0.,value,1.),old);
        QMetaObject::invokeMethod(this,[this,result]{
            pending=false;
            if(observing && result!=snapshot){snapshot=result; emit changed();}
        });
    });
}
