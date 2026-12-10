#include "asushardware.h"
#include "asusfirmware.h"

#include <windows.h>
#if __has_include(<d3dkmthk.h>)
#include <winternl.h>
#include <d3dkmthk.h>
#define TABLETKA_WDDM_TELEMETRY
#endif
#include <oleauto.h>
#include <powrprof.h>
#include <tlhelp32.h>
#include <wbemidl.h>
#include <QCoreApplication>
#include <QJsonDocument>
#include <QStringList>
#include <algorithm>
#include <array>
#include <bit>
#include <limits>
#include <utility>
#include <vector>

using namespace WindowsHardware;

namespace {
QString tr(const char *text)
{
    return QCoreApplication::translate("WindowsHardware", text);
}

QString hex(quint32 value)
{
    return QStringLiteral("0x%1").arg(value, 8, 16, QLatin1Char('0'));
}

QString probeLabel(ProbeState state)
{
    switch (state) {
    case ProbeState::Available: return tr("Available");
    case ProbeState::Unsupported: return tr("Unsupported");
    case ProbeState::AccessDenied: return tr("Permission denied");
    case ProbeState::Unavailable: return tr("Unavailable");
    }
    return {};
}

Probe wmiFailure(HRESULT hr)
{
    ProbeState state = ProbeState::Unavailable;
    if (hr == E_ACCESSDENIED || hr == static_cast<HRESULT>(WBEM_E_ACCESS_DENIED))
        state = ProbeState::AccessDenied;
    else if (hr == static_cast<HRESULT>(WBEM_E_INVALID_CLASS)
             || hr == static_cast<HRESULT>(WBEM_E_INVALID_NAMESPACE)
             || hr == static_cast<HRESULT>(WBEM_E_INVALID_METHOD))
        state = ProbeState::Unsupported;
    return {state, 0, hex(quint32(hr))};
}

template<class T>
class ComPtr
{
public:
    ComPtr() = default;
    ~ComPtr() { reset(); }
    ComPtr(const ComPtr &) = delete;
    ComPtr &operator=(const ComPtr &) = delete;
    T *operator->() const { return ptr; }
    T *get() const { return ptr; }
    T **out() { reset(); return &ptr; }
    void reset() { if (ptr) ptr->Release(); ptr = nullptr; }
private:
    T *ptr = nullptr;
};

struct Bstr {
    explicit Bstr(const wchar_t *text) : value(SysAllocString(text)) {}
    ~Bstr() { SysFreeString(value); }
    BSTR value;
};

struct Variant {
    Variant() { VariantInit(&value); }
    ~Variant() { VariantClear(&value); }
    VARIANT value;
};

constexpr wchar_t wmiClass[] = L"AsusAtkWmi_WMNB";
constexpr long timeLimit = 2000;

// Microsoft documents this ABI but some Windows SDKs omit its declaration.
// https://learn.microsoft.com/windows/win32/power/processor-power-information-str
struct WindowsProcessorPowerInformation {
    ULONG Number, MaxMhz, CurrentMhz, MhzLimit, MaxIdleState, CurrentIdleState;
};
static_assert(sizeof(WindowsProcessorPowerInformation) == 24);

bool uintParameter(IWbemClassObject *signature, const wchar_t *name)
{
    CIMTYPE type = 0;
    return signature && SUCCEEDED(signature->Get(name, 0, nullptr, &type, nullptr)) && type == CIM_UINT32;
}

QString signatureText(IWbemClassObject *signature)
{
    if (!signature || FAILED(signature->BeginEnumeration(WBEM_FLAG_NONSYSTEM_ONLY)))
        return QStringLiteral("()");
    QStringList parameters;
    for (;;) {
        BSTR name = nullptr;
        CIMTYPE type = 0;
        if (signature->Next(0, &name, nullptr, &type, nullptr) != WBEM_S_NO_ERROR)
            break;
        parameters.append(QStringLiteral("%1 %2")
                              .arg(type == CIM_UINT32 ? QStringLiteral("uint32") : QString::number(type),
                                   QString::fromWCharArray(name)));
        SysFreeString(name);
    }
    signature->EndEnumeration();
    return QStringLiteral("(%1)").arg(parameters.join(", "));
}

class AsusWmi : public AsusTransport
{
public:
    FirmwareReply exchange(AsusMethod method, AsusDevice device, const QByteArray &arguments, int capacity) override
    {
        // The advertised WMI signature has scalar arguments/results only. Never coerce
        // byte arrays into Control_status or truncate an ASUS curve into a DWORD.
        if (method != AsusMethod::Query || arguments != scalarArgument(0) || capacity < 4)
            return {ProbeState::Unsupported, {}, 0, "WMI scalar contract cannot represent this request", "ASUS WMI COM"};
        if (!m_dsts.get()) return {ProbeState::Unavailable, {}, 0, "WMI not connected", "ASUS WMI COM"};
        const auto probe = read(quint32(device));
        return {probe.state, probe.state == ProbeState::Available ? scalarArgument(probe.status) : QByteArray(),
                0, probe.detail, "ASUS WMI COM"};
    }
    ~AsusWmi()
    {
        reset();
        if (m_initialized)
            CoUninitialize();
    }

    Probe open()
    {
        reset();
        if (!m_initialized) {
            const HRESULT init = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
            if (FAILED(init))
                return wmiFailure(init);
            m_initialized = true;
        }

        ComPtr<IWbemLocator> locator;
        auto hr = CoCreateInstance(CLSID_WbemLocator, nullptr, CLSCTX_INPROC_SERVER,
                                   IID_IWbemLocator, reinterpret_cast<void **>(locator.out()));
        if (FAILED(hr))
            return wmiFailure(hr);
        hr = locator->ConnectServer(Bstr(L"ROOT\\WMI").value, nullptr, nullptr, nullptr,
                                    WBEM_FLAG_CONNECT_USE_MAX_WAIT, nullptr, nullptr, m_service.out());
        if (FAILED(hr))
            return wmiFailure(hr);
        hr = CoSetProxyBlanket(m_service.get(), RPC_C_AUTHN_WINNT, RPC_C_AUTHZ_NONE,
                               nullptr, RPC_C_AUTHN_LEVEL_CALL, RPC_C_IMP_LEVEL_IMPERSONATE, nullptr, EOAC_NONE);
        if (FAILED(hr))
            return wmiFailure(hr);

        ComPtr<IWbemClassObject> definition;
        hr = m_service->GetObject(Bstr(wmiClass).value, 0, nullptr, definition.out(), nullptr);
        if (FAILED(hr))
            return wmiFailure(hr);

        if (SUCCEEDED(definition->BeginMethodEnumeration(0))) {
            for (;;) {
                BSTR name = nullptr;
                ComPtr<IWbemClassObject> input, output;
                if (definition->NextMethod(0, &name, input.out(), output.out()) != WBEM_S_NO_ERROR)
                    break;
                methods.append(QStringLiteral("%1 %2 → %3")
                                   .arg(QString::fromWCharArray(name), signatureText(input.get()), signatureText(output.get())));
                SysFreeString(name);
            }
            definition->EndMethodEnumeration();
        }

        ComPtr<IWbemClassObject> output;
        hr = definition->GetMethod(L"DSTS", 0, m_dsts.out(), output.out());
        if (FAILED(hr))
            return wmiFailure(hr);
        if (!uintParameter(m_dsts.get(), L"Device_ID") || !uintParameter(output.get(), L"device_status"))
            return {ProbeState::Unsupported, 0, tr("Unexpected DSTS signature")};

        ComPtr<IEnumWbemClassObject> instances;
        hr = m_service->CreateInstanceEnum(Bstr(wmiClass).value,
                                           WBEM_FLAG_FORWARD_ONLY | WBEM_FLAG_RETURN_IMMEDIATELY, nullptr,
                                           instances.out());
        if (FAILED(hr))
            return wmiFailure(hr);
        for (int i = 0; i < 8; ++i) {
            ComPtr<IWbemClassObject> instance;
            ULONG count = 0;
            hr = instances->Next(timeLimit, 1, instance.out(), &count);
            if (FAILED(hr) || hr == WBEM_S_TIMEDOUT)
                return wmiFailure(hr);
            if (!count)
                break;
            Variant active, path;
            if (FAILED(instance->Get(L"Active", 0, &active.value, nullptr, nullptr))
                || active.value.vt != VT_BOOL || active.value.boolVal != VARIANT_TRUE
                || FAILED(instance->Get(L"__PATH", 0, &path.value, nullptr, nullptr))
                || path.value.vt != VT_BSTR || !path.value.bstrVal)
                continue;
            if (!m_path.isEmpty()) {
                m_path.clear();
                return {ProbeState::Unavailable, 0, tr("Multiple active ASUS WMI instances")};
            }
            m_path = QString::fromWCharArray(path.value.bstrVal);
        }
        if (m_path.isEmpty())
            return {ProbeState::Unavailable, 0, tr("No active ASUS WMI instance")};
        return {ProbeState::Available, 0, {}};
    }

    Probe read(quint32 device)
    {
        ComPtr<IWbemClassObject> input, output;
        auto hr = m_dsts->SpawnInstance(0, input.out());
        if (FAILED(hr))
            return wmiFailure(hr);

        // WMI represents CIM_UINT32 as VT_I4. Preserve all 32 status bits.
        Variant arg;
        arg.value.vt = VT_I4;
        arg.value.lVal = static_cast<LONG>(device);
        hr = input->Put(L"Device_ID", 0, &arg.value, 0);
        if (FAILED(hr))
            return wmiFailure(hr);
        ComPtr<IWbemCallResult> call;
        hr = m_service->ExecMethod(Bstr(reinterpret_cast<const wchar_t *>(m_path.utf16())).value,
                                   Bstr(L"DSTS").value, WBEM_FLAG_RETURN_IMMEDIATELY, nullptr,
                                   input.get(), nullptr, call.out());
        if (FAILED(hr))
            return wmiFailure(hr);
        hr = call->GetResultObject(timeLimit, output.out());
        if (FAILED(hr) || !output.get())
            return wmiFailure(hr);

        Variant result;
        CIMTYPE type = 0;
        hr = output->Get(L"device_status", 0, &result.value, &type, nullptr);
        if (FAILED(hr))
            return wmiFailure(hr);
        if (type != CIM_UINT32 || (result.value.vt != VT_I4 && result.value.vt != VT_UI4))
            return {ProbeState::Unavailable, 0, tr("Unexpected DSTS result type")};
        return decodeDeviceStatus(result.value.vt == VT_I4 ? quint32(result.value.lVal) : result.value.ulVal);
    }

    QStringList methods;

private:
    void reset()
    {
        m_path.clear();
        methods.clear();
        m_dsts.reset();
        m_service.reset();
    }

    bool m_initialized = false;
    QString m_path;
    ComPtr<IWbemServices> m_service;
    ComPtr<IWbemClassObject> m_dsts;
};

QString biosString(const wchar_t *name)
{
    wchar_t result[256]{};
    DWORD size = sizeof(result);
    if (RegGetValueW(HKEY_LOCAL_MACHINE, L"HARDWARE\\DESCRIPTION\\System\\BIOS", name,
                     RRF_RT_REG_SZ, nullptr, result, &size) != ERROR_SUCCESS)
        return {};
    return QString::fromWCharArray(result).trimmed();
}

QStringList competingProcesses()
{
    QStringList found;
    const HANDLE processes = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (processes == INVALID_HANDLE_VALUE)
        return found;
    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);
    for (BOOL ok = Process32FirstW(processes, &entry); ok; ok = Process32NextW(processes, &entry)) {
        const auto name = QString::fromWCharArray(entry.szExeFile);
        const auto lower = name.toLower();
        if (lower.startsWith("armourycrate") || lower == "ghelper.exe" || lower == "asusoptimization.exe")
            found.append(name);
    }
    CloseHandle(processes);
    found.removeDuplicates();
    return found;
}

struct Device {
    quint32 id;
    const char *label;
    const char *fanKey = nullptr;
};

constexpr std::array devices{
    Device{0x00110013, "CPU fan", "cpuFan"},
    Device{0x00110014, "GPU fan", "gpuFan"},
    Device{0x00110031, "Chassis fan", "chassisFan"},
    Device{0x00110024, "CPU fan curve"},
    Device{0x00110025, "GPU fan curve"},
    Device{0x00120075, "Firmware thermal profile"},
    Device{0x00110018, "Fan boost"},
    Device{0x00110011, "Thermal sensor"}
};

struct CpuSetting {
    const char *key;
    const GUID *id;
};

const GUID boostId{0xbe337238, 0x0d82, 0x4146, {0xa9, 0x60, 0x4f, 0x37, 0x49, 0xd4, 0x70, 0xc7}};
const std::array cpuSettings{
    CpuSetting{"min", &GUID_PROCESSOR_THROTTLE_MINIMUM},
    CpuSetting{"max", &GUID_PROCESSOR_THROTTLE_MAXIMUM},
    CpuSetting{"boost", &boostId}
};

struct Mode {
    const char *key;
    const GUID *id;
};
const GUID efficiencyMode{0x961cc777, 0x2547, 0x4f9d, {0x81, 0x74, 0x7d, 0x86, 0x18, 0x1b, 0x8a, 0x7a}};
const GUID balancedMode{};
const GUID performanceMode{0xded574b5, 0x45a0, 0x4f42, {0x87, 0x37, 0x46, 0x34, 0x5c, 0x09, 0xc2, 0x38}};
const std::array modes{
    Mode{"efficiency", &efficiencyMode},
    Mode{"balanced", &balancedMode},
    Mode{"performance", &performanceMode}
};

std::optional<GUID> activeScheme()
{
    GUID *id = nullptr;
    if (PowerGetActiveScheme(nullptr, &id) != ERROR_SUCCESS || !id)
        return {};
    const GUID copy = *id;
    LocalFree(id);
    return copy;
}

QString schemeKey(const GUID &id)
{
    wchar_t text[40]{};
    StringFromGUID2(id, text, int(std::size(text)));
    return QString::fromWCharArray(text);
}

QString powerError(DWORD error)
{
    return error == ERROR_ACCESS_DENIED || error == ERROR_ACCESS_DISABLED_BY_POLICY
        ? tr("Windows denied access to this power setting (%1).").arg(error)
        : tr("Windows power operation failed (%1).").arg(error);
}

class PowerPolicy
{
    using GetMode = DWORD (WINAPI *)(GUID *);
    using SetMode = DWORD (WINAPI *)(const GUID *);

public:
    QVariantMap read(bool ac, const std::optional<GUID> &scheme) const
    {
        QVariantMap result;
        const auto getMode = modeGetter(ac);
        GUID mode{};
        if (getMode && getMode(&mode) == ERROR_SUCCESS) {
            for (const auto &known : modes) {
                if (IsEqualGUID(mode, *known.id)) {
                    result.insert("mode", QString::fromLatin1(known.key));
                    result.insert("modeWritable", modeSetter(ac) != nullptr);
                }
            }
        }
        if (!scheme)
            return result;
        result.insert("scheme", schemeKey(*scheme));
        for (const auto &setting : cpuSettings) {
            DWORD value = 0;
            if (readIndex(ac, *scheme, *setting.id, value) == ERROR_SUCCESS) {
                const auto key = QString::fromLatin1(setting.key);
                result.insert(key, int(value));
                result.insert(key + "Writable",
                              PowerSettingAccessCheck(ac ? ACCESS_AC_POWER_SETTING_INDEX : ACCESS_DC_POWER_SETTING_INDEX,
                                                      setting.id) == ERROR_SUCCESS);
                if (key == "boost") {
                    QVariantList options;
                    for (ULONG index = 0; index < 32; ++index) {
                        DWORD type = 0, candidate = 0, bytes = sizeof(candidate);
                        const DWORD code = PowerReadPossibleValue(nullptr, &GUID_PROCESSOR_SETTINGS_SUBGROUP,
                            &boostId, &type, index, reinterpret_cast<PUCHAR>(&candidate), &bytes);
                        if (code == ERROR_NO_MORE_ITEMS || code == ERROR_FILE_NOT_FOUND) break;
                        if (code == ERROR_SUCCESS && type == REG_DWORD && bytes == sizeof(DWORD) && candidate <= 6
                            && !options.contains(int(candidate))) options.append(int(candidate));
                    }
                    result.insert("boostOptions", options);
                    if (options.isEmpty()) result.insert("boostWritable", false);
                }
            }
        }
        return result;
    }

    QString apply(bool ac, const QVariantMap &values, const QVariantMap &expected) const
    {
        const auto scheme = activeScheme();
        const auto before = read(ac, scheme);
        if (before.value("scheme") != expected.value("scheme"))
            return tr("The active Windows power plan changed. Review the current settings and try again.");

        struct Update {
            const GUID *id;
            DWORD before;
            DWORD after;
        };
        std::vector<Update> updates;
        const GUID *newMode = nullptr;
        const GUID *previousMode = nullptr;
        for (auto it = values.cbegin(); it != values.cend(); ++it) {
            const auto &key = it.key();
            if (!before.value(key + "Writable").toBool())
                return tr("Windows setting %1 is unavailable or restricted.").arg(key);
            if (before.value(key) != expected.value(key))
                return tr("Windows settings changed. Review the current values and try again.");
            if (it.value() == before.value(key))
                continue;
            if (key == "mode") {
                for (const auto &mode : modes) {
                    if (mode.key == it.value().toString())
                        newMode = mode.id;
                    if (mode.key == before.value(key).toString())
                        previousMode = mode.id;
                }
                if (!newMode || !previousMode)
                    return tr("Invalid Windows power mode.");
                continue;
            }

            const auto setting = std::find_if(cpuSettings.begin(), cpuSettings.end(),
                                              [&key](const auto &s) { return s.key == key; });
            bool ok = false;
            const auto value = it.value().toUInt(&ok);
            const auto old = before.value(key).toUInt();
            if (setting == cpuSettings.end() || !scheme || !ok || it.value().toDouble() != value
                || (key == "boost" ? value > 6 || old > 6 : value > 100 || old > 100))
                return tr("Invalid Windows processor setting.");
            if (key == "boost" && !before.value("boostOptions").toList().contains(int(value)))
                return tr("This boost mode was not enumerated by the active Windows policy.");
            updates.push_back({setting->id, old, value});
        }

        if (values.contains("min") || values.contains("max")) {
            if (!before.contains("min") || !before.contains("max")
                || before.value("min") != expected.value("min") || before.value("max") != expected.value("max"))
                return tr("Current processor bounds changed or could not be read.");
            const int min = values.value("min", before.value("min")).toInt();
            const int max = values.value("max", before.value("max")).toInt();
            if (min > max)
                return tr("Minimum CPU performance must be at or below maximum CPU performance.");
            if (min > before.value("max").toInt() && updates.size() > 1) {
                // Raise the maximum before raising the minimum above its former bound.
                std::stable_partition(updates.begin(), updates.end(), [](const auto &update) {
                    return update.id == &GUID_PROCESSOR_THROTTLE_MAXIMUM;
                });
            }
        }

        const auto sameScheme = [&] {
            const auto current = activeScheme();
            return scheme && current && IsEqualGUID(*scheme, *current);
        };
        DWORD error = ERROR_SUCCESS;
        size_t written = 0;
        for (const auto &update : updates) {
            if (!sameScheme()) {
                error = ERROR_RETRY;
                break;
            }
            error = writeIndex(ac, *scheme, *update.id, update.after);
            if (error != ERROR_SUCCESS)
                break;
            ++written;
        }
        if (error == ERROR_SUCCESS && written)
            error = sameScheme() ? PowerSetActiveScheme(nullptr, &*scheme) : ERROR_RETRY;
        bool modeWritten = false;
        if (error == ERROR_SUCCESS && newMode) {
            error = modeSetter(ac)(newMode);
            modeWritten = error == ERROR_SUCCESS;
        }
        if (error == ERROR_SUCCESS) {
            const auto after = read(ac, activeScheme());
            bool verified = after.value("scheme") == before.value("scheme");
            for (auto it = values.cbegin(); it != values.cend(); ++it)
                verified &= after.value(it.key()) == it.value();
            if (verified)
                return {};
            error = ERROR_WRITE_FAULT;
        }

        bool restored = true;
        if (modeWritten) {
            GUID current{};
            if (modeGetter(ac)(&current) != ERROR_SUCCESS)
                restored = false;
            else if (IsEqualGUID(current, *newMode))
                restored &= modeSetter(ac)(previousMode) == ERROR_SUCCESS;
            else
                restored &= IsEqualGUID(current, *previousMode) != FALSE;
        }
        const bool changedCpu = written != 0;
        while (written) {
            const auto &update = updates[--written];
            DWORD current = 0;
            const DWORD code = readIndex(ac, *scheme, *update.id, current);
            // Do not overwrite another manager's intervening edit.
            if (code != ERROR_SUCCESS || (current != update.before && current != update.after))
                restored = false;
            else if (current == update.after)
                restored &= writeIndex(ac, *scheme, *update.id, update.before) == ERROR_SUCCESS;
        }
        if (changedCpu && sameScheme())
            restored &= PowerSetActiveScheme(nullptr, &*scheme) == ERROR_SUCCESS;
        return restored ? powerError(error) : tr("%1 Some previous values could not be restored.").arg(powerError(error));
    }

private:
    static DWORD readIndex(bool ac, const GUID &scheme, const GUID &setting, DWORD &value)
    {
        return (ac ? PowerReadACValueIndex : PowerReadDCValueIndex)(nullptr, &scheme, &GUID_PROCESSOR_SETTINGS_SUBGROUP,
                                                                    &setting, &value);
    }
    static DWORD writeIndex(bool ac, const GUID &scheme, const GUID &setting, DWORD value)
    {
        return (ac ? PowerWriteACValueIndex : PowerWriteDCValueIndex)(nullptr, &scheme, &GUID_PROCESSOR_SETTINGS_SUBGROUP,
                                                                      &setting, value);
    }
    static GetMode modeGetter(bool ac)
    {
        static const auto getAc = std::bit_cast<GetMode>(GetProcAddress(GetModuleHandleW(L"powrprof.dll"), "PowerGetUserConfiguredACPowerMode"));
        static const auto getDc = std::bit_cast<GetMode>(GetProcAddress(GetModuleHandleW(L"powrprof.dll"), "PowerGetUserConfiguredDCPowerMode"));
        return ac ? getAc : getDc;
    }
    static SetMode modeSetter(bool ac)
    {
        static const auto setAc = std::bit_cast<SetMode>(GetProcAddress(GetModuleHandleW(L"powrprof.dll"), "PowerSetUserConfiguredACPowerMode"));
        static const auto setDc = std::bit_cast<SetMode>(GetProcAddress(GetModuleHandleW(L"powrprof.dll"), "PowerSetUserConfiguredDCPowerMode"));
        return ac ? setAc : setDc;
    }
};

#ifdef TABLETKA_WDDM_TELEMETRY
class DiscreteGpuTemperature
{
public:
    ~DiscreteGpuTemperature() { close(m_adapter); }

    void discover()
    {
        close(std::exchange(m_adapter, 0));
        D3DKMT_ENUMADAPTERS2 enumeration{};
        if (D3DKMTEnumAdapters2(&enumeration) != 0 || !enumeration.NumAdapters || enumeration.NumAdapters > 64)
            return;
        std::vector<D3DKMT_ADAPTERINFO> adapters(enumeration.NumAdapters);
        enumeration.pAdapters = adapters.data();
        if (D3DKMTEnumAdapters2(&enumeration) != 0)
            return;
        bool ambiguous = false;
        for (UINT index = 0; index < enumeration.NumAdapters; ++index) {
            const auto adapter = adapters[index].hAdapter;
            D3DKMT_ADAPTERTYPE type{};
            const D3DKMT_QUERYADAPTERINFO query{adapter, KMTQAITYPE_ADAPTERTYPE, &type, sizeof(type)};
            const bool discrete = D3DKMTQueryAdapterInfo(&query) == 0 && type.HybridDiscrete && !type.SoftwareDevice;
            if (discrete && m_adapter)
                ambiguous = true;
            if (discrete && !m_adapter)
                m_adapter = adapter;
            else
                close(adapter);
        }
        if (ambiguous)
            close(std::exchange(m_adapter, 0));
    }

    bool detected() const { return m_adapter != 0; }

    std::optional<double> read() const
    {
        if (!m_adapter)
            return {};
        D3DKMT_ADAPTER_PERFDATA data{};
        const D3DKMT_QUERYADAPTERINFO query{m_adapter, KMTQAITYPE_ADAPTERPERFDATA, &data, sizeof(data)};
        if (D3DKMTQueryAdapterInfo(&query) != 0 || data.PowerStateOverride != 1
            || data.Temperature == 0 || data.Temperature > 1500)
            return {};
        return data.Temperature / 10.0;
    }

private:
    static void close(D3DKMT_HANDLE adapter)
    {
        if (adapter) {
            const D3DKMT_CLOSEADAPTER data{adapter};
            D3DKMTCloseAdapter(&data);
        }
    }

    D3DKMT_HANDLE m_adapter = 0;
};
#endif

class NativeBackend final : public Backend
{
public:
    Snapshot read(bool rediscover) override
    {
        rediscover |= std::exchange(m_reconnect, false);
        if (rediscover)
            discover();
        Snapshot result{{{"windows", true}, {"model", m_model}, {"bios", m_bios},
                         {"manufacturer", m_manufacturer}, {"competing", m_competing},
                         {"firmware", m_firmware}}, {}, {}};
        QStringList report{
            tr("Manufacturer: %1").arg(m_manufacturer),
            tr("Model: %1").arg(m_model),
            tr("BIOS: %1").arg(m_bios),
            tr("ASUS WMI: %1 %2").arg(probeLabel(m_provider.state), m_provider.detail).trimmed(),
            tr("Firmware profile: N/A"),
            tr("CPU temperature: native endpoint evaluated below"),
            tr("Firmware controls: unverified for this model and BIOS"),
        };
        if (m_provider.state == ProbeState::Available) {
            for (size_t i = 0; i < devices.size(); ++i) {
                const auto &device = devices[i];
                auto &probe = m_probes[i];
                if (!rediscover && device.fanKey && probe.state == ProbeState::Available)
                    probe = m_wmi.read(device.id);
                const auto rpm = device.fanKey && m_knownFans ? fanRpm(probe) : std::nullopt;
                if (rpm)
                    result.data.insert(QString::fromLatin1(device.fanKey), *rpm);
                const QString detail = probe.state == ProbeState::Available
                    ? hex(probe.status) + (rpm ? tr(" (confirmed RPM)") : tr(" (unverified interpretation)")) : probe.detail;
                report.append(QStringLiteral("%1 %2: %3 %4")
                                  .arg(tr(device.label), hex(device.id), probeLabel(probe.state), detail).trimmed());
                if (device.fanKey && probe.state == ProbeState::Unavailable)
                    m_retryDiscovery = true;
            }
        } else if (m_asus) {
            result.error = tr("ASUS WMI: %1 %2").arg(probeLabel(m_provider.state), m_provider.detail).trimmed();
        }
        // Native transport is a fallback for firmware data the scalar WMI provider cannot expose.
        if (m_knownFans && m_native) {
            AsusFirmware native(*m_native);
            const auto temp = native.query(AsusDevice::CpuTemperature);
            const auto raw = temp.scalar();
            if (raw && (*raw & 0xffff0000u) == 0x10000u && (*raw & 0xffffu) > 0 && (*raw & 0xffffu) <= 125)
                result.data.insert("cpuTemp", int(*raw & 0xffffu));
            for (const auto &fan : {std::pair{AsusDevice::CpuFan, "cpuFan"}, std::pair{AsusDevice::GpuFan, "gpuFan"}}) {
                if (result.data.contains(fan.second)) continue;
                const auto response = native.query(fan.first).scalar();
                const auto rpm = response ? fanRpm(decodeDeviceStatus(*response)) : std::nullopt;
                if (rpm) result.data.insert(fan.second, *rpm);
            }
            report.append(QStringLiteral("Native ASUS discovery JSON:\n")
                + QString::fromUtf8(QJsonDocument::fromVariant(m_firmware).toJson()));
            report.append(result.data.contains("cpuTemp") ? tr("CPU temperature: ASUS firmware sensor (not direct AMD Tdie)") : tr("CPU temperature: native endpoint unavailable"));
        }
        if (!m_wmi.methods.isEmpty())
            report.append(QStringList{tr("AsusAtkWmi_WMNB methods (input → output)")} + m_wmi.methods);
        if (!m_competing.isEmpty())
            report.append(tr("Possible competing utilities or services: %1").arg(m_competing.join(", ")));
#ifdef TABLETKA_WDDM_TELEMETRY
        const auto gpuTemperature = m_gpu.read();
        if (gpuTemperature)
            result.data.insert("gpuTemp", *gpuTemperature);
        report.append(gpuTemperature ? tr("GPU temperature sensor: WDDM discrete adapter")
                                     : m_gpu.detected() ? tr("GPU temperature sensor: WDDM reading unavailable")
                                                        : tr("GPU temperature sensor: N/A"));
#else
        report.append(tr("GPU temperature sensor: N/A"));
#endif
        const auto scheme = activeScheme();
        result.data.insert("windowsPower", QVariantMap{{"ac", m_power.read(true, scheme)}, {"dc", m_power.read(false, scheme)}});
        SYSTEM_INFO system{};
        GetNativeSystemInfo(&system);
        if (system.dwNumberOfProcessors > 0 && system.dwNumberOfProcessors <= 256) {
            std::vector<WindowsProcessorPowerInformation> processors(system.dwNumberOfProcessors);
            if (CallNtPowerInformation(ProcessorInformation, nullptr, 0, processors.data(),
                                      ULONG(processors.size() * sizeof(WindowsProcessorPowerInformation))) == 0) {
                double sum = 0;
                bool valid = true;
                for (const auto &processor : processors) {
                    valid &= processor.CurrentMhz > 0 && processor.CurrentMhz <= 10000;
                    sum += processor.CurrentMhz;
                }
                if (valid) result.data.insert("cpuClockMhz", sum / processors.size());
                report.append(tr("CPU clock: Windows-reported mean CurrentMhz, not measured effective clock"));
            }
        }
        result.diagnostics = report.join(QLatin1Char('\n'));
        if (m_retryDiscovery && ++m_retryCount >= 10) {
            m_retryCount = 0;
            m_retryDiscovery = false;
            // Keep normal polls inexpensive and recover a lost provider on the next sample.
            m_reconnect = true;
        }
        return result;
    }

    QString setPower(const QString &source, const QVariantMap &values, const QVariantMap &expected) override
    {
        if (source != "ac" && source != "dc")
            return tr("Invalid power source.");
        return m_power.apply(source == "ac", values, expected);
    }

private:
    void discover()
    {
        m_manufacturer = biosString(L"SystemManufacturer");
        m_model = biosString(L"SystemProductName");
        m_bios = biosString(L"BIOSVersion");
        m_asus = m_manufacturer.contains("ASUSTeK", Qt::CaseInsensitive) || m_manufacturer.compare("ASUS", Qt::CaseInsensitive) == 0;
        m_knownFans = m_asus && validatedFanModel(m_model, m_bios);
        m_competing = m_asus ? competingProcesses() : QStringList{};
#ifdef TABLETKA_WDDM_TELEMETRY
        if (m_knownFans)
            m_gpu.discover();
#endif
        m_provider = m_asus ? m_wmi.open() : Probe{ProbeState::Unsupported, 0, tr("ASUS manufacturer not detected")};
        if (m_provider.state == ProbeState::Available) {
            for (size_t i = 0; i < devices.size(); ++i)
                m_probes[i] = m_wmi.read(devices[i].id);
        }
        m_native = m_asus ? createNativeAsusTransport() : nullptr;
        if (m_native) {
            AsusFirmware firmware(*m_native);
            m_firmware = firmware.discover(m_model, m_bios);
        } else m_firmware = {{"writeValidated", false}, {"reason", "ASUS manufacturer not detected"}};
        m_retryDiscovery = m_provider.state == ProbeState::Unavailable;
        m_retryCount = 0;
    }

    AsusWmi m_wmi;
    std::unique_ptr<AsusTransport> m_native;
    QVariantMap m_firmware;
#ifdef TABLETKA_WDDM_TELEMETRY
    DiscreteGpuTemperature m_gpu;
#endif
    PowerPolicy m_power;
    Probe m_provider;
    std::array<Probe, devices.size()> m_probes{};
    QString m_manufacturer, m_model, m_bios;
    QStringList m_competing;
    bool m_asus = false;
    bool m_knownFans = false;
    bool m_retryDiscovery = false;
    bool m_reconnect = false;
    int m_retryCount = 0;
};
}

Probe WindowsHardware::decodeDeviceStatus(quint32 status)
{
    if (status == 0xfffffffeu || status == 0)
        return {ProbeState::Unsupported, status, hex(status)};
    if (status == std::numeric_limits<quint32>::max())
        return {ProbeState::Unavailable, status, hex(status)};
    if (!(status & 0x00010000u))
        return {ProbeState::Unavailable, status, tr("Missing presence flag (%1)").arg(hex(status))};
    return {ProbeState::Available, status, {}};
}

std::optional<int> WindowsHardware::fanRpm(const Probe &probe)
{
    if (probe.state != ProbeState::Available)
        return {};
    const quint32 count = probe.status & 0xffffu;
    if (count > 150)
        return {};
    return int(count * 100);
}

bool WindowsHardware::validatedFanModel(const QString &model, const QString &bios)
{
    return model.compare("ASUS TUF Gaming A15 FA507NV_FA507NV", Qt::CaseInsensitive) == 0
        && bios.compare("FA507NV.318", Qt::CaseInsensitive) == 0;
}

std::unique_ptr<Backend> WindowsHardware::createBackend()
{
    return std::make_unique<NativeBackend>();
}
