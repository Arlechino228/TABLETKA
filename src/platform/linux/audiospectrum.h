#pragma once

#include <QObject>
#include <QQmlEngine>
#include <QVariantList>
#include <array>
#include <complex>
#include <memory>

class SpectrumAnalyzer
{
public:
    static constexpr int FrameSize = 4096;
    static constexpr int BandCount = 40;
    static constexpr int SampleRate = 48000;
    using Bands = std::array<float, BandCount>;

    SpectrumAnalyzer();
    // Interleaved float stereo. Packing the channels into one complex transform
    // preserves energy from both channels, including out-of-phase stereo.
    const Bands &analyze(const float *stereo);
    static double bandEdge(int index);

private:
    std::array<float, FrameSize> m_window;
    std::array<int, FrameSize> m_order;
    std::array<std::complex<float>, FrameSize / 2> m_twiddle;
    std::array<std::complex<float>, FrameSize> m_fft;
    Bands m_levels{};
};

class AudioSpectrum : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString output READ output WRITE setOutput NOTIFY outputChanged)
    Q_PROPERTY(QVariantList bands READ bands NOTIFY bandsChanged)

public:
    explicit AudioSpectrum(QObject *parent = nullptr);
    ~AudioSpectrum() override;

    bool active() const { return m_active; }
    void setActive(bool active);
    QString output() const { return m_output; }
    void setOutput(const QString &output);
    QVariantList bands() const { return m_bands; }

Q_SIGNALS:
    void activeChanged();
    void outputChanged();
    void bandsChanged();

private:
    struct Capture;
    void restart();

    std::unique_ptr<Capture> m_capture;
    QVariantList m_bands;
    QString m_output;
    quint64 m_generation = 0;
    bool m_active = false;
};
