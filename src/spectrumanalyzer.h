#pragma once

#include <array>
#include <complex>

class SpectrumAnalyzer
{
public:
    static constexpr int FrameSize = 4096;
    static constexpr int BandCount = 40;
    static constexpr int SampleRate = 48000;
    using Bands = std::array<float, BandCount>;

    explicit SpectrumAnalyzer(int sampleRate = SampleRate);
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
    int m_sampleRate;
};
