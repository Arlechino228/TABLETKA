#include "spectrumanalyzer.h"

#include <algorithm>
#include <cmath>

namespace {
constexpr double Pi = 3.14159265358979323846;
}

double SpectrumAnalyzer::bandEdge(int index)
{
    return 40.0 * std::pow(16000.0 / 40.0, double(index) / BandCount);
}

SpectrumAnalyzer::SpectrumAnalyzer(int sampleRate) : m_sampleRate(std::max(1, sampleRate))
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
        const int endOfSpectrum = FrameSize / 2 + 1;
        const int first = std::clamp(int(std::ceil(bandEdge(i) * FrameSize / m_sampleRate)), 1, endOfSpectrum);
        const int end = std::min(endOfSpectrum, std::max(first + 1, int(std::ceil(bandEdge(i + 1) * FrameSize / m_sampleRate))));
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
