#include "asustransport.h"
#include <windows.h>
#include <QtEndian>
#include <QStringList>
#include <algorithm>

using namespace WindowsHardware;
namespace {
bool allowed(AsusDevice device) {
    switch (device) {
    case AsusDevice::CpuFan: case AsusDevice::GpuFan: case AsusDevice::CpuCurve:
    case AsusDevice::GpuCurve: case AsusDevice::ThermalPolicy: case AsusDevice::FanBoost:
    case AsusDevice::CpuTemperature: case AsusDevice::Spl: case AsusDevice::Sppt:
    case AsusDevice::Fppt: case AsusDevice::GpuDynamicBoost: case AsusDevice::GpuThermal: return true;
    }
    return false;
}
class NativeAsusTransport final : public AsusTransport {
public:
    ~NativeAsusTransport() override { if (m_device != INVALID_HANDLE_VALUE) CloseHandle(m_device); }
    FirmwareReply exchange(AsusMethod method, AsusDevice device, const QByteArray &arguments, int responseCapacity) override {
        FirmwareReply reply;
        reply.transport = "ASUS ATKACPI DeviceIoControl";
        const auto request = nativeRequest(method, device, arguments);
        if (request.isEmpty() || responseCapacity < 4 || responseCapacity > 4096) {
            reply.detail = "Invalid allowlisted request or response capacity";
            return reply;
        }
        // Lazy open on the worker; retry discovery after driver reconnect/resume.
        if (m_device == INVALID_HANDLE_VALUE)
            m_device = CreateFileW(L"\\\\.\\ATKACPI", GENERIC_READ | GENERIC_WRITE,
                FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (m_device == INVALID_HANDLE_VALUE) return failure(GetLastError(), "Open installed ASUS device");
        QByteArray output(responseCapacity, '\0');
        DWORD returned = 0;
        // This contract is specific to the installed OEM Windows interface, not a Linux IOCTL.
        if (!DeviceIoControl(m_device, 0x0022240c, const_cast<char *>(request.constData()), DWORD(request.size()),
                             output.data(), DWORD(output.size()), &returned, nullptr)) {
            const DWORD error = GetLastError();
            CloseHandle(m_device); m_device = INVALID_HANDLE_VALUE;
            return failure(error, "ASUS device request");
        }
        if (returned < 4 || returned > DWORD(output.size())) {
            reply.detail = "Invalid returned byte count"; return reply;
        }
        reply.state = ProbeState::Available;
        reply.payload = output.first(returned);
        reply.detail = "Transport completed; firmware result requires semantic validation";
        return reply;
    }
private:
    FirmwareReply failure(DWORD code, const QString &operation) const {
        return {code == ERROR_ACCESS_DENIED ? ProbeState::AccessDenied
                   : code == ERROR_FILE_NOT_FOUND || code == ERROR_PATH_NOT_FOUND ? ProbeState::Unsupported : ProbeState::Unavailable,
            {}, code, operation + QString(" failed (Win32 %1)").arg(code), "ASUS ATKACPI DeviceIoControl"};
    }
    HANDLE m_device = INVALID_HANDLE_VALUE;
};
}
std::optional<quint32> FirmwareReply::scalar() const {
    if (!ok() || payload.size() < 4) return {};
    return qFromLittleEndian<quint32>(payload.constData());
}
QVariantMap FirmwareReply::diagnostic() const {
    const char *stateName = state == ProbeState::Available ? "transport-completed"
        : state == ProbeState::AccessDenied ? "permission-required"
        : state == ProbeState::Unsupported ? "driver-unavailable-or-unsupported" : "error";
    QVariantMap result{{"transport", transport}, {"state", stateName}, {"error", error},
        {"bytes", payload.size()}, {"rawHex", QString::fromLatin1(payload.toHex())}, {"detail", detail}};
    if (const auto raw = scalar()) result.insert("firstWord", *raw);
    return result;
}
QByteArray WindowsHardware::scalarArgument(quint32 value) {
    QByteArray bytes(4, '\0'); qToLittleEndian(value, bytes.data()); return bytes;
}
QByteArray WindowsHardware::nativeRequest(AsusMethod method, AsusDevice device, const QByteArray &arguments) {
    if (!allowed(device) || (method != AsusMethod::Query && method != AsusMethod::Set)) return {};
    const bool curve = device == AsusDevice::CpuCurve || device == AsusDevice::GpuCurve;
    if (method == AsusMethod::Query && arguments.size() != 4) return {};
    if (method == AsusMethod::Set) {
        // Other endpoints are read-only until ranges, units and restoration are verified.
        if (device != AsusDevice::ThermalPolicy && !curve) return {};
        if (curve ? arguments.size() != 16 : arguments.size() != 4) return {};
        if (curve ? !validateCurve(arguments).isEmpty() : qFromLittleEndian<quint32>(arguments.constData()) > 2) return {};
    }
    const auto body = scalarArgument(quint32(device)) + arguments;
    return scalarArgument(quint32(method)) + scalarArgument(quint32(body.size())) + body;
}
QByteArray WindowsHardware::curvePayload(const QByteArray &response, QString *error) {
    if (error) error->clear();
    if (response.size() == 16) return response;
    // Independent read-only captures on FA507NV.318 show zero-extended 64-byte responses.
    if (response.size() == 64 && std::all_of(response.cbegin() + 16, response.cend(), [](char b) { return b == 0; }))
        return response.first(16);
    if (error) *error = "Unrecognized factory curve response: require 16 bytes or 64 bytes with a zero suffix";
    return {};
}
QString WindowsHardware::validateCurve(const QByteArray &curve, const QByteArray &factory) {
    if (curve.size() != 16) return "Exactly eight temperatures and eight duty percentages required";
    for (int i = 0; i < 8; ++i) {
        const int temp = quint8(curve[i]), duty = quint8(curve[8+i]);
        if (temp > 100 || duty > 100) return "Temperature/duty outside the binary format's 0..100 range";
        // Equal temperatures exist in factory tails; Linux permits nondecreasing bins.
        if (i && (temp < quint8(curve[i-1]) || duty < quint8(curve[i+7])))
            return "Temperatures and duty must not decrease";
    }
    if (quint8(curve[7]) == 0 || quint8(curve[15]) == 0) return "Empty curve";
    if (!factory.isEmpty()) {
        const auto error = validateCurve(factory);
        if (!error.isEmpty()) return "Factory baseline invalid: " + error;
        for (int i = 0; i < 8; ++i)
            if (curve[i] != factory[i] || quint8(curve[i+8]) < quint8(factory[i+8]))
                return "Initial validation permits fixed factory temperatures and duty increases only";
    }
    return {};
}
QString WindowsHardware::graphCurve(const QByteArray &curve) {
    if (!validateCurve(curve).isEmpty()) return {};
    QStringList points;
    for (int i=0;i<8;++i) points.append(QString("%1c:%2").arg(quint8(curve[i])).arg(qRound(quint8(curve[i+8])*255.0/100.0)));
    return points.join(',');
}
QByteArray WindowsHardware::graphToCurve(const QString &graph, QString *error) {
    if (error) error->clear();
    const auto tokens=graph.split(',');
    QByteArray bytes(16,'\0');
    bool valid=tokens.size()==8;
    for (int i=0;valid && i<8;++i) {
        const auto values=tokens[i].split("c:");
        if(values.size()!=2){valid=false;break;}
        bool a=false,b=false;const int temp=values[0].toInt(&a),pwm=values[1].toInt(&b);
        valid=a&&b&&temp>=0&&temp<=100&&pwm>=0&&pwm<=255;
        if(valid){bytes[i]=char(temp);bytes[i+8]=char(qRound(pwm*100.0/255.0));}
    }
    const auto detail=valid?validateCurve(bytes):QString("Malformed graph values");
    if (!detail.isEmpty()) {if(error)*error=detail;return {};}
    return bytes;
}
std::unique_ptr<AsusTransport> WindowsHardware::createNativeAsusTransport() { return std::make_unique<NativeAsusTransport>(); }
