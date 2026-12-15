#include "BatteryReader.h"
#include <windows.h>
#include <setupapi.h>
#include <initguid.h>
#include <devguid.h>
#include <batclass.h>
#include <powrprof.h>
#include <memory>
#include <vector>

static QString unit(double x,QString suffix,int precision=1){
    return QString::number(x,'f',precision)+suffix;
}
static void inspect(HANDLE device,QVariantMap &out){
    DWORD tag=0,wait=0,returned=0;
    if(!DeviceIoControl(device,IOCTL_BATTERY_QUERY_TAG,&wait,sizeof(wait),&tag,sizeof(tag),&returned,nullptr) || !tag) return;
    BATTERY_QUERY_INFORMATION q{};
    q.BatteryTag=tag;
    auto query=[&](BATTERY_QUERY_INFORMATION_LEVEL level,auto &result){
        q.InformationLevel=level;
        return DeviceIoControl(device,IOCTL_BATTERY_QUERY_INFORMATION,&q,sizeof(q),&result,sizeof(result),&returned,nullptr) && returned==sizeof(result);
    };
    BATTERY_INFORMATION info{};
    if(!query(BatteryInformation,info) || !(info.Capabilities&BATTERY_SYSTEM_BATTERY)) return;
    bool absolute=!(info.Capabilities&BATTERY_CAPACITY_RELATIVE);
    auto valid=[](ULONG n){return n && n!=BATTERY_UNKNOWN_CAPACITY;};
    if(valid(info.FullChargedCapacity) && valid(info.DesignedCapacity))
        out["health"]=unit(100.*info.FullChargedCapacity/info.DesignedCapacity,"%");
    if(absolute && valid(info.DesignedCapacity)) out["design"]=unit(info.DesignedCapacity/1000.," Wh");
    if(absolute && valid(info.FullChargedCapacity)) out["full"]=unit(info.FullChargedCapacity/1000.," Wh");
    if(info.CycleCount && info.CycleCount!=0xffffffff) out["cycles"]=QString::number(info.CycleCount);
    ULONG temp=0;
    if(query(BatteryTemperature,temp) && temp>0 && temp!=0xffffffff) out["temperature"]=unit(temp/10.-273.15," °C");
    BATTERY_WAIT_STATUS req{}; req.BatteryTag=tag;
    BATTERY_STATUS s{};
    if(!DeviceIoControl(device,IOCTL_BATTERY_QUERY_STATUS,&req,sizeof(req),&s,sizeof(s),&returned,nullptr)) return;
    if(s.Voltage && s.Voltage!=BATTERY_UNKNOWN_VOLTAGE) out["voltage"]=unit(s.Voltage/1000.," V",2);
    if(!absolute) return;
    if(s.Capacity!=BATTERY_UNKNOWN_CAPACITY) out["capacity"]=unit(s.Capacity/1000.," Wh");
    if(ULONG(s.Rate)==BATTERY_UNKNOWN_RATE) return;
    out["watts"]=s.Rate/1000.;
    out["rate"]=unit(std::abs(s.Rate/1000.)," W",2);
    out["rateLabel"]=s.Rate>0?"Charge rate":s.Rate<0?"Discharge rate":"Battery rate";
    if(s.Rate>0 && (s.PowerState&BATTERY_CHARGING) && valid(info.FullChargedCapacity) && s.Capacity<info.FullChargedCapacity)
        out["eta"]=QString("≈ %1 min").arg(qCeil(60.*(info.FullChargedCapacity-s.Capacity)/s.Rate));
}
QVariantMap readBattery(){
    QVariantMap out;
    SYSTEM_POWER_CAPABILITIES caps{};
    if(GetPwrCapabilities(&caps)){
        out["sleep"]=bool(caps.SystemS1 || caps.SystemS2 || caps.SystemS3 || caps.AoAc);
        out["hibernate"]=bool(caps.SystemS4 && caps.HiberFilePresent);
    }
    GUID *scheme=nullptr;
    if(PowerGetActiveScheme(nullptr,&scheme)==ERROR_SUCCESS){
        wchar_t name[256]={}; DWORD size=sizeof(name);
        if(PowerReadFriendlyName(nullptr,scheme,nullptr,nullptr,reinterpret_cast<BYTE*>(name),&size)==ERROR_SUCCESS)
            out["plan"]=QString::fromWCharArray(name);
        LocalFree(scheme);
    }
    auto set=SetupDiGetClassDevsW(&GUID_DEVCLASS_BATTERY,nullptr,nullptr,DIGCF_DEVICEINTERFACE|DIGCF_PRESENT);
    if(set==INVALID_HANDLE_VALUE) return out;
    SP_DEVICE_INTERFACE_DATA iface{sizeof(iface)};
    for(DWORD i=0;SetupDiEnumDeviceInterfaces(set,nullptr,&GUID_DEVCLASS_BATTERY,i,&iface);i++){
        DWORD size=0;
        SetupDiGetDeviceInterfaceDetailW(set,&iface,nullptr,0,&size,nullptr);
        if(size<sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W)) continue;
        std::vector<BYTE> buf(size);
        auto detail=reinterpret_cast<SP_DEVICE_INTERFACE_DETAIL_DATA_W*>(buf.data());
        detail->cbSize=sizeof(*detail);
        if(!SetupDiGetDeviceInterfaceDetailW(set,&iface,detail,size,nullptr,nullptr)) continue;
        HANDLE h=CreateFileW(detail->DevicePath,GENERIC_READ|GENERIC_WRITE,FILE_SHARE_READ|FILE_SHARE_WRITE,nullptr,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,nullptr);
        if(h==INVALID_HANDLE_VALUE) continue;
        inspect(h,out); CloseHandle(h);
        if(out.contains("capacity") || out.contains("health")) break;
    }
    SetupDiDestroyDeviceInfoList(set);
    return out;
}
