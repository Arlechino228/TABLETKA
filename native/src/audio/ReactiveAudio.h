#pragma once
#include <QTimer>
#include <QVariantList>
#include <thread>
#include <atomic>
#include "Fft.h"
#include "AudioActivity.h"
#include <mutex>

class ReactiveAudio:public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList bands READ bands NOTIFY frame)
    Q_PROPERTY(double level READ level NOTIFY frame)
    Q_PROPERTY(QString status READ status NOTIFY stateChanged)
    Audio::Bands values{};
    QTimer decay;
    std::mutex guardHint;
    PlaybackHint hint;
    double gain=1,blend=.65,peak=0;
    QString message;
    bool enabled=false;
    int quality=0;
    std::atomic_int generation{0},requestedFps{0};
    void *wake=nullptr;
    std::jthread worker;
    void apply(Audio::Bands raw);
    void record(int token,int fps);
public:
    std::atomic_int packets{},transforms{},polls{};
    ReactiveAudio();
    ~ReactiveAudio();
    void reconnect();
    void media(const QVariantMap &data);
    Q_INVOKABLE void rules(QString include,QString exclude);
    double level() const {return peak;}
    QString status() const {return message;}
    QVariantList bands() const;
    Q_INVOKABLE void configure(bool on,int fps,double sensitivity,double smoothing);
signals:
    void frame();
    void stateChanged();
};
