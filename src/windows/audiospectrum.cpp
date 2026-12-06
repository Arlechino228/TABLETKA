#include "audiospectrum.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <thread>
#include <windows.h>
#include <audioclient.h>
#include <ks.h>
#include <ksmedia.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

namespace {
using Microsoft::WRL::ComPtr;

class Event
{
public:
    Event() : handle(CreateEventW(nullptr, FALSE, FALSE, nullptr)) {}
    ~Event() { if (handle) CloseHandle(handle); }
    Event(const Event &) = delete;
    Event &operator=(const Event &) = delete;
    const HANDLE handle;
};

enum class Sample { Unsupported, Float32, Pcm16, Pcm24, Pcm32 };

Sample sampleType(const WAVEFORMATEX &format)
{
    bool pcm = format.wFormatTag == WAVE_FORMAT_PCM;
    bool floating = format.wFormatTag == WAVE_FORMAT_IEEE_FLOAT;
    if (format.wFormatTag == WAVE_FORMAT_EXTENSIBLE &&
        format.cbSize >= sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX)) {
        const auto &extended = reinterpret_cast<const WAVEFORMATEXTENSIBLE &>(format);
        pcm = IsEqualGUID(extended.SubFormat, KSDATAFORMAT_SUBTYPE_PCM);
        floating = IsEqualGUID(extended.SubFormat, KSDATAFORMAT_SUBTYPE_IEEE_FLOAT);
    }
    if (floating && format.wBitsPerSample == 32)
        return Sample::Float32;
    if (pcm) {
        switch (format.wBitsPerSample) {
        case 16: return Sample::Pcm16;
        case 24: return Sample::Pcm24;
        case 32: return Sample::Pcm32;
        }
    }
    return Sample::Unsupported;
}

float decode(const BYTE *bytes, Sample sample)
{
    switch (sample) {
    case Sample::Float32: {
        float value;
        std::memcpy(&value, bytes, sizeof(value));
        return std::isfinite(value) ? std::clamp(value, -1.0f, 1.0f) : 0;
    }
    case Sample::Pcm16: {
        int16_t value;
        std::memcpy(&value, bytes, sizeof(value));
        return value / 32768.0f;
    }
    case Sample::Pcm24: {
        int value = int(bytes[0]) | (int(bytes[1]) << 8) | (int(bytes[2]) << 16);
        if (value >= 0x800000)
            value -= 0x1000000;
        return value / 8388608.0f;
    }
    case Sample::Pcm32: {
        int32_t value;
        std::memcpy(&value, bytes, sizeof(value));
        return float(value / 2147483648.0);
    }
    default:
        return 0;
    }
}
}

struct AudioSpectrum::Capture
{
    Capture(AudioSpectrum *owner, QString output, quint64 generation)
        : owner(owner), output(std::move(output)), generation(generation)
    {
        if (stop.handle)
            worker = std::thread([this] { run(); });
    }

    ~Capture()
    {
        if (worker.joinable()) {
            SetEvent(stop.handle);
            worker.join();
        }
    }

    void publish(QVariantList bands)
    {
        QMetaObject::invokeMethod(owner, [owner = owner, generation = generation, bands = std::move(bands)] {
            if (owner->m_generation != generation || owner->m_bands == bands)
                return;
            owner->m_bands = bands;
            Q_EMIT owner->bandsChanged();
        }, Qt::QueuedConnection);
    }

    void run()
    {
        if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED)))
            return;
        capture();
        CoUninitialize();
        publish({});
    }

    void capture()
    {
        const Event available;
        ComPtr<IMMDeviceEnumerator> enumerator;
        ComPtr<IMMDevice> device;
        ComPtr<IAudioClient> client;
        WAVEFORMATEX *mix = nullptr;
        if (!available.handle || FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_INPROC_SERVER,
                                                         IID_PPV_ARGS(enumerator.GetAddressOf()))) ||
            FAILED(enumerator->GetDevice(reinterpret_cast<LPCWSTR>(output.utf16()), &device)) ||
            FAILED(device->Activate(__uuidof(IAudioClient), CLSCTX_INPROC_SERVER, nullptr,
                                   reinterpret_cast<void **>(client.GetAddressOf()))) ||
            FAILED(client->GetMixFormat(&mix)))
            return;

        const std::unique_ptr<WAVEFORMATEX, decltype(&CoTaskMemFree)> format(mix, CoTaskMemFree);
        const auto type = sampleType(*mix);
        const int stride = mix->wBitsPerSample / 8;
        if (type == Sample::Unsupported || !mix->nChannels || !mix->nSamplesPerSec || stride <= 0 ||
            mix->nBlockAlign < mix->nChannels * stride)
            return;

        ComPtr<IAudioCaptureClient> packets;
        constexpr DWORD flags = AUDCLNT_STREAMFLAGS_LOOPBACK | AUDCLNT_STREAMFLAGS_EVENTCALLBACK;
        if (FAILED(client->Initialize(AUDCLNT_SHAREMODE_SHARED, flags, 0, 0, mix, nullptr)) ||
            FAILED(client->SetEventHandle(available.handle)) ||
            FAILED(client->GetService(IID_PPV_ARGS(packets.GetAddressOf()))) ||
            FAILED(client->Start()))
            return;

        const HANDLE events[]{stop.handle, available.handle};
        SpectrumAnalyzer analyzer(mix->nSamplesPerSec);
        std::array<float, SpectrumAnalyzer::FrameSize * 2> frame{};
        constexpr auto hop = SpectrumAnalyzer::FrameSize;
        size_t used = 0;
        bool published = false;
        while (true) {
            const DWORD ready = WaitForMultipleObjects(2, events, FALSE, 300);
            if (ready == WAIT_TIMEOUT) {
                if (published)
                    publish({});
                published = false;
                used = 0;
                continue;
            }
            if (ready != WAIT_OBJECT_0 + 1)
                break;

            UINT32 pending = 0;
            HRESULT result = packets->GetNextPacketSize(&pending);
            while (SUCCEEDED(result) && pending) {
                BYTE *buffer = nullptr;
                UINT32 frames = 0;
                DWORD packetFlags = 0;
                result = packets->GetBuffer(&buffer, &frames, &packetFlags, nullptr, nullptr);
                if (result != S_OK)
                    break;
                if (packetFlags & AUDCLNT_BUFFERFLAGS_DATA_DISCONTINUITY)
                    used = 0;
                for (UINT32 i = 0; i < frames; ++i) {
                    const bool silent = !buffer || (packetFlags & AUDCLNT_BUFFERFLAGS_SILENT);
                    const auto *samples = silent ? nullptr : buffer + size_t(i) * mix->nBlockAlign;
                    const float left = samples ? decode(samples, type) : 0;
                    const float right = samples && mix->nChannels > 1 ? decode(samples + stride, type) : left;
                    frame[used++] = left;
                    frame[used++] = right;
                    if (used == frame.size()) {
                        const auto &levels = analyzer.analyze(frame.data());
                        QVariantList bands;
                        bands.reserve(qsizetype(levels.size()));
                        for (const float level : levels)
                            bands.append(level);
                        publish(std::move(bands));
                        published = true;
                        std::copy(frame.begin() + hop, frame.end(), frame.begin());
                        used = hop;
                    }
                }
                result = packets->ReleaseBuffer(frames);
                if (SUCCEEDED(result))
                    result = packets->GetNextPacketSize(&pending);
                if (WaitForSingleObject(stop.handle, 0) == WAIT_OBJECT_0) {
                    client->Stop();
                    return;
                }
            }
            if (FAILED(result))
                break;
        }
        client->Stop();
    }

    AudioSpectrum *owner;
    QString output;
    quint64 generation;
    Event stop;
    std::thread worker;
};

AudioSpectrum::AudioSpectrum(QObject *parent) : QObject(parent) {}
AudioSpectrum::~AudioSpectrum()
{
    m_capture.reset();
}

void AudioSpectrum::setActive(bool active)
{
    if (m_active == active)
        return;
    m_active = active;
    restart();
    Q_EMIT activeChanged();
}

void AudioSpectrum::setOutput(const QString &output)
{
    if (m_output == output)
        return;
    m_output = output;
    restart();
    Q_EMIT outputChanged();
}

void AudioSpectrum::restart()
{
    ++m_generation;
    m_capture.reset();
    if (!m_bands.isEmpty()) {
        m_bands.clear();
        Q_EMIT bandsChanged();
    }
    if (m_active && !m_output.isEmpty())
        m_capture = std::make_unique<Capture>(this, m_output, m_generation);
}
