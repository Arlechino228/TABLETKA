#pragma once

#include "asushardware.h"
#include <QByteArray>
#include <functional>

namespace WindowsHardware {
enum class AsusMethod : quint32 { Query = 0x53545344, Set = 0x53564544 };
enum class AsusDevice : quint32 {
    CpuFan = 0x00110013, GpuFan = 0x00110014,
    CpuCurve = 0x00110024, GpuCurve = 0x00110025,
    ThermalPolicy = 0x00120075, FanBoost = 0x00110018,
    CpuTemperature = 0x00120094,
    Spl = 0x001200a3, Sppt = 0x001200a0, Fppt = 0x001200c1,
    GpuDynamicBoost = 0x001200c0, GpuThermal = 0x001200c2
};
struct FirmwareReply {
    ProbeState state = ProbeState::Unavailable;
    QByteArray payload;
    quint32 error = 0;
    QString detail;
    QString transport;
    bool ok() const { return state == ProbeState::Available; }
    std::optional<quint32> scalar() const;
    QVariantMap diagnostic() const;
};
// Communication only. Caller policy decides whether writes are permitted.
class AsusTransport {
public:
    virtual ~AsusTransport() = default;
    virtual FirmwareReply exchange(AsusMethod method, AsusDevice device,
                                   const QByteArray &arguments, int responseCapacity) = 0;
};
QByteArray scalarArgument(quint32 value);
QByteArray nativeRequest(AsusMethod method, AsusDevice device, const QByteArray &arguments);
QByteArray curvePayload(const QByteArray &response, QString *error = nullptr);
QString validateCurve(const QByteArray &curve, const QByteArray &factory = {});
QString graphCurve(const QByteArray &curve);
QByteArray graphToCurve(const QString &graph, QString *error);
std::unique_ptr<AsusTransport> createNativeAsusTransport();
// Installed OEM driver transport: no driver is installed or redistributed.
// Publicly observed Windows ATK envelope; ACPI method IDs/curve format are cross-checked
// with Linux protocol references, not source imported from another application.
}
