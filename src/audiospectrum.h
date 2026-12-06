#pragma once

#include <QObject>
#include <QQmlEngine>
#include <QVariantList>
#include "spectrumanalyzer.h"
#include <memory>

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
