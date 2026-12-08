#pragma once

#include <QString>
#include <QVariantMap>
#include <memory>
#include <optional>

namespace WindowsHardware {

enum class ProbeState { Available, Unsupported, Unavailable, AccessDenied };

struct Probe {
    ProbeState state = ProbeState::Unavailable;
    quint32 status = 0;
    QString detail;
};

struct Snapshot {
    QVariantMap data;
    QString diagnostics;
    QString error;
};

Probe decodeDeviceStatus(quint32 status);
std::optional<int> fanRpm(const Probe &probe);
bool validatedFanModel(const QString &model, const QString &bios);

class Backend
{
public:
    virtual ~Backend() = default;
    virtual Snapshot read(bool rediscover) = 0;
    virtual QString setPower(const QString &source, const QVariantMap &values, const QVariantMap &expected) = 0;
};

std::unique_ptr<Backend> createBackend();

}
