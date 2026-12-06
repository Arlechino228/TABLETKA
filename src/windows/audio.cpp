#include "audio.h"
#include "nativedispatch.h"

#include <QFileInfo>
#include <algorithm>
#include <cmath>
#include <iterator>
#include <windows.h>
#include <mmdeviceapi.h>
#include <propsys.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <functiondiscoverykeys_devpkey.h>
#include <wrl/client.h>
#include <wrl/implements.h>

namespace {
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Make;
using Microsoft::WRL::RuntimeClass;
using Microsoft::WRL::RuntimeClassFlags;
using Microsoft::WRL::ClassicCom;
constexpr double VolumeScale = 65536;

class AudioEvents final : public RuntimeClass<RuntimeClassFlags<ClassicCom>, IMMNotificationClient, IAudioEndpointVolumeCallback>
{
public:
    explicit AudioEvents(std::shared_ptr<NativeDispatch<WindowsAudio>> dispatch,
                        void (*endpoints)(WindowsAudio *), void (*volume)(WindowsAudio *))
        : m_dispatch(std::move(dispatch)), m_endpoints(endpoints), m_volume(volume) {}

    HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow, ERole role, LPCWSTR) override
    {
        if (role == eMultimedia)
            m_dispatch->post(m_endpoints);
        return S_OK;
    }
    HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR, DWORD) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }
    HRESULT STDMETHODCALLTYPE OnNotify(PAUDIO_VOLUME_NOTIFICATION_DATA) override
    {
        m_dispatch->post(m_volume);
        return S_OK;
    }

private:
    std::shared_ptr<NativeDispatch<WindowsAudio>> m_dispatch;
    void (*m_endpoints)(WindowsAudio *);
    void (*m_volume)(WindowsAudio *);
};

QString takeString(LPWSTR value)
{
    const QString text = value ? QString::fromWCharArray(value) : QString();
    CoTaskMemFree(value);
    return text;
}

QString deviceDescription(IMMDevice *device)
{
    ComPtr<IPropertyStore> store;
    if (FAILED(device->OpenPropertyStore(STGM_READ, &store)))
        return {};

    PROPVARIANT value{};
    QString description;
    if (SUCCEEDED(store->GetValue(PKEY_Device_FriendlyName, &value)) && value.vt == VT_LPWSTR)
        description = QString::fromWCharArray(value.pwszVal);
    PropVariantClear(&value);
    return description;
}

QString sessionDescription(IAudioSessionControl2 *session)
{
    LPWSTR label = nullptr;
    if (SUCCEEDED(session->GetDisplayName(&label))) {
        const auto text = takeString(label);
        if (!text.isEmpty() && !text.startsWith(QLatin1Char('@')))
            return text;
    }
    if (session->IsSystemSoundsSession() == S_OK)
        return QObject::tr("System sounds");

    DWORD pid = 0;
    if (FAILED(session->GetProcessId(&pid)) || !pid)
        return {};
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!process)
        return {};
    wchar_t path[32768];
    DWORD size = DWORD(std::size(path));
    const bool ok = QueryFullProcessImageNameW(process, 0, path, &size);
    CloseHandle(process);
    return ok ? QFileInfo(QString::fromWCharArray(path, size)).completeBaseName() : QString();
}
}

struct WindowsVolume::Native
{
    ComPtr<IMMDevice> device;
    ComPtr<IAudioEndpointVolume> endpoint;
    ComPtr<IAudioMeterInformation> meter;
    ComPtr<IAudioSessionControl2> session;
    ComPtr<ISimpleAudioVolume> app;
    ComPtr<AudioEvents> events;
    bool subscribed = false;

    ~Native()
    {
        if (subscribed)
            endpoint->UnregisterControlChangeNotify(events.Get());
    }
};

WindowsVolume::WindowsVolume(QString name, QString description, std::unique_ptr<Native> native, QObject *parent)
    : QObject(parent), m_name(std::move(name)), m_description(std::move(description)), m_native(std::move(native))
{
    sync();
}

WindowsVolume::~WindowsVolume() = default;

QVariantMap WindowsVolume::properties() const
{
    return {{QStringLiteral("application.name"), m_description}};
}

bool WindowsVolume::isDefault() const
{
    return m_native->endpoint.Get() != nullptr;
}

void WindowsVolume::sync()
{
    float scalar = 0;
    BOOL muted = FALSE;
    const auto volumeResult = m_native->endpoint ? m_native->endpoint->GetMasterVolumeLevelScalar(&scalar)
                                                 : m_native->app->GetMasterVolume(&scalar);
    const auto muteResult = m_native->endpoint ? m_native->endpoint->GetMute(&muted) : m_native->app->GetMute(&muted);
    if (SUCCEEDED(volumeResult) && m_volume != std::round(scalar * VolumeScale)) {
        m_volume = std::round(scalar * VolumeScale);
        Q_EMIT volumeChanged();
    }
    if (SUCCEEDED(muteResult) && m_muted != bool(muted)) {
        m_muted = muted;
        Q_EMIT mutedChanged();
    }
    AudioSessionState state;
    if (m_native->session && SUCCEEDED(m_native->session->GetState(&state))) {
        const bool corked = state != AudioSessionStateActive;
        if (m_corked != corked) {
            m_corked = corked;
            Q_EMIT corkedChanged();
        }
    }
}

void WindowsVolume::setVolume(double volume)
{
    if (!std::isfinite(volume))
        return;
    const float scalar = float(std::clamp(volume / VolumeScale, 0.0, 1.0));
    if (m_native->endpoint)
        m_native->endpoint->SetMasterVolumeLevelScalar(scalar, nullptr);
    else
        m_native->app->SetMasterVolume(scalar, nullptr);
    sync();
}

void WindowsVolume::setMuted(bool muted)
{
    if (m_native->endpoint)
        m_native->endpoint->SetMute(muted, nullptr);
    else
        m_native->app->SetMute(muted, nullptr);
    sync();
}

struct WindowsAudio::Native
{
    ComPtr<IMMDeviceEnumerator> enumerator;
    ComPtr<AudioEvents> events;
    std::shared_ptr<NativeDispatch<WindowsAudio>> dispatch;
};

WindowsAudio::WindowsAudio(QObject *parent) : QObject(parent), m_native(std::make_unique<Native>())
{
    connect(&m_sessions, &QTimer::timeout, this, &WindowsAudio::refreshSessions);
    connect(&m_levels, &QTimer::timeout, this, &WindowsAudio::refreshLevels);
    m_sessions.setInterval(650);
    m_levels.setInterval(45);

    m_native->dispatch = std::make_shared<NativeDispatch<WindowsAudio>>(this);
    m_native->events = Make<AudioEvents>(m_native->dispatch, [](WindowsAudio *audio) { audio->refreshEndpoints(); },
                                         [](WindowsAudio *audio) {
        if (audio->m_output)
            audio->m_output->sync();
        if (audio->m_input)
            audio->m_input->sync();
    });
    if (SUCCEEDED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER,
                                    IID_PPV_ARGS(m_native->enumerator.GetAddressOf())))) {
        if (m_native->events)
            m_native->enumerator->RegisterEndpointNotificationCallback(m_native->events.Get());
        refreshEndpoints();
    }
}

WindowsAudio::~WindowsAudio()
{
    m_native->dispatch->close();
    if (m_native->enumerator && m_native->events)
        m_native->enumerator->UnregisterEndpointNotificationCallback(m_native->events.Get());
}

QVariantList WindowsAudio::outputs() const
{
    return m_output ? QVariantList{QVariant::fromValue(m_output)} : QVariantList{};
}

QVariantList WindowsAudio::inputs() const
{
    return m_input ? QVariantList{QVariant::fromValue(m_input)} : QVariantList{};
}

void WindowsAudio::refreshEndpoints()
{
    auto update = [this](EDataFlow flow, WindowsVolume *&current) {
        ComPtr<IMMDevice> device;
        LPWSTR deviceId = nullptr;
        if (SUCCEEDED(m_native->enumerator->GetDefaultAudioEndpoint(flow, eMultimedia, &device)))
            device->GetId(&deviceId);
        const auto name = takeString(deviceId);
        if (current && !name.isEmpty() && current->name() == name)
            return false;

        WindowsVolume *replacement = nullptr;
        if (device && !name.isEmpty()) {
            auto native = std::make_unique<WindowsVolume::Native>();
            if (SUCCEEDED(device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_INPROC_SERVER, nullptr,
                                           reinterpret_cast<void **>(native->endpoint.GetAddressOf())))) {
                device->Activate(__uuidof(IAudioMeterInformation), CLSCTX_INPROC_SERVER, nullptr,
                                 reinterpret_cast<void **>(native->meter.GetAddressOf()));
                native->device = device;
                native->events = m_native->events;
                if (native->events)
                    native->subscribed = SUCCEEDED(native->endpoint->RegisterControlChangeNotify(native->events.Get()));
                auto description = deviceDescription(device.Get());
                if (description.isEmpty())
                    description = flow == eRender ? tr("Default output") : tr("Default input");
                replacement = new WindowsVolume(name, description, std::move(native), this);
            }
        }
        if (!current && !replacement)
            return false;

        if (current)
            current->deleteLater();
        current = replacement;
        return true;
    };
    const bool outputChanged = update(eRender, m_output);
    const bool inputChanged = update(eCapture, m_input);
    if (outputChanged && m_output) {
        connect(m_output, &WindowsVolume::volumeChanged, this, &WindowsAudio::masterChanged);
        connect(m_output, &WindowsVolume::mutedChanged, this, &WindowsAudio::masterChanged);
    }
    if (outputChanged)
        Q_EMIT masterChanged();
    if (outputChanged || inputChanged)
        Q_EMIT endpointsChanged();
    if (m_monitorMic)
        refreshSessions();
    refreshLevels();
}

void WindowsAudio::refreshSessions()
{
    QVariantList found;
    ComPtr<IAudioSessionManager2> manager;
    ComPtr<IAudioSessionEnumerator> sessions;
    int count = 0;
    if (m_monitorMic && m_output &&
        SUCCEEDED(m_output->m_native->device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_INPROC_SERVER, nullptr,
                                                      reinterpret_cast<void **>(manager.GetAddressOf()))) &&
        SUCCEEDED(manager->GetSessionEnumerator(&sessions)) && SUCCEEDED(sessions->GetCount(&count))) {
        for (int index = 0; index < count; ++index) {
            ComPtr<IAudioSessionControl> control;
            ComPtr<IAudioSessionControl2> session;
            AudioSessionState state;
            LPWSTR instance = nullptr;
            if (FAILED(sessions->GetSession(index, &control)) || FAILED(control.As(&session)) ||
                FAILED(session->GetState(&state)) || state == AudioSessionStateExpired ||
                FAILED(session->GetSessionInstanceIdentifier(&instance)))
                continue;
            const auto key = takeString(instance);
            WindowsVolume *volume = nullptr;
            for (const auto &item : m_apps) {
                auto *existing = item.value<WindowsVolume *>();
                if (existing->name() == key) {
                    volume = existing;
                    break;
                }
            }
            if (!volume) {
                auto native = std::make_unique<WindowsVolume::Native>();
                if (FAILED(control.As(&native->app)))
                    continue;
                native->session = session;
                volume = new WindowsVolume(key, sessionDescription(session.Get()), std::move(native), this);
            } else {
                volume->sync();
            }
            found.append(QVariant::fromValue(volume));
        }
    }
    if (found == m_apps)
        return;
    const auto previous = std::exchange(m_apps, found);
    Q_EMIT appsChanged();
    for (const auto &item : previous) {
        if (!found.contains(item))
            item.value<WindowsVolume *>()->deleteLater();
    }
}

void WindowsAudio::refreshLevels()
{
    auto peak = [](WindowsVolume *volume, bool monitor) -> qreal {
        float value = 0;
        if (monitor && volume && volume->m_native->meter &&
            SUCCEEDED(volume->m_native->meter->GetPeakValue(&value)))
            return value;
        return -1;
    };
    const auto mic = peak(m_input, m_monitorMic);
    const auto output = peak(m_output, m_monitorOutput);
    if (mic != m_micLevel || output != m_outputLevel) {
        m_micLevel = mic;
        m_outputLevel = output;
        Q_EMIT levelsChanged();
    }
}

void WindowsAudio::setMonitorMic(bool monitor)
{
    if (m_monitorMic == monitor)
        return;
    m_monitorMic = monitor;
    if (monitor)
        m_sessions.start();
    else
        m_sessions.stop();
    if (m_monitorMic || m_monitorOutput)
        m_levels.start();
    else
        m_levels.stop();
    refreshSessions();
    refreshLevels();
    Q_EMIT monitorMicChanged();
}

void WindowsAudio::setMonitorOutput(bool monitor)
{
    if (m_monitorOutput == monitor)
        return;
    m_monitorOutput = monitor;
    if (m_monitorMic || m_monitorOutput)
        m_levels.start();
    else
        m_levels.stop();
    refreshLevels();
    Q_EMIT monitorOutputChanged();
}
