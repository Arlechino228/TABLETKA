#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>
#include <memory>
#include <qqmlintegration.h>

class WindowsVolume : public QObject
{
    Q_OBJECT
    QML_ANONYMOUS
    Q_PROPERTY(QString name READ name CONSTANT)
    Q_PROPERTY(QString description READ description CONSTANT)
    Q_PROPERTY(QVariantMap properties READ properties CONSTANT)
    Q_PROPERTY(bool default READ isDefault WRITE setDefault)
    Q_PROPERTY(bool corked MEMBER m_corked NOTIFY corkedChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool muted READ muted WRITE setMuted NOTIFY mutedChanged)
public:
    ~WindowsVolume() override;
    QString name() const { return m_name; }
    QString description() const { return m_description; }
    QVariantMap properties() const;
    bool isDefault() const;
    void setDefault(bool) {} // Only Windows' current default input and output are listed.
    double volume() const { return m_volume; }
    bool muted() const { return m_muted; }
    void setVolume(double volume);
    void setMuted(bool muted);
Q_SIGNALS:
    void volumeChanged();
    void mutedChanged();
    void corkedChanged();

private:
    friend class WindowsAudio;
    struct Native;
    WindowsVolume(QString name, QString description, std::unique_ptr<Native> native, QObject *parent);
    void sync();
    QString m_name;
    QString m_description;
    std::unique_ptr<Native> m_native;
    double m_volume = 0;
    bool m_muted = false;
    bool m_corked = false;
};

class WindowsAudio : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList outputs READ outputs NOTIFY endpointsChanged)
    Q_PROPERTY(QVariantList inputs READ inputs NOTIFY endpointsChanged)
    Q_PROPERTY(QVariantList apps READ apps NOTIFY appsChanged)
    Q_PROPERTY(WindowsVolume *defaultOutput READ defaultOutput NOTIFY endpointsChanged)
    Q_PROPERTY(WindowsVolume *defaultInput READ defaultInput NOTIFY endpointsChanged)
    Q_PROPERTY(bool monitorMic READ monitorMic WRITE setMonitorMic NOTIFY monitorMicChanged)
    Q_PROPERTY(bool monitorOutput READ monitorOutput WRITE setMonitorOutput NOTIFY monitorOutputChanged)
    Q_PROPERTY(qreal micLevel READ micLevel NOTIFY levelsChanged)
    Q_PROPERTY(qreal outputLevel READ outputLevel NOTIFY levelsChanged)
public:
    explicit WindowsAudio(QObject *parent = nullptr);
    ~WindowsAudio() override;
    QVariantList outputs() const;
    QVariantList inputs() const;
    QVariantList apps() const { return m_apps; }
    WindowsVolume *defaultOutput() const { return m_output; }
    WindowsVolume *defaultInput() const { return m_input; }
    bool monitorMic() const { return m_monitorMic; }
    bool monitorOutput() const { return m_monitorOutput; }
    void setMonitorMic(bool monitor);
    void setMonitorOutput(bool monitor);
    qreal micLevel() const { return m_micLevel; }
    qreal outputLevel() const { return m_outputLevel; }

Q_SIGNALS:
    void endpointsChanged();
    void masterChanged();
    void appsChanged();
    void monitorMicChanged();
    void monitorOutputChanged();
    void levelsChanged();

private:
    void refreshEndpoints();
    void refreshSessions();
    void refreshLevels();
    struct Native;
    std::unique_ptr<Native> m_native;
    WindowsVolume *m_output = nullptr;
    WindowsVolume *m_input = nullptr;
    QVariantList m_apps;
    QTimer m_sessions;
    QTimer m_levels;
    qreal m_micLevel = -1;
    qreal m_outputLevel = -1;
    bool m_monitorMic = false;
    bool m_monitorOutput = false;
};
