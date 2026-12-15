#pragma once
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <QVariantMap>
inline void endpoint(QVariantMap &out,QString command,double value){
    winrt::com_ptr<IMMDeviceEnumerator> devices;
    winrt::com_ptr<IMMDevice> device;
    winrt::com_ptr<IAudioEndpointVolume> volume;
    if(FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_ALL,IID_PPV_ARGS(devices.put()))) ||
       FAILED(devices->GetDefaultAudioEndpoint(eRender,eMultimedia,device.put())) ||
       FAILED(device->Activate(__uuidof(IAudioEndpointVolume),CLSCTX_ALL,nullptr,volume.put_void()))) return;
    BOOL muted;
    float level;
    if(FAILED(volume->GetMute(&muted)) || FAILED(volume->GetMasterVolumeLevelScalar(&level))) return;
    if(command=="volume" && SUCCEEDED(volume->SetMasterVolumeLevelScalar(value,nullptr))) level=value;
    if(command=="mute" && SUCCEEDED(volume->SetMute(!muted,nullptr))) muted=!muted;
    out["volume"]=level;
    out["muted"]=bool(muted);
}
