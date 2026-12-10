#pragma once
#include "asustransport.h"

namespace WindowsHardware {
struct FirmwareValidation {
    QString profile = "balanced";
    QString recoveryProfile = "balanced";
    QByteArray cpuCurve;
    QByteArray gpuCurve;
};
struct FirmwareValidationResult {
    QVariantList operations;
    bool restored = false;
    bool completed = false;
    QString error;
};
class AsusFirmware {
public:
    explicit AsusFirmware(AsusTransport &transport) : m_transport(transport) {}
    QVariantMap discover(const QString &model, const QString &bios);
    FirmwareReply query(AsusDevice device, quint32 argument = 0, bool binary = false);
    static int profileValue(const QString &name);
    // Interactive probe ONLY. No general application/QML write API or automatic replay.
    // Every DEVS request, including recovery, requires separate confirmation.
    FirmwareValidationResult validateInteractively(const QString &model, const QString &bios,
        bool ac, bool competitorsAcknowledged, const FirmwareValidation &request,
        const std::function<bool(const QString &)> &confirm,
        const std::function<void(const QVariantMap &)> &observe);
private:
    AsusTransport &m_transport;
};
}
