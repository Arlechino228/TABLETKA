#include "spectrumanalyzer.h"

#include <QtTest>
#include <algorithm>
#include <cmath>

class AudioSpectrumTest : public QObject
{
    Q_OBJECT

private Q_SLOTS:
    void separatesBassVocalsAndTreble_data()
    {
        QTest::addColumn<int>("sampleRate");
        QTest::newRow("48000 Hz") << 48000;
        QTest::newRow("44100 Hz") << 44100;
        QTest::newRow("16000 Hz") << 16000;
    }

    void separatesBassVocalsAndTreble()
    {
        QFETCH(int, sampleRate);
        constexpr double Tau = 6.283185307179586;
        for (const double frequency : {82.0, 1000.0, 6700.0}) {
            SpectrumAnalyzer analyzer(sampleRate);
            std::array<float, SpectrumAnalyzer::FrameSize * 2> pcm{};
            for (int i = 0; i < SpectrumAnalyzer::FrameSize; ++i) {
                pcm[2 * i] = .42 * std::sin(Tau * frequency * i / sampleRate);
                pcm[2 * i + 1] = -pcm[2 * i];
            }

            const auto response = analyzer.analyze(pcm.data());
            const auto strongest = std::max_element(response.begin(), response.end());
            const int band = std::distance(response.begin(), strongest);
            QVERIFY(*strongest > .4);
            QVERIFY(frequency >= SpectrumAnalyzer::bandEdge(std::max(0, band - 1)));
            QVERIFY(frequency <= SpectrumAnalyzer::bandEdge(std::min(SpectrumAnalyzer::BandCount, band + 2)));
            QVERIFY(response[(band + 15) % response.size()] < *strongest / 2);

            pcm.fill(0);
            const auto release = analyzer.analyze(pcm.data());
            QVERIFY(release[band] > *strongest / 2);
            QVERIFY(release[band] < *strongest);
            for (int frame = 0; frame < 40; ++frame)
                analyzer.analyze(pcm.data());
            QVERIFY(analyzer.analyze(pcm.data())[band] < .001);
        }
    }
};

QTEST_GUILESS_MAIN(AudioSpectrumTest)
#include "tst_audiospectrum.moc"
