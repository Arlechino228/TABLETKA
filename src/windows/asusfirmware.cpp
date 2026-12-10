#include "asusfirmware.h"
#include <QCoreApplication>
#include <QStringList>

using namespace WindowsHardware;
namespace {
QVariantMap scalarCapability(const FirmwareReply &reply, const QString &detail) {
    const auto value=reply.scalar();
    const auto decoded=value?decodeDeviceStatus(*value):Probe{reply.state,0,reply.detail};
    auto result=reply.diagnostic();
    result["access"]=decoded.state==ProbeState::Available ? "requires-hardware-validation" : "unavailable";
    result["writable"]=false;
    result["reason"]=decoded.state==ProbeState::Available ? detail : decoded.detail;
    return result;
}
int selector(int profile){return profile==1?2:profile==2?1:0;}
}
int AsusFirmware::profileValue(const QString &name) {return name=="balanced"?0:name=="turbo"?1:name=="silent"?2:-1;}
FirmwareReply AsusFirmware::query(AsusDevice device, quint32 argument, bool binary) {
    return m_transport.exchange(AsusMethod::Query,device,scalarArgument(argument),binary?64:16);
}
QVariantMap AsusFirmware::discover(const QString &model,const QString &bios) {
    QVariantMap result{{"transport","native ATKACPI"},{"writeValidated",false},
        {"modelValidated",validatedFanModel(model,bios)},
        {"validationCommand",".\\run-dev.ps1 -ValidateHardware"}};
    const auto mode=query(AsusDevice::ThermalPolicy);
    result["performance"]=scalarCapability(mode,"Write-only candidate: DSTS is presence/status, not current mode. Interactive behavior and recovery validation required");
    result["fanBoost"]=scalarCapability(query(AsusDevice::FanBoost),"Separate legacy fan-boost endpoint; not substituted for thermal policy");
    QVariantMap profiles;
    for (const QString &name:{QStringLiteral("silent"),QStringLiteral("balanced"),QStringLiteral("turbo")}) {
        QVariantMap profile;
        profile["thermalValue"]=profileValue(name);
        profile["requiresAC"]=name=="turbo";
        for (bool gpu:{false,true}) {
            const auto response=query(gpu?AsusDevice::GpuCurve:AsusDevice::CpuCurve,selector(profileValue(name)),true);
            QString error;
            const auto bytes=response.ok()?curvePayload(response.payload,&error):QByteArray();
            if(error.isEmpty()) error=response.ok()?validateCurve(bytes):response.detail;
            auto cap=response.diagnostic();
            cap["access"]=error.isEmpty()?"read-only-factory / custom-write-requires-validation":"unavailable";
            cap["writable"]=false;
            cap["valid"]=error.isEmpty();
            cap["reason"]=error.isEmpty()?"Factory curve read; active custom curve and factory reset behavior require validation":error;
            cap["curveHex"]=QString::fromLatin1(bytes.toHex());
            cap["graph"]=error.isEmpty()?graphCurve(bytes):QString();
            profile[gpu?"gpu":"cpu"]=cap;
        }
        profiles[name]=profile;
    }
    result["profiles"]=profiles;
    struct Limit {const char *key;AsusDevice device;};
    for(const auto &limit:{Limit{"spl",AsusDevice::Spl},Limit{"sppt",AsusDevice::Sppt},Limit{"fppt",AsusDevice::Fppt},
                           Limit{"gpuDynamicBoost",AsusDevice::GpuDynamicBoost},Limit{"gpuThermal",AsusDevice::GpuThermal}}) {
        auto cap=scalarCapability(query(limit.device),"No independently validated FA507NV.318 range/default/restoration contract. DSTS response is not a measured wattage or limit");
        cap["unit"]="unvalidated"; result[limit.key]=cap;
    }
    return result;
}
FirmwareValidationResult AsusFirmware::validateInteractively(const QString &model,const QString &bios,bool ac,
    bool competitorsAcknowledged,const FirmwareValidation &request,const std::function<bool(const QString &)> &confirm,
    const std::function<void(const QVariantMap &)> &observe) {
    FirmwareValidationResult result;
    const int mode=profileValue(request.profile), recovery=profileValue(request.recoveryProfile);
    if(!validatedFanModel(model,bios)||mode<0||recovery<0||!confirm||!observe||!competitorsAcknowledged) {
        result.error="Model/BIOS, explicit recovery preset, confirmations or competitor acknowledgement missing";return result;
    }
    // Always return to a non-Turbo base preset; no automatic recovery of unreadable state.
    if((mode==1&&!ac)||recovery==1){result.error="Turbo requires AC; recovery must be Balanced or Silent";return result;}
    const auto presence=query(AsusDevice::ThermalPolicy).scalar();
    if(!presence||decodeDeviceStatus(*presence).state!=ProbeState::Available) {
        result.error="Thermal policy endpoint is not present";return result;
    }
    // Validate BOTH curves before the first write. Do not repair malformed factory data.
    for(bool gpu:{false,true}) {
        const auto &curve=gpu?request.gpuCurve:request.cpuCurve;
        if(curve.isEmpty())continue;
        const auto response=query(gpu?AsusDevice::GpuCurve:AsusDevice::CpuCurve,selector(mode),true);
        QString error;
        const auto factory=response.ok()?curvePayload(response.payload,&error):QByteArray();
        if(error.isEmpty())error=validateCurve(curve,factory);
        if(!response.ok()||factory.isEmpty()||!error.isEmpty()) {
            result.error="Curve preflight refused: "+(response.ok()?error:response.detail);return result;
        }
    }
    auto write=[&](AsusDevice device,const QByteArray &arguments,const QString &description) {
        if(!confirm(description)) {result.error="Confirmation declined: "+description;return false;}
        const auto reply=m_transport.exchange(AsusMethod::Set,device,arguments,16);
        auto operation=reply.diagnostic();operation["requested"]=description;
        operation["acknowledged"]=reply.scalar()==std::optional<quint32>(1);
        operation["readback"]="Unavailable: acknowledgement is not proof of physical behavior";
        result.operations.append(operation);observe(operation);
        if(!reply.ok()||reply.scalar()!=std::optional<quint32>(1)) {
            result.error="Firmware command failed or did not acknowledge: "+description;return false;
        }
        return true;
    };
    // Fixed ordering: base thermal policy -> independent curves -> explicit recovery preset.
    // The operator observes behavior after every command, before approving the next.
    const bool base=write(AsusDevice::ThermalPolicy,scalarArgument(mode),"Set ASUS thermal policy to "+request.profile);
    bool applied=base;
    if(applied&&!request.cpuCurve.isEmpty())applied=write(AsusDevice::CpuCurve,request.cpuCurve,"Apply CPU fan curve (eight Celsius/eight percent bytes)");
    if(applied&&!request.gpuCurve.isEmpty())applied=write(AsusDevice::GpuCurve,request.gpuCurve,"Apply GPU fan curve (eight Celsius/eight percent bytes)");
    result.completed=applied;
    // A failed call can have side effects. Offer recovery even after missing acknowledgement.
    if(!result.operations.isEmpty())
        result.restored=write(AsusDevice::ThermalPolicy,scalarArgument(recovery),"RECOVERY: select "+request.recoveryProfile+" firmware automatic cooling; not exact previous custom state");
    if(!result.restored&&!result.operations.isEmpty()) result.error+="; recovery NOT acknowledged — use OEM firmware preset controls";
    return result;
}
