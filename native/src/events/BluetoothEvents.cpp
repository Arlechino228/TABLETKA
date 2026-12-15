#include "BluetoothEvents.h"
#include "Dispatch.h"
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Devices.Enumeration.h>
#include <winrt/Windows.Devices.Bluetooth.h>
using namespace winrt::Windows::Devices::Enumeration;
using namespace winrt::Windows::Devices::Bluetooth;
struct BluetoothEvents::Watch:QObject {
    DeviceWatcher watcher{nullptr};
    QHash<QString,QString> names;
    bool ready=false;
    EventManager &events;
    std::shared_ptr<Dispatch<Watch>> route=std::make_shared<Dispatch<Watch>>(this);
    Watch(EventManager &e,bool low):events(e){
        try {
            auto status=BluetoothConnectionStatus::Connected;
            auto selector=low?BluetoothLEDevice::GetDeviceSelectorFromConnectionStatus(status):
                BluetoothDevice::GetDeviceSelectorFromConnectionStatus(status);
            watcher=DeviceInformation::CreateWatcher(selector,winrt::single_threaded_vector<winrt::hstring>(),DeviceInformationKind::AssociationEndpoint);
            watcher.Added([s=route](auto const&,DeviceInformation const &d){
                QString name=QString::fromWCharArray(d.Name().c_str()),key=QString::fromWCharArray(d.Id().c_str());
                s->send([=](Watch &w){
                    if(w.ready && !w.names.contains(key)) w.events.post("device","Bluetooth connected   "+name,2,"bluetooth");
                    w.names[key]=name;
                });
            });
            watcher.Updated([](auto const&,auto const&){});
            watcher.Removed([s=route](auto const&,DeviceInformationUpdate const &d){
                QString key=QString::fromWCharArray(d.Id().c_str());
                s->send([key](Watch &w){
                    if(w.ready && w.names.contains(key)) w.events.post("device","Bluetooth disconnected   "+w.names[key],2,"bluetooth");
                    w.names.remove(key);
                });
            });
            watcher.EnumerationCompleted([s=route](auto const&,auto const&){s->send([](Watch &w){w.ready=true;});});
            watcher.Start();
        }catch(winrt::hresult_error const& e){qInfo("Bluetooth watcher unavailable (0x%08x)",unsigned(e.code().value));}
    }
    ~Watch(){
        route->close();
        try{if(watcher) watcher.Stop();}catch(winrt::hresult_error const&){}
    }
};
BluetoothEvents::BluetoothEvents(EventManager &e,bool enabled):events(e){
    if(enabled){classic=std::make_unique<Watch>(events,false);le=std::make_unique<Watch>(events,true);}
}
BluetoothEvents::~BluetoothEvents()=default;
