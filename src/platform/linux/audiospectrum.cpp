#include "audiospectrum.h"

#include <pulse/pulseaudio.h>
#include <algorithm>
#include <cmath>

namespace {
constexpr double Pi = 3.14159265358979323846;
constexpr int HopSize = SpectrumAnalyzer::FrameSize / 2;
}

double SpectrumAnalyzer::bandEdge(int index)
{
    return 40.0 * std::pow(16000.0 / 40.0, double(index) / BandCount);
}

SpectrumAnalyzer::SpectrumAnalyzer()
{
    for (int i = 0; i < FrameSize; ++i) {
        m_window[i] = 0.5 - 0.5 * std::cos(2 * Pi * i / (FrameSize - 1));
        m_order[i] = i == 0 ? 0 : (m_order[i >> 1] >> 1) | ((i & 1) * (FrameSize / 2));
    }
    for (int i = 0; i < FrameSize / 2; ++i)
        m_twiddle[i] = std::polar(1.0f, float(-2 * Pi * i / FrameSize));
}

const SpectrumAnalyzer::Bands &SpectrumAnalyzer::analyze(const float *stereo)
{
    for (int i = 0; i < FrameSize; ++i)
        m_fft[m_order[i]] = std::complex<float>(stereo[2 * i], stereo[2 * i + 1]) * m_window[i];

    for (int length = 2; length <= FrameSize; length *= 2) {
        const int half = length / 2;
        for (int start = 0; start < FrameSize; start += length) {
            for (int j = 0; j < half; ++j) {
                const auto even = m_fft[start + j];
                const auto odd = m_fft[start + j + half] * m_twiddle[j * FrameSize / length];
                m_fft[start + j] = even + odd;
                m_fft[start + j + half] = even - odd;
            }
        }
    }

    for (int i = 0; i < BandCount; ++i) {
        const int first = std::max(1, int(std::ceil(bandEdge(i) * FrameSize / SampleRate)));
        const int end = std::max(first + 1, int(std::ceil(bandEdge(i + 1) * FrameSize / SampleRate)));
        float power = 0;
        for (int bin = first; bin < end; ++bin)
            power = std::max(power, (std::norm(m_fft[bin]) + std::norm(m_fft[FrameSize - bin])) / 2);
        // Log compression keeps quieter frequencies visible without turning silence into bars.
        const float amplitude = std::sqrt(power) * (4.0f / FrameSize);
        const float decibels = 20 * std::log10(std::max(1e-6f, amplitude));
        const float target = std::clamp((decibels + 66) / 58, 0.0f, 1.0f);
        const float response = target > m_levels[i] ? .65f : .19f;
        m_levels[i] += (target - m_levels[i]) * response;
    }
    return m_levels;
}

struct AudioSpectrum::Capture
{
    Capture(AudioSpectrum *owner, QByteArray outputName, quint64 generation)
        : owner(owner), outputName(std::move(outputName)), generation(generation)
    {
        if (!loop)
            return;
        context = pa_context_new(pa_threaded_mainloop_get_api(loop), "TABLETKA audio spectrum");
        if (!context)
            return;
        pa_context_set_state_callback(context, contextChanged, this);
        if (pa_context_connect(context, nullptr, PA_CONTEXT_NOFLAGS, nullptr) >= 0)
            started = pa_threaded_mainloop_start(loop) == 0;
    }

    ~Capture()
    {
        if (started)
            pa_threaded_mainloop_stop(loop);
        if (stream) {
            pa_stream_disconnect(stream);
            pa_stream_unref(stream);
        }
        if (context) {
            pa_context_disconnect(context);
            pa_context_unref(context);
        }
        if (loop)
            pa_threaded_mainloop_free(loop);
    }

    static void contextChanged(pa_context *context, void *data)
    {
        auto &capture = *static_cast<Capture *>(data);
        if (pa_context_get_state(context) == PA_CONTEXT_READY) {
            auto *operation = pa_context_get_sink_info_by_name(context, capture.outputName.constData(), sinkFound, data);
            if (operation)
                pa_operation_unref(operation);
        } else if (pa_context_get_state(context) == PA_CONTEXT_FAILED) {
            capture.publish({});
        }
    }

    static void sinkFound(pa_context *context, const pa_sink_info *sink, int end, void *data)
    {
        auto &capture = *static_cast<Capture *>(data);
        if (end || !sink || !sink->monitor_source_name || capture.stream)
            return;
        const pa_sample_spec format{PA_SAMPLE_FLOAT32NE, SpectrumAnalyzer::SampleRate, 2};
        capture.stream = pa_stream_new(context, "Output spectrum", &format, nullptr);
        if (!capture.stream)
            return;
        pa_stream_set_read_callback(capture.stream, read, data);
        pa_stream_set_state_callback(capture.stream, streamChanged, data);
        pa_buffer_attr attributes{};
        attributes.maxlength = uint32_t(-1);
        attributes.fragsize = HopSize * sizeof(float) * 2;
        const auto flags = pa_stream_flags_t(PA_STREAM_ADJUST_LATENCY | PA_STREAM_DONT_MOVE);
        pa_stream_connect_record(capture.stream, sink->monitor_source_name, &attributes, flags);
    }

    static void streamChanged(pa_stream *stream, void *data)
    {
        if (pa_stream_get_state(stream) == PA_STREAM_FAILED)
            static_cast<Capture *>(data)->publish({});
    }

    static void read(pa_stream *stream, size_t, void *data)
    {
        auto &capture = *static_cast<Capture *>(data);
        const void *bytes = nullptr;
        size_t length = 0;
        if (pa_stream_peek(stream, &bytes, &length) < 0 || !length)
            return;
        const auto *pcm = static_cast<const float *>(bytes);
        const size_t samples = length / sizeof(float);
        for (size_t offset = 0; offset < samples;) {
            const size_t count = std::min(samples - offset, capture.frame.size() - capture.used);
            auto destination = capture.frame.begin() + capture.used;
            if (pcm)
                std::copy_n(pcm + offset, count, destination);
            else
                std::fill_n(destination, count, 0);
            capture.used += count;
            offset += count;
            if (capture.used == capture.frame.size()) {
                capture.publish(capture.analyzer.analyze(capture.frame.data()));
                std::copy(capture.frame.begin() + HopSize * 2, capture.frame.end(), capture.frame.begin());
                capture.used = HopSize * 2;
            }
        }
        pa_stream_drop(stream);
    }

    void publish(const SpectrumAnalyzer::Bands &levels)
    {
        QMetaObject::invokeMethod(owner, [owner = owner, generation = generation, levels] {
            if (owner->m_generation != generation)
                return;
            QVariantList bands;
            bands.reserve(levels.size());
            for (float level : levels)
                bands.append(level);
            if (bands != owner->m_bands) {
                owner->m_bands = std::move(bands);
                Q_EMIT owner->bandsChanged();
            }
        }, Qt::QueuedConnection);
    }

    AudioSpectrum *owner;
    QByteArray outputName;
    quint64 generation;
    pa_threaded_mainloop *loop = pa_threaded_mainloop_new();
    pa_context *context = nullptr;
    pa_stream *stream = nullptr;
    bool started = false;
    SpectrumAnalyzer analyzer;
    std::array<float, SpectrumAnalyzer::FrameSize * 2> frame{};
    size_t used = 0;
};

AudioSpectrum::AudioSpectrum(QObject *parent) : QObject(parent) {}
AudioSpectrum::~AudioSpectrum() = default;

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
    if (m_active)
        m_capture = std::make_unique<Capture>(this, m_output.isEmpty() ? QByteArray("@DEFAULT_SINK@") : m_output.toUtf8(), m_generation);
}
