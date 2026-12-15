#include "NativePanel.h"
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Devices.Geolocation.h>
#include <winrt/Windows.Devices.Radios.h>

NativePanel::NativePanel(Backend *impl):backend(impl){
    debounce.setSingleShot(true);
    timeout.setSingleShot(true);
    connect(&debounce,&QTimer::timeout,this,[this]{if(active)submit();});
    connect(&timeout,&QTimer::timeout,this,[this]{if(active)submit("finish");});
    backend->changed=[s=sink]{s->send([](auto &p){p.refresh();});};
    worker->moveToThread(&thread);
    connect(&thread,&QThread::started,worker,[]{winrt::init_apartment();});
    connect(&thread,&QThread::finished,worker,[this]{delete backend;winrt::uninit_apartment();});
    connect(&thread,&QThread::finished,worker,&QObject::deleteLater);
}
NativePanel::~NativePanel(){
    sink->close();
    if(thread.isRunning()){thread.quit();thread.wait();}
    else {delete backend;delete worker;}
}
void NativePanel::refresh(){
    if(active && !debounce.isActive()) debounce.start(180);
}
void NativePanel::configure(bool open,bool expanded){
    expanded&=open;
    if(active==open && details==expanded)return;
    ++epoch; active=open;details=expanded;
    debounce.stop();timeout.stop();
    status.clear();
    if(!open)snapshot.clear();
    submit(expanded?"scan":"overview");
}
void NativePanel::act(QString command,QVariantMap args){
    if(!active || (busy() && command!="volume")) return;
    if(command=="radio"){
        permission("radio");return;
    }
    if(command=="toggleWifi"){
        if(!snapshot.value("toggle").toBool())return;
        args["on"]=!snapshot.value("on").toBool();
    }
    submit(command,args);
}
void NativePanel::submit(QString command,QVariantMap args){
    if(!thread.isRunning())thread.start();
    if(!command.isEmpty())status.clear();
    ++pending;emit updated();
    auto input=std::make_tuple(active,details,command,std::move(args));
    QMetaObject::invokeMethod(worker,[impl=backend,s=sink,e=epoch,input=std::move(input)]() mutable {
        QVariantMap result;
        try{
            result=std::apply([impl](auto &&...v){return impl->run(std::forward<decltype(v)>(v)...);},std::move(input));
        }catch(winrt::hresult_error const &error){
            result["error"]=QString("Windows: %1 (0x%2)").arg(QString::fromWCharArray(error.message().c_str())).arg(unsigned(error.code().value),8,16,QChar('0'));
        }catch(...){result["error"]="Device unavailable. Refresh to retry.";}
        s->send([e,result](NativePanel &p){
            --p.pending;
            if(p.active && p.epoch==e){
                p.status=result.value("error").toString();
                if(result.size()>1 || !result.contains("error"))p.snapshot=result;
                if(result.value("scanning").toBool() || result.value("connecting").toBool()){
                    if(!p.timeout.isActive())p.timeout.start(result.value("connecting").toBool()?18000:10000);
                }else p.timeout.stop();
            }
            emit p.updated();
        });
    });
}
// Consent APIs must be initiated by an explicit action on the UI thread.
void NativePanel::permission(QString kind){
    using namespace winrt::Windows::Devices;
    if(!active)return;
    ++pending;emit updated();
    auto complete=[s=sink,e=epoch,kind,on=!snapshot.value("on").toBool()](bool ok){
        s->send([=](NativePanel &p){
            --p.pending;emit p.updated();
            if(!p.active || p.epoch!=e)return;
            if(!ok){
                p.status=kind=="radio"?"Radio access denied. Check Windows radio permissions or device policy.":"Location denied. Enable location for desktop apps in Windows.";
                emit p.updated();return;
            }
            if(kind=="radio")p.submit("radio",{{"on",on}});
            else p.submit(p.details?"scan":"overview");
        });
    };
    try{
        if(kind=="radio"){
            auto op=Radios::Radio::RequestAccessAsync();
            op.Completed([complete](auto const &a,auto){try{complete(a.GetResults()==Radios::RadioAccessStatus::Allowed);}catch(...){complete(false);}});
        }else{
            auto op=Geolocation::Geolocator::RequestAccessAsync();
            op.Completed([complete](auto const &a,auto){try{complete(a.GetResults()==Geolocation::GeolocationAccessStatus::Allowed);}catch(...){complete(false);}});
        }
    }catch(...){complete(false);}
}
