#include "systemservices.h"
#include "audio.h"

#include <windows.h>
#include <powrprof.h>
#include <algorithm>
#include <array>
#include <cmath>

namespace {
struct Scheme {
    const char *name;
    GUID id;
};

const std::array<Scheme, 3> schemes{{
    {"power-saver", {0xa1841308, 0x3541, 0x4fab, {0xbc, 0x81, 0xf7, 0x15, 0x56, 0xf2, 0x0b, 0x4a}}},
    {"balanced", {0x381b4222, 0xf694, 0x41f0, {0x96, 0x85, 0xff, 0x5b, 0xb2, 0x60, 0xdf, 0x2e}}},
    {"performance", {0x8c5e7fda, 0xe8bf, 0x4a96, {0x9a, 0x85, 0xa6, 0xe2, 0x3a, 0x8c, 0x63, 0x5c}}},
}};
}

void SystemStatus::setAudio(WindowsAudio *audio)
{
    m_audio = audio;
    if (audio)
        connect(audio, &WindowsAudio::masterChanged, this, &SystemStatus::changed);
}

int SystemStatus::volume() const
{
    const auto *output = m_audio ? m_audio->defaultOutput() : nullptr;
    return output ? int(std::round(output->volume() * 100 / 65536)) : 0;
}

bool SystemStatus::muted() const
{
    const auto *output = m_audio ? m_audio->defaultOutput() : nullptr;
    return output && output->muted();
}

void SystemStatus::toggleMute()
{
    if (auto *output = m_audio ? m_audio->defaultOutput() : nullptr)
        output->setMuted(!output->muted());
}

void SystemStatus::changeVolume(int delta)
{
    if (auto *output = m_audio ? m_audio->defaultOutput() : nullptr)
        output->setVolume(std::clamp(volume() + double(delta), 0.0, 100.0) * 65536 / 100);
}

void SystemStatus::refreshBattery()
{
    SYSTEM_POWER_STATUS status{};
    int battery = -1;
    int minutes = -1;
    bool plugged = false;
    QString state;
    if (GetSystemPowerStatus(&status) && status.BatteryFlag != 255 && !(status.BatteryFlag & 128)) {
        if (status.BatteryLifePercent <= 100)
            battery = status.BatteryLifePercent;
        plugged = status.ACLineStatus == 1;
        if (status.BatteryFlag & 8)
            state = QStringLiteral("Charging");
        else if (plugged)
            state = battery == 100 ? QStringLiteral("Full") : QStringLiteral("Not charging");
        else if (status.ACLineStatus == 0) {
            state = QStringLiteral("Discharging");
            if (status.BatteryLifeTime != DWORD(-1))
                minutes = int(status.BatteryLifeTime / 60);
        }
    }
    if (m_battery == battery && m_batteryMinutes == minutes && m_plugged == plugged && m_batteryState == state)
        return;

    m_battery = battery;
    m_batteryMinutes = minutes;
    m_plugged = plugged;
    m_batteryState = state;
    Q_EMIT changed();
}

void SystemStatus::setKeepAwake(bool enabled)
{
    if (enabled == m_keepAwake)
        return;
    const auto flags = enabled ? ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED : ES_CONTINUOUS;
    if (SetThreadExecutionState(flags)) {
        m_keepAwake = enabled;
        Q_EMIT changed();
    }
}

void SystemStatus::lock()
{
    LockWorkStation();
}

void PowerActions::refresh()
{
    refreshProfiles();
}

void PowerActions::refreshProfiles()
{
    QStringList available;
    for (ULONG index = 0;; ++index) {
        GUID id{};
        DWORD size = sizeof(id);
        if (PowerEnumerate(nullptr, nullptr, nullptr, ACCESS_SCHEME, index,
                           reinterpret_cast<UCHAR *>(&id), &size) != ERROR_SUCCESS)
            break;

        for (const auto &scheme : schemes) {
            if (IsEqualGUID(id, scheme.id))
                available.append(QString::fromLatin1(scheme.name));
        }
    }
    QString selected;
    GUID *active = nullptr;
    if (PowerGetActiveScheme(nullptr, &active) == ERROR_SUCCESS && active) {
        for (const auto &scheme : schemes) {
            if (IsEqualGUID(*active, scheme.id))
                selected = QString::fromLatin1(scheme.name);
        }
        LocalFree(active);
    }
    if (available == m_profiles && selected == m_activeProfile)
        return;
    m_profiles = available;
    m_activeProfile = selected;
    Q_EMIT changed();
}

void PowerActions::perform(const QString &action, bool)
{
    if (action == QStringLiteral("lock") && !LockWorkStation()) {
        m_error = tr("Windows could not lock the workstation (%1).").arg(GetLastError());
        Q_EMIT changed();
    }
}

void PowerActions::setProfile(const QString &profile)
{
    if (!m_profiles.contains(profile))
        return;

    for (const auto &scheme : schemes) {
        if (profile != QLatin1String(scheme.name))
            continue;
        const DWORD result = PowerSetActiveScheme(nullptr, &scheme.id);
        m_error = result == ERROR_SUCCESS ? QString() : tr("Windows could not change the power plan (%1).").arg(result);
        refreshProfiles();
        Q_EMIT changed();
        return;
    }
}
