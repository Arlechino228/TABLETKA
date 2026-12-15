#include "NativePanel.h"
#include <winrt/base.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <audiopolicy.h>
#include <functiondiscoverykeys_devpkey.h>
#include <powrprof.h>
#include <QUuid>
#include <QFileInfo>

namespace {
using winrt::com_ptr;
QString take(LPWSTR name){
    auto s=QString::fromWCharArray(name);CoTaskMemFree(name);return s;
}
QString deviceId(IMMDevice *d){
    LPWSTR p=nullptr;
    return SUCCEEDED(d->GetId(&p))?take(p):QString();
}
QString deviceName(IMMDevice *d){
    com_ptr<IPropertyStore> store;
    PROPVARIANT value{};
    QString name;
    if(SUCCEEDED(d->OpenPropertyStore(STGM_READ,store.put())) &&
       SUCCEEDED(store->GetValue(PKEY_Device_FriendlyName,&value)) && value.vt==VT_LPWSTR)
        name=QString::fromWCharArray(value.pwszVal);
    PropVariantClear(&value);
    return name;
}
void power(QVariantMap &out,QString command,const QVariantMap &args){
    QVariantList plans;
    GUID id{};
    for(DWORD i=0;;++i){
        DWORD bytes=sizeof(id);
        if(PowerEnumerate(nullptr,nullptr,nullptr,ACCESS_SCHEME,i,reinterpret_cast<BYTE*>(&id),&bytes)!=ERROR_SUCCESS)break;
        wchar_t label[512]={};bytes=sizeof(label);
        if(PowerReadFriendlyName(nullptr,&id,nullptr,nullptr,reinterpret_cast<BYTE*>(label),&bytes))continue;
        QString key=QUuid(id).toString();
        plans.append(QVariantMap{{"name",QString::fromWCharArray(label)},{"key",key}});
        if(command=="plan" && key==args.value("key").toString()){
            auto rc=PowerSetActiveScheme(nullptr,&id);
            if(rc)out["error"]=QString("Windows blocked the power plan change (%1).").arg(rc);
        }
    }
    GUID *current=nullptr;
    if(!PowerGetActiveScheme(nullptr,&current)){
        out["plan"]=QUuid(*current).toString();LocalFree(current);
    }
    out["plans"]=plans;
}
QString appName(IAudioSessionControl2 *session){
    DWORD pid=0;session->GetProcessId(&pid);
    if(!pid)return "Windows sounds";
    HANDLE process=OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid);
    wchar_t file[1024];DWORD len=1024;
    QString name;
    if(process){
        if(QueryFullProcessImageNameW(process,0,file,&len))name=QFileInfo(QString::fromWCharArray(file,len)).completeBaseName();
        CloseHandle(process);
    }
    return name.isEmpty()?QString("Application %1").arg(pid):name;
}
class MixerService final:public Backend {
    QString chosen[2];
    void sessions(IMMDevice *device,QVariantMap &out,const QString &command,const QVariantMap &args){
        com_ptr<IAudioSessionManager2> manager;
        winrt::check_hresult(device->Activate(__uuidof(IAudioSessionManager2),CLSCTX_ALL,nullptr,manager.put_void()));
        com_ptr<IAudioSessionEnumerator> items;
        winrt::check_hresult(manager->GetSessionEnumerator(items.put()));
        int count=0;items->GetCount(&count);
        QVariantList rows;
        for(int i=0;i<count;++i){
            com_ptr<IAudioSessionControl> base;
            if(FAILED(items->GetSession(i,base.put())))continue;
            auto session=base.try_as<IAudioSessionControl2>();
            auto slider=base.try_as<ISimpleAudioVolume>();
            AudioSessionState state;
            if(!session || !slider || FAILED(base->GetState(&state)) || state==AudioSessionStateExpired)continue;
            LPWSTR instance=nullptr;
            if(FAILED(session->GetSessionInstanceIdentifier(&instance)))continue;
            QString key=take(instance);
            if(command=="volume" && args.value("key")==key)
                winrt::check_hresult(slider->SetMasterVolume(qBound(0.,args.value("value").toDouble(),1.),nullptr));
            float level=0;
            if(FAILED(slider->GetMasterVolume(&level)))continue;
            QVariantMap row{{"key",key},{"name",appName(session.get())},{"value",level},{"active",state==AudioSessionStateActive}};
            if(state==AudioSessionStateActive)rows.prepend(row);else rows.append(row);
        }
        out["sessions"]=rows;
    }
public:
    QVariantMap run(bool active,bool details,QString command,QVariantMap args) override{
        if(!active){chosen[0].clear();chosen[1].clear();return {};}
        QVariantMap out;
        power(out,command,args);
        if(!details)return out;
        com_ptr<IMMDeviceEnumerator> devices;
        winrt::check_hresult(CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_ALL,IID_PPV_ARGS(devices.put())));
        for(int i=0;i<2;++i){
            auto flow=i?eCapture:eRender;
            QString tag=i?"input":"output";
            com_ptr<IMMDevice> primary;
            QString def;
            if(SUCCEEDED(devices->GetDefaultAudioEndpoint(flow,eMultimedia,primary.put())))def=deviceId(primary.get());
            com_ptr<IMMDeviceCollection> collection;
            if(FAILED(devices->EnumAudioEndpoints(flow,DEVICE_STATE_ACTIVE,collection.put())))continue;
            UINT count=0;collection->GetCount(&count);
            if(command=="select" && args.value("tag")==tag)chosen[i]=args.value("key").toString();
            QVariantList options;
            com_ptr<IMMDevice> selected;
            bool explicitChoice=false;
            for(UINT j=0;j<count;++j){
                com_ptr<IMMDevice> d;
                if(FAILED(collection->Item(j,d.put())))continue;
                auto key=deviceId(d.get());
                if(key==chosen[i]){selected=d;explicitChoice=true;}
                else if(!explicitChoice && (!selected || key==def))selected=d;
                options.append(QVariantMap{{"name",deviceName(d.get())},{"key",key},{"primary",key==def}});
            }
            out[tag+"s"]=options;
            if(!selected)continue;
            auto key=deviceId(selected.get());
            if(chosen[i]!=key)chosen[i].clear();
            com_ptr<IAudioEndpointVolume> slider;
            if(FAILED(selected->Activate(__uuidof(IAudioEndpointVolume),CLSCTX_ALL,nullptr,slider.put_void())))continue;
            if(command=="volume" && args.value("key")==key)
                winrt::check_hresult(slider->SetMasterVolumeLevelScalar(qBound(0.,args.value("value").toDouble(),1.),nullptr));
            float value=0;slider->GetMasterVolumeLevelScalar(&value);
            out[tag]=QVariantMap{{"name",deviceName(selected.get())},{"key",key},{"value",value},{"primary",key==def}};
            if(!i)sessions(selected.get(),out,command,args);
        }
        return out;
    }
};
}
Backend *mixerBackend(){return new MixerService;}
