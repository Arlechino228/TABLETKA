#include "systemservices.h"
#include "audio.h"

#include <windows.h>
#include <powrprof.h>
#include <setupapi.h>
#include <winioctl.h>
#include <poclass.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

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
const std::array<Scheme, 3> powerModes{{
    {"power-saver", {0x961cc777, 0x2547, 0x4f9d, {0x81, 0x74, 0x7d, 0x86, 0x18, 0x1b, 0x8a, 0x7a}}},
    {"balanced", {}},
    {"performance", {0xded574b5, 0x45a0, 0x4f42, {0x87, 0x37, 0x46, 0x34, 0x5c, 0x09, 0xc2, 0x38}}},
}};

const char *powerModeFunction(bool write)
{
    SYSTEM_POWER_STATUS status{};
    if (!GetSystemPowerStatus(&status) || status.ACLineStatus > 1)
        return nullptr;
    if (write)
        return status.ACLineStatus ? "PowerSetUserConfiguredACPowerMode" : "PowerSetUserConfiguredDCPowerMode";
    return status.ACLineStatus ? "PowerGetUserConfiguredACPowerMode" : "PowerGetUserConfiguredDCPowerMode";
}

QString currentPowerMode()
{
    const auto name = powerModeFunction(false);
    const auto read = name ? reinterpret_cast<DWORD (WINAPI *)(GUID *)>(
        GetProcAddress(GetModuleHandleW(L"powrprof.dll"), name)) : nullptr;
    GUID mode{};
    if (read && read(&mode) == ERROR_SUCCESS) {
        for (const auto &entry : powerModes) {
            if (IsEqualGUID(mode, entry.id))
                return QString::fromLatin1(entry.name);
        }
    }
    return {};
}

class ShutdownPrivilege
{
public:
    DWORD enable()
    {
        if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_PRIVILEGES | TOKEN_QUERY, &token))
            return GetLastError();
        TOKEN_PRIVILEGES requested{};
        requested.PrivilegeCount = 1;
        if (!LookupPrivilegeValueW(nullptr, L"SeShutdownPrivilege", &requested.Privileges[0].Luid))
            return GetLastError();
        requested.Privileges[0].Attributes = SE_PRIVILEGE_ENABLED;
        DWORD size = sizeof(previous);
        const BOOL adjusted = AdjustTokenPrivileges(token, FALSE, &requested, size, &previous, &size);
        const DWORD error = GetLastError();
        restore = adjusted && error == ERROR_SUCCESS;
        return error;
    }

    ~ShutdownPrivilege()
    {
        if (restore)
            AdjustTokenPrivileges(token, FALSE, &previous, 0, nullptr, nullptr);
        if (token)
            CloseHandle(token);
    }

private:
    HANDLE token = nullptr;
    TOKEN_PRIVILEGES previous{};
    bool restore = false;
};

struct BatteryDetails {
    double watts = -1;
    int design = -1;
    int full = -1;
    int chargeMinutes = -1;
};

BatteryDetails batteryDetails()
{
    const GUID batteryInterface{0x72631e54, 0x78a4, 0x11d0, {0xbc, 0xf7, 0x00, 0xaa, 0x00, 0xb7, 0xb3, 0x2a}};
    const auto devices = SetupDiGetClassDevsW(&batteryInterface, nullptr, nullptr, DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    if (devices == INVALID_HANDLE_VALUE)
        return {};
    BatteryDetails result;
    int batteries = 0;
    for (DWORD i = 0;; ++i) {
        SP_DEVICE_INTERFACE_DATA interface{};
        interface.cbSize = sizeof(interface);
        if (!SetupDiEnumDeviceInterfaces(devices, nullptr, &batteryInterface, i, &interface))
            break;
        DWORD bytes = 0;
        SetupDiGetDeviceInterfaceDetailW(devices, &interface, nullptr, 0, &bytes, nullptr);
        if (bytes < sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W))
            continue;
        std::vector<std::byte> buffer(bytes);
        auto *detail = reinterpret_cast<SP_DEVICE_INTERFACE_DETAIL_DATA_W *>(buffer.data());
        detail->cbSize = sizeof(*detail);
        if (!SetupDiGetDeviceInterfaceDetailW(devices, &interface, detail, bytes, nullptr, nullptr))
            continue;
        const auto battery = CreateFileW(detail->DevicePath, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                         nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (battery == INVALID_HANDLE_VALUE)
            continue;
        ULONG wait = 0;
        BATTERY_QUERY_INFORMATION query{};
        BATTERY_INFORMATION information{};
        if (DeviceIoControl(battery, IOCTL_BATTERY_QUERY_TAG, &wait, sizeof(wait), &query.BatteryTag,
                            sizeof(query.BatteryTag), &bytes, nullptr) && query.BatteryTag
            && DeviceIoControl(battery, IOCTL_BATTERY_QUERY_INFORMATION, &query, sizeof(query), &information,
                               sizeof(information), &bytes, nullptr)
            && (information.Capabilities & BATTERY_SYSTEM_BATTERY)) {
            ++batteries;
            if (!(information.Capabilities & BATTERY_CAPACITY_RELATIVE)) {
                if (information.DesignedCapacity && information.DesignedCapacity < INT_MAX)
                    result.design = int(information.DesignedCapacity);
                if (information.FullChargedCapacity && information.FullChargedCapacity < INT_MAX)
                    result.full = int(information.FullChargedCapacity);
                BATTERY_WAIT_STATUS request{};
                request.BatteryTag = query.BatteryTag;
                BATTERY_STATUS status{};
                if (DeviceIoControl(battery, IOCTL_BATTERY_QUERY_STATUS, &request, sizeof(request), &status,
                                    sizeof(status), &bytes, nullptr) && status.Rate != LONG(BATTERY_UNKNOWN_RATE)) {
                    if (status.Rate != 0)
                        result.watts = std::abs(double(status.Rate)) / 1000;
                    if ((status.PowerState & BATTERY_CHARGING) && status.Rate > 0
                        && result.full > 0 && status.Capacity <= ULONG(result.full))
                        result.chargeMinutes = int(std::ceil((result.full - status.Capacity) * 60.0 / status.Rate));
                }
            }
        }
        CloseHandle(battery);
    }
    SetupDiDestroyDeviceInfoList(devices);
    return batteries == 1 ? result : BatteryDetails{};
}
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
    const auto details = battery >= 0 ? batteryDetails() : BatteryDetails{};
    if (state == QStringLiteral("Charging"))
        minutes = details.chargeMinutes;
    const int health = details.design > 0 && details.full > 0
        ? std::min(100, int(std::round(100.0 * details.full / details.design))) : -1;
    if (m_battery == battery && m_batteryMinutes == minutes && m_plugged == plugged && m_batteryState == state
        && m_watts == details.watts && m_designCapacity == details.design && m_fullChargeCapacity == details.full)
        return;

    m_battery = battery;
    m_batteryMinutes = minutes;
    m_plugged = plugged;
    m_batteryState = state;
    m_watts = details.watts;
    m_health = health;
    m_designCapacity = details.design;
    m_fullChargeCapacity = details.full;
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
    const QString mode = selected == QStringLiteral("balanced") ? currentPowerMode() : QString();
    if (available == m_profiles && selected == m_activeProfile && mode == m_powerMode)
        return;
    m_profiles = available;
    m_activeProfile = selected;
    m_powerMode = mode;
    Q_EMIT changed();
}

QStringList PowerActions::actions() const
{
    QStringList available{QStringLiteral("lock"), QStringLiteral("logout")};
    ShutdownPrivilege privilege;
    if (privilege.enable() != ERROR_SUCCESS)
        return available;
    if (IsPwrShutdownAllowed())
        available << QStringLiteral("shutdown") << QStringLiteral("restart");
    SYSTEM_POWER_CAPABILITIES capabilities{};
    if (IsPwrSuspendAllowed()
        || (GetPwrCapabilities(&capabilities) && capabilities.AoAc))
        available << QStringLiteral("sleep");
    if (IsPwrHibernateAllowed())
        available << QStringLiteral("hibernate");
    return available;
}

void PowerActions::perform(const QString &action, bool confirmed)
{
    const bool lock = action == QStringLiteral("lock");
    const bool logout = action == QStringLiteral("logout");
    if (!lock && !confirmed)
        return;
    if (!actions().contains(action)) {
        m_error = tr("This action is unavailable on this system.");
        Q_EMIT changed();
        return;
    }
    ShutdownPrivilege privilege;
    DWORD error = lock || logout ? ERROR_SUCCESS : privilege.enable();
    if (error == ERROR_SUCCESS) {
        BOOL started = FALSE;
        if (lock) {
            started = LockWorkStation();
        } else if (action == QStringLiteral("sleep") || action == QStringLiteral("hibernate")) {
            started = SetSuspendState(action == QStringLiteral("hibernate"), FALSE, FALSE);
        } else {
            const UINT flag = logout ? EWX_LOGOFF : action == QStringLiteral("restart") ? EWX_REBOOT : EWX_POWEROFF;
            started = ExitWindowsEx(flag, SHTDN_REASON_MAJOR_OTHER | SHTDN_REASON_FLAG_PLANNED);
        }
        if (!started)
            error = GetLastError();
    }
    m_error = error ? tr("Windows could not perform this action (%1).").arg(error) : QString();
    Q_EMIT changed();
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

void PowerActions::setPowerMode(const QString &mode)
{
    refreshProfiles();
    if (m_powerMode.isEmpty())
        return;
    for (const auto &entry : powerModes) {
        if (mode != QLatin1String(entry.name))
            continue;
        const auto name = powerModeFunction(true);
        const auto write = name ? reinterpret_cast<DWORD (WINAPI *)(const GUID *)>(
            GetProcAddress(GetModuleHandleW(L"powrprof.dll"), name)) : nullptr;
        const DWORD error = write ? write(&entry.id) : ERROR_NOT_SUPPORTED;
        m_error = error ? tr("Windows could not change Power Mode (%1).").arg(error) : QString();
        refreshProfiles();
        Q_EMIT changed();
        return;
    }
}
