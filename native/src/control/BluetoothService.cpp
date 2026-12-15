#include "NativePanel.h"
#include <windows.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Devices.Enumeration.h>
#include <winrt/Windows.Devices.Bluetooth.h>
#include <winrt/Windows.Devices.Bluetooth.GenericAttributeProfile.h>
#include <winrt/Windows.Devices.Radios.h>
#include <winrt/Windows.Storage.Streams.h>
#include <bluetoothapis.h>
#include <map>

namespace {
using namespace winrt::Windows::Devices::Enumeration;
using namespace winrt::Windows::Devices::Bluetooth;
using namespace winrt::Windows::Devices::Bluetooth::GenericAttributeProfile;
using namespace winrt::Windows::Devices::Radios;
using namespace winrt::Windows::Storage::Streams;
QString str(winrt::hstring const &name){return QString::fromWCharArray(name.c_str());}
QString symbol(QString name,ULONG cod=0){
    name=name.toLower();
    int major=(cod>>8)&31,minor=(cod>>2)&63;
    if(name.contains("keyboard") || (major==5 && (minor&16)))return "keyboard";
    if(name.contains("mouse") || (major==5 && (minor&32)))return "mouse";
    if(name.contains("speaker") || (major==4 && minor==5))return "speaker";
    if(name.contains("phone") && !name.contains("headphone") || major==2)return "phone";
    if(name.contains("controller") || name.contains("gamepad") || (major==5 && minor==2))return "controller";
    if(major==4 || name.contains("head") || name.contains("buds") || name.contains("pods"))return "headphones";
    return "bluetooth";
}
struct Discovery {
    std::mutex guard;
    QHash<QString,QVariantMap> rows;
    std::function<void()> changed;
};
class BluetoothService final:public Backend {
    std::vector<DeviceWatcher> watchers;
    Radio::StateChanged_revoker radioEvent;
    Radio radioSource{nullptr};
    std::shared_ptr<Discovery> found;
    std::map<QString,GattSession> links;
    QHash<QString,int> battery;
    QHash<QString,QVariantMap> paired;
    QString access;
    void denied(){access="Bluetooth access restricted. Check Windows device privacy and package capabilities.";}
    void stop(){
        for(auto &watch:watchers)try{watch.Stop();}catch(...){}
        watchers.clear();found.reset();
    }
    void discover(){
        stop();
        found=std::make_shared<Discovery>();found->changed=changed;
        for(bool le:{false,true})try{
            auto query=le?BluetoothLEDevice::GetDeviceSelectorFromPairingState(false):BluetoothDevice::GetDeviceSelectorFromPairingState(false);
            auto watcher=DeviceInformation::CreateWatcher(query,winrt::single_threaded_vector<winrt::hstring>(),DeviceInformationKind::AssociationEndpoint);
            watcher.Added([s=found,le](auto const&,DeviceInformation const &info){
                try{
                    QString name=str(info.Name()),id=str(info.Id());
                    if(name.isEmpty() || info.Pairing().IsPaired())return;
                    std::lock_guard lock(s->guard);
                    s->rows[id]={{"key",id},{"name",name},{"icon",symbol(name)},{"le",le},{"group","Available"},{"canPair",info.Pairing().CanPair()}};
                    s->changed();
                }catch(...){}
            });
            watcher.Updated([](auto const&,auto const&){});
            watcher.Removed([s=found](auto const&,DeviceInformationUpdate const &update){
                try{std::lock_guard lock(s->guard);if(s->rows.remove(str(update.Id())))s->changed();}catch(...){}
            });
            watcher.Start();
            watchers.push_back(watcher);
        }catch(...){denied();}
    }
    bool classic(){
        BLUETOOTH_FIND_RADIO_PARAMS p{sizeof(p)};
        HANDLE radio=nullptr;
        auto rad=BluetoothFindFirstRadio(&p,&radio);
        if(rad)BluetoothFindRadioClose(rad);
        BLUETOOTH_DEVICE_SEARCH_PARAMS query{sizeof(query),TRUE,TRUE,FALSE,TRUE,FALSE,0,radio};
        BLUETOOTH_DEVICE_INFO dev{sizeof(dev)};
        if(auto search=BluetoothFindFirstDevice(&query,&dev)){
            do{
                auto name=QString::fromWCharArray(dev.szName);
                if(name.isEmpty()) continue;
                auto id=QString::number(dev.Address.ullLong,16);
                paired[id]={{"key",id},{"name",name},{"icon",symbol(name,dev.ulClassofDevice)},
                    {"group",dev.fConnected?"Connected":"Paired"},{"le",false}};
            }while(BluetoothFindNextDevice(search,&dev));
            BluetoothFindDeviceClose(search);
        }
        if(radio)CloseHandle(radio);
        return radio!=nullptr;
    }
    void enumerate(){
        for(bool le:{false,true})try{
            auto selector=le?BluetoothLEDevice::GetDeviceSelectorFromPairingState(true):BluetoothDevice::GetDeviceSelectorFromPairingState(true);
            auto props=winrt::single_threaded_vector<winrt::hstring>({L"System.Devices.Aep.IsConnected",L"System.Devices.Aep.DeviceAddress"});
            auto devices=DeviceInformation::FindAllAsync(selector,props,DeviceInformationKind::AssociationEndpoint).get();
            for(auto const &item:devices)try{
                QString id=str(item.Id()),name=str(item.Name());
                if(name.isEmpty())continue;
                auto values=item.Properties();
                bool connected=winrt::unbox_value_or<bool>(values.TryLookup(L"System.Devices.Aep.IsConnected"),false);
                auto address=str(winrt::unbox_value_or<winrt::hstring>(values.TryLookup(L"System.Devices.Aep.DeviceAddress"),L""));
                bool valid=false;
                auto classicId=QString::number(address.remove(':').toULongLong(&valid,16),16);
                if(valid && paired.contains(classicId)){
                    if(!le)continue;
                    connected|=paired.value(classicId).value("group")=="Connected";
                    paired.remove(classicId);
                }
                paired[id]={{"key",id},{"name",name},{"icon",symbol(name)},{"le",le},{"group",connected?"Connected":"Paired"}};
            }catch(...){}
        }catch(...){denied();}
    }
    QString deviceAction(QString command,QString key){
        if(command=="pair"){
            if(!found)return "Scan again to pair.";
            {std::lock_guard lock(found->guard);if(!found->rows.contains(key))return "Device left discovery range.";}
            auto info=DeviceInformation::CreateFromIdAsync(winrt::hstring(key.toStdWString()),winrt::single_threaded_vector<winrt::hstring>(),DeviceInformationKind::AssociationEndpoint).get();
            if(!info || !info.Pairing().CanPair())return "Windows cannot pair this device here.";
            auto result=info.Pairing().PairAsync().get().Status();
            if(result!=DevicePairingResultStatus::Paired && result!=DevicePairingResultStatus::AlreadyPaired)
                return QString("Windows did not pair the device (status %1).").arg(int(result));
            stop();
        }else if(command=="release"){
            auto it=links.find(key);
            if(it!=links.end()){it->second.MaintainConnection(false);it->second.Close();links.erase(it);}
        }else if(command=="link" || command=="battery"){
            if(!paired.value(key).value("le").toBool())return "This profile is managed by Windows.";
            auto dev=BluetoothLEDevice::FromIdAsync(winrt::hstring(key.toStdWString())).get();
            if(!dev)return "The Bluetooth device is not accessible.";
            if(command=="link"){
                auto session=GattSession::FromDeviceIdAsync(dev.BluetoothDeviceId()).get();
                if(!session || !session.CanMaintainConnection())return "This device cannot maintain a GATT session.";
                session.MaintainConnection(true);
                links.insert_or_assign(key,session);
            }else{
                auto services=dev.GetGattServicesForUuidAsync(GattServiceUuids::Battery()).get();
                if(services.Status()!=GattCommunicationStatus::Success || !services.Services().Size())return "Battery service unavailable.";
                auto service=services.Services().GetAt(0);
                auto list=service.GetCharacteristicsForUuidAsync(GattCharacteristicUuids::BatteryLevel()).get();
                if(list.Status()!=GattCommunicationStatus::Success || !list.Characteristics().Size())return "Battery level unavailable.";
                auto read=list.Characteristics().GetAt(0).ReadValueAsync(BluetoothCacheMode::Uncached).get();
                if(read.Status()!=GattCommunicationStatus::Success || !read.Value().Length())return "Cannot read battery level.";
                auto percent=DataReader::FromBuffer(read.Value()).ReadByte();
                if(percent<=100)battery[key]=percent;
            }
        }
        return {};
    }
public:
    ~BluetoothService(){stop();for(auto &[id,s]:links)try{s.Close();}catch(...){}}
    QVariantMap run(bool active,bool details,QString command,QVariantMap args) override{
        if(!active){
            stop();radioEvent.revoke();radioSource=nullptr;paired.clear();battery.clear();
            return {};
        }
        if(!details || command=="finish")stop();
        QVariantMap out;
        QString error;
        if(!command.isEmpty())access.clear();
        try{
            if(command=="radio"){
                for(auto const &radio:Radio::GetRadiosAsync().get()){
                    if(radio.Kind()!=RadioKind::Bluetooth)continue;
                    auto rc=radio.SetStateAsync(args["on"].toBool()?RadioState::On:RadioState::Off).get();
                    if(rc!=RadioAccessStatus::Allowed)denied();
                    break;
                }
            }else error=deviceAction(command,args["key"].toString());
        }catch(...){error="Request refused or device unavailable. Check Windows Bluetooth settings.";}
        if(!command.isEmpty() || !details || watchers.empty()){
            paired.clear();
            bool present=classic(),on=present,control=false;
            try{
                for(auto const &radio:Radio::GetRadiosAsync().get())if(radio.Kind()==RadioKind::Bluetooth){
                    if(!radioSource){
                        radioSource=radio;
                        radioEvent=radio.StateChanged(winrt::auto_revoke,[wake=changed](auto const&,auto const&){wake();});
                    }
                    present=true;on=radio.State()==RadioState::On;control=radio.State()==RadioState::Off || on;break;
                }
            }catch(...){denied();}
            enumerate();
            out["on"]=on;out["toggle"]=control;out["adapter"]=present;
            if(!on)stop();
            if(on && details && command=="scan")discover();
            if(!on && details && present)error="Bluetooth is off. Turn it on to discover nearby devices.";
            last=out;
        }else out=last;
        QVariantList rows;
        int connected=0;
        for(auto row:paired){
            auto key=row["key"].toString();
            if(battery.contains(key))row["percent"]=battery[key];
            row["held"]=links.contains(key);
            if(row["group"]=="Connected"){
                ++connected;rows.prepend(row);out["name"]=row["name"];
            }else rows.append(row);
        }
        if(found){
            std::lock_guard lock(found->guard);
            for(auto row:found->rows)if(!paired.contains(row["key"].toString()))rows.append(row);
        }
        out["rows"]=rows;out["connected"]=connected;out["paired"]=paired.size();
        out["scanning"]=!watchers.empty();out["error"]=error.isEmpty()?access:error;
        return out;
    }
private:
    QVariantMap last;
};
}
Backend *bluetoothBackend(){return new BluetoothService;}
