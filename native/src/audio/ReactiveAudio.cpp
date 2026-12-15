#include "ReactiveAudio.h"
#include <winrt/base.h>
#include <audioclient.h>
#include <mmdeviceapi.h>
#include <endpointvolume.h>
#include <audiopolicy.h>
#include <ksmedia.h>
#include <memory>

void ReactiveAudio::media(const QVariantMap &data){
    std::lock_guard lock(guardHint);
    hint.source=data.value("source").toString();
    hint.playing=data.value("playing").toBool();
    hint.video=data.value("video").toBool();
}
void ReactiveAudio::rules(QString include,QString exclude){
    auto parse=[](QString text){
        QStringList result;
        for(auto part:text.toLower().split(',',Qt::SkipEmptyParts)) result.append(part.trimmed());
        return result;
    };
    std::lock_guard lock(guardHint);
    hint.include=parse(include);hint.exclude=parse(exclude);
}
static DWORD mediaSession(IAudioSessionManager2 *manager,const PlaybackHint &hint,DWORD previous){
    using namespace winrt;
    com_ptr<IAudioSessionEnumerator> sessions;
    if(!manager || FAILED(manager->GetSessionEnumerator(sessions.put()))) return 0;
    int count=0; sessions->GetCount(&count);
    DWORD candidate=0;
    for(int i=0;i<count;++i){
        com_ptr<IAudioSessionControl> base;
        if(FAILED(sessions->GetSession(i,base.put()))) continue;
        AudioSessionState state{};
        if(FAILED(base->GetState(&state)) || state!=AudioSessionStateActive) continue;
        auto session=base.try_as<IAudioSessionControl2>();
        auto meter=base.try_as<IAudioMeterInformation>();
        DWORD pid=0;float level=0;
        if(!session || !meter || FAILED(meter->GetPeakValue(&level)) ||
            FAILED(session->GetProcessId(&pid)) || !pid) continue;
        const bool system=session->IsSystemSoundsSession()==S_OK;
        if(system || level<.0001f) continue;
        handle process(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION,FALSE,pid));
        wchar_t path[1024];DWORD length=1024;
        if(!process || !QueryFullProcessImageNameW(process.get(),0,path,&length))continue;
        auto category=hint.classify(QFileInfo(QString::fromWCharArray(path,length)).fileName(),false,true);
        if(category==Activity::Music || category==Activity::Video){
            if(pid==previous)return pid;
            candidate=pid;
        }
    }
    return candidate;
}

ReactiveAudio::ReactiveAudio(){
    decay.setInterval(32);
    connect(&decay,&QTimer::timeout,this,[this]{apply({});});
    wake=CreateEventW(nullptr,FALSE,FALSE,nullptr);
    worker=std::jthread([this](std::stop_token stop){
        CoInitializeEx(nullptr,COINIT_MULTITHREADED);
        while(!stop.stop_requested() && WaitForSingleObject(wake,INFINITE)==WAIT_OBJECT_0){
            if(stop.stop_requested()) break;
            auto token=generation.load();
            int fps=requestedFps.load();
            if(!fps || token!=generation) continue;
            try {record(token,fps);}
            catch(...){
                QMetaObject::invokeMethod(this,[this,token]{
                    if(token!=generation) return;
                    message="Loopback unavailable · retrying"; emit stateChanged();
                    decay.start();
                    QTimer::singleShot(5000,this,[this,token]{if(token==generation) SetEvent(wake);});
                });
            }
        }
        CoUninitialize();
    });
}
ReactiveAudio::~ReactiveAudio(){
    worker.request_stop(); ++generation; SetEvent(wake); worker.join(); CloseHandle(wake);
}
void ReactiveAudio::reconnect(){
    if(enabled){++generation; SetEvent(wake);}
}
void ReactiveAudio::configure(bool on,int fps,double sensitivity,double smoothing){
    gain=qBound(.1,sensitivity,8.);
    blend=qBound(.05,smoothing,.93);
    fps=qBound(10,fps,60);
    if(enabled==on && quality==fps) return;
    enabled=on; quality=fps;
    requestedFps=on?fps:0; ++generation;
    SetEvent(wake);
    message=on?"Connecting to playback device":"Stopped";
    emit stateChanged();
    if(on) decay.stop(); else if(peak>0) decay.start();
}
void ReactiveAudio::record(int token,int fps){
    using namespace winrt;
    com_ptr<IMMDeviceEnumerator> devices;
    com_ptr<IMMDevice> device;
    com_ptr<IAudioClient> client;
    com_ptr<IAudioCaptureClient> stream;
    check_hresult(CoCreateInstance(__uuidof(MMDeviceEnumerator),nullptr,CLSCTX_ALL,IID_PPV_ARGS(devices.put())));
    check_hresult(devices->GetDefaultAudioEndpoint(eRender,eMultimedia,device.put()));
    check_hresult(device->Activate(__uuidof(IAudioClient),CLSCTX_ALL,nullptr,client.put_void()));
    WAVEFORMATEX *fmt=nullptr;
    check_hresult(client->GetMixFormat(&fmt));
    std::unique_ptr<WAVEFORMATEX,decltype(&CoTaskMemFree)> guard(fmt,CoTaskMemFree);
    bool fp=fmt->wFormatTag==WAVE_FORMAT_IEEE_FLOAT || (fmt->wFormatTag==WAVE_FORMAT_EXTENSIBLE &&
        reinterpret_cast<WAVEFORMATEXTENSIBLE*>(fmt)->SubFormat==KSDATAFORMAT_SUBTYPE_IEEE_FLOAT);
    int bytes=fmt->wBitsPerSample/8;
    if((fp && bytes!=4) || bytes<2 || bytes>4) throw_hresult(E_NOTIMPL);
    handle ready(CreateEventW(nullptr,FALSE,FALSE,nullptr));
    check_hresult(client->Initialize(AUDCLNT_SHAREMODE_SHARED,AUDCLNT_STREAMFLAGS_LOOPBACK|AUDCLNT_STREAMFLAGS_EVENTCALLBACK,0,0,fmt,nullptr));
    check_hresult(client->SetEventHandle(ready.get()));
    check_hresult(client->GetService(IID_PPV_ARGS(stream.put())));
    check_hresult(client->Start());
    QMetaObject::invokeMethod(this,[this,token]{if(token==generation){message="WASAPI loopback"; decay.stop(); emit stateChanged();}});
    // After sustained silence, stop loopback and wake on the endpoint meter.
    // The meter is only a wake-up source. All displayed bands come from PCM.
    com_ptr<IAudioMeterInformation> meter;
    device->Activate(__uuidof(IAudioMeterInformation),CLSCTX_ALL,nullptr,meter.put_void());
    com_ptr<IAudioSessionManager2> sessions;
    device->Activate(__uuidof(IAudioSessionManager2),CLSCTX_ALL,nullptr,sessions.put_void());
    ULONGLONG lastSound=0,lastCheck=0,confirmed=0;
    DWORD previous=0;
    auto eligible=[&]{
        auto now=GetTickCount64();
        if(now-lastCheck>=240){
            PlaybackHint current;
            {std::lock_guard lock(guardHint); current=hint;}
            auto pid=mediaSession(sessions.get(),current,previous);
            if(!pid || pid!=previous) confirmed=0;
            else if(now-lastCheck<750) confirmed=now;
            previous=pid;
            lastCheck=now;
        }
        return confirmed && now-confirmed<800;
    };
    Audio::Samples ring{},pcm{};
    int index=0,frames=0;
    while(token==generation){
        if(meter && (!lastSound || GetTickCount64()-lastSound>1000)){
            check_hresult(client->Stop());
            ring.fill(0);
            frames=0;
            QMetaObject::invokeMethod(this,[this,token]{if(token==generation && peak>0) decay.start();});
            while(token==generation){
                float amplitude=0;
                ++polls;
                check_hresult(meter->GetPeakValue(&amplitude));
                if(amplitude>.0001f && eligible()) break;
                Sleep(260);
            }
            if(token!=generation) return;
            check_hresult(client->Reset());
            check_hresult(client->Start());
            QMetaObject::invokeMethod(this,[this,token]{if(token==generation) decay.stop();});
            lastSound=GetTickCount64();
        }
        if(!eligible() && meter){lastSound=0;continue;}
        DWORD reason=WaitForSingleObject(ready.get(),100);
        if(reason==WAIT_TIMEOUT){
            ring.fill(0);
            QMetaObject::invokeMethod(this,[this,token]{if(token==generation) apply({});});
            continue;
        }
        UINT32 packet=0;
        check_hresult(stream->GetNextPacketSize(&packet));
        while(packet && token==generation){
            BYTE *data=nullptr;
            DWORD flags=0; UINT32 n=0;
            check_hresult(stream->GetBuffer(&data,&n,&flags,nullptr,nullptr));
            if(flags&AUDCLNT_BUFFERFLAGS_DATA_DISCONTINUITY) ring.fill(0);
            for(UINT32 i=0;i<n;++i){
                float sample=0;
                if(!(flags&AUDCLNT_BUFFERFLAGS_SILENT)){
                    for(int ch=0;ch<fmt->nChannels;ch++){
                        auto p=data+i*fmt->nBlockAlign+ch*bytes;
                        if(fp){float f; memcpy(&f,p,4); sample+=f;}
                        else {int v=0; memcpy(reinterpret_cast<char*>(&v)+4-bytes,p,bytes); sample+=v/2147483648.f;}
                    }
                }
                ring[index]=sample/fmt->nChannels;
                index=(index+1)%Audio::N;
            }
            check_hresult(stream->ReleaseBuffer(n));
            ++packets;
            frames+=n;
            if(frames>=int(fmt->nSamplesPerSec)/fps){
                frames%=int(fmt->nSamplesPerSec)/fps;
                std::rotate_copy(ring.begin(),ring.begin()+index,ring.end(),pcm.begin());
                Audio::Bands raw{};
                if(eligible() && std::any_of(pcm.begin(),pcm.end(),[](float s){return std::abs(s)>.00001f;})){
                    lastSound=GetTickCount64();
                    ++transforms;
                    raw=Audio::analyze(pcm,fmt->nSamplesPerSec);
                }
                QMetaObject::invokeMethod(this,[this,token,raw]{if(token==generation) apply(raw);});
            }
            check_hresult(stream->GetNextPacketSize(&packet));
        }
    }
    client->Stop();
}
void ReactiveAudio::apply(Audio::Bands raw){
    double before=peak; peak=0;
    const double step=decay.isActive() ? .96 : 30./std::max(quality,10);
    const double attack=std::pow(blend*.55,step);
    const double release=std::pow(.5+.5*blend,step);
    for(int i=0;i<Audio::count;i++){
        auto &v=values[i];
        double target=std::min(1.,std::sqrt(raw[i]*gain)*(i<7?1.45:1.));
        // Preserve the same attack/release time at 15, 30 and 60 fps.
        double b=target>v ? attack : release;
        v=float(v*b+target*(1-b));
        if(v<.003) v=0;
        peak=qMax(peak,double(v));
    }
    if(!peak) decay.stop();
    if(peak || before) emit frame();
}
QVariantList ReactiveAudio::bands() const {
    QVariantList list;
    for(float v:values) list.append(v);
    return list;
}
