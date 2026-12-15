#include "DeviceEventService.h"
#include "Dispatch.h"
#include <QCoreApplication>
#include <unknwn.h>
#include <winrt/base.h>
#include <initguid.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <functiondiscoverykeys_devpkey.h>
#include <dbt.h>
#include <usbiodef.h>
#include <wlanapi.h>
#include <bluetoothapis.h>

using Sink=std::shared_ptr<Dispatch<DeviceEventService>>;
struct AudioCallbacks:winrt::implements<AudioCallbacks,IMMNotificationClient,IAudioEndpointVolumeCallback>{
    Sink sink;
    explicit AudioCallbacks(Sink s):sink(s){}
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA v) override{
        int level=qRound(v->fMasterVolume*100); bool mute=v->bMuted;
        sink->send([=](auto &s){s.volume(level,mute);});
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow f,ERole role,LPCWSTR) override{
        if(f==eRender && role==eMultimedia) sink->send([](auto &s){emit s.outputChanged();});
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR,DWORD) override{return S_OK;}
    HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override{return S_OK;}
    HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override{return S_OK;}
    HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR,const PROPERTYKEY) override{return S_OK;}
};
struct DeviceEventService::Native {
    Sink sink;
    winrt::com_ptr<IMMDeviceEnumerator> devices;
    winrt::com_ptr<IAudioEndpointVolume> volume;
    winrt::com_ptr<AudioCallbacks> callback;
    HDEVNOTIFY usb=nullptr;
    HANDLE radio=nullptr;
    HDEVNOTIFY radioToken=nullptr;
    void monitorRadio(HWND hwnd){
        if(radioToken) return;
        BLUETOOTH_FIND_RADIO_PARAMS p{sizeof(p)};
        auto find=BluetoothFindFirstRadio(&p,&radio);
        if(!find) return;
        BluetoothFindRadioClose(find);
        DEV_BROADCAST_HANDLE f{};
        f.dbch_size=sizeof(f); f.dbch_devicetype=DBT_DEVTYP_HANDLE; f.dbch_handle=radio;
        radioToken=RegisterDeviceNotificationW(hwnd,&f,DEVICE_NOTIFY_WINDOW_HANDLE);
        if(!radioToken){CloseHandle(radio);radio=nullptr;}
    }
    HANDLE wifi=nullptr;
    int previous=-1;
    bool muted=false;
    void bind(bool announce){
        if(volume) volume->UnregisterControlChangeNotify(callback.get());
        volume=nullptr;
        winrt::com_ptr<IMMDevice> device;
        if(!devices || FAILED(devices->GetDefaultAudioEndpoint(eRender,eMultimedia,device.put()))) return;
        winrt::com_ptr<IPropertyStore> store;
        if(announce && SUCCEEDED(device->OpenPropertyStore(STGM_READ,store.put()))){
            PROPVARIANT value{};
            if(SUCCEEDED(store->GetValue(PKEY_Device_FriendlyName,&value)) && value.vt==VT_LPWSTR){
                QString name=QString::fromWCharArray(value.pwszVal);
                PROPVARIANT form{};
                bool phones=SUCCEEDED(store->GetValue(PKEY_AudioEndpoint_FormFactor,&form)) &&
                    form.vt==VT_UI4 && (form.ulVal==Headphones || form.ulVal==Headset);
                PropVariantClear(&form);
                if(phones)sink->send([name](auto &s){s.events.post("device","Headphones selected   "+name,2,"headphones");});
                else sink->send([name](auto &s){s.events.post("device","Output · "+name,2,"headphones");});
            }
            PropVariantClear(&value);
        }
        if(SUCCEEDED(device->Activate(__uuidof(IAudioEndpointVolume),CLSCTX_ALL,nullptr,volume.put_void()))){
            float v=0; BOOL m=FALSE;
            if(SUCCEEDED(volume->GetMasterVolumeLevelScalar(&v))) previous=qRound(v*100);
            if(SUCCEEDED(volume->GetMute(&m))) muted=m;
            volume->RegisterControlChangeNotify(callback.get());
        }
    }
    static void WINAPI wlan(PWLAN_NOTIFICATION_DATA n,void *context){
        if(!n || n->NotificationSource!=WLAN_NOTIFICATION_SOURCE_ACM) return;
        bool connected=n->NotificationCode==wlan_notification_acm_connection_complete;
        if(!connected && n->NotificationCode!=wlan_notification_acm_disconnected) return;
        QString network;
        if(n->pData && n->dwDataSize>=sizeof(WLAN_CONNECTION_NOTIFICATION_DATA)){
            auto info=static_cast<WLAN_CONNECTION_NOTIFICATION_DATA*>(n->pData);
            if(connected && info->wlanReasonCode!=WLAN_REASON_CODE_SUCCESS) return;
            auto &ssid=info->dot11Ssid;
            network=QString::fromUtf8(reinterpret_cast<const char*>(ssid.ucSSID),qMin<ULONG>(ssid.uSSIDLength,32));
        }
        static_cast<Native*>(context)->sink->send([=](auto &s){
            s.events.post("device",(connected?"Wi-Fi connected · ":"Wi-Fi disconnected · ")+network,1,"wifi");
        });
    }
};
DeviceEventService::DeviceEventService(EventManager &manager):events(manager),native(std::make_unique<Native>()){
    native->sink=std::make_shared<Dispatch<DeviceEventService>>(this);
}
void DeviceEventService::volume(int level,bool mute){
    if(native->previous==level && native->muted==mute) return;
    native->previous=level; native->muted=mute;
    events.post("volume",mute?"Muted":QString("Volume   %1%").arg(level),1,"sound");
}
void DeviceEventService::watch(QWindow *window){
    auto &n=*native;
    DEV_BROADCAST_DEVICEINTERFACE_W filter{};
    filter.dbcc_size=sizeof(filter); filter.dbcc_devicetype=DBT_DEVTYP_DEVICEINTERFACE;
    filter.dbcc_classguid=GUID_DEVINTERFACE_USB_DEVICE;
    n.monitorRadio(reinterpret_cast<HWND>(window->winId()));
    n.usb=RegisterDeviceNotificationW(reinterpret_cast<HWND>(window->winId()),&filter,DEVICE_NOTIFY_WINDOW_HANDLE);
    QCoreApplication::instance()->installNativeEventFilter(this);
    DWORD negotiated=0;
    if(WlanOpenHandle(2,nullptr,&negotiated,&n.wifi)==ERROR_SUCCESS)
        WlanRegisterNotification(n.wifi,WLAN_NOTIFICATION_SOURCE_ACM,TRUE,Native::wlan,&n,nullptr,nullptr);
    if(SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_ALL,IID_PPV_ARGS(n.devices.put())))){
        n.callback=winrt::make_self<AudioCallbacks>(n.sink);
        n.devices->RegisterEndpointNotificationCallback(n.callback.get());
        n.bind(false);
        connect(this,&DeviceEventService::outputChanged,this,[this]{native->bind(true);});
    }
}
DeviceEventService::~DeviceEventService(){
    QCoreApplication::instance()->removeNativeEventFilter(this);
    auto &n=*native;
    n.sink->close();
    if(n.radioToken) UnregisterDeviceNotification(n.radioToken);
    if(n.radio) CloseHandle(n.radio);
    if(n.usb) UnregisterDeviceNotification(n.usb);
    if(n.wifi) WlanCloseHandle(n.wifi,nullptr);
    if(n.volume) n.volume->UnregisterControlChangeNotify(n.callback.get());
    if(n.devices && n.callback) n.devices->UnregisterEndpointNotificationCallback(n.callback.get());
}
bool DeviceEventService::nativeEventFilter(const QByteArray&,void* msg,qintptr*){
    auto m=static_cast<MSG*>(msg);
    if(m->message==WM_DEVICECHANGE && m->wParam==DBT_CUSTOMEVENT && m->lParam){
        auto d=reinterpret_cast<DEV_BROADCAST_HANDLE*>(m->lParam);
        if(d->dbch_devicetype==DBT_DEVTYP_HANDLE && d->dbch_handle==native->radio &&
           d->dbch_eventguid==GUID_BLUETOOTH_HCI_EVENT &&
           d->dbch_size>=offsetof(DEV_BROADCAST_HANDLE,dbch_data)+sizeof(BTH_HCI_EVENT_INFO)){
            BTH_HCI_EVENT_INFO info{};
            memcpy(&info,d->dbch_data,sizeof(info));
            emit connectivityChanged();
            events.post("device",info.connected?"Bluetooth connected":"Bluetooth disconnected",2,"bluetooth");
        }
    }
    if(m->message!=WM_DEVICECHANGE || !m->lParam || (m->wParam!=DBT_DEVICEARRIVAL && m->wParam!=DBT_DEVICEREMOVECOMPLETE)) return false;
    auto d=reinterpret_cast<DEV_BROADCAST_DEVICEINTERFACE_W*>(m->lParam);
    if(d->dbcc_devicetype==DBT_DEVTYP_DEVICEINTERFACE && d->dbcc_classguid==GUID_DEVINTERFACE_USB_DEVICE)
        events.post("device",m->wParam==DBT_DEVICEARRIVAL?"USB connected":"USB disconnected",2,"usb");
    return false;
}
