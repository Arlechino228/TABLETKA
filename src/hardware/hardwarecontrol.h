#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>
#include <qqmlintegration.h>
#include <functional>

class QDBusMessage;
class QProcess;
class QTimer;

class HardwareControl : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(bool staticAura READ staticAura NOTIFY changed)
    Q_PROPERTY(QVariantMap fanCurves READ fanCurves NOTIFY changed)
    Q_PROPERTY(QString fanProfile READ fanProfile NOTIFY changed)
    Q_PROPERTY(QStringList cpuManagers READ cpuManagers NOTIFY changed)
    Q_PROPERTY(bool cpuDrift READ cpuDrift NOTIFY changed)
    Q_PROPERTY(bool cpuPresetSaved READ cpuPresetSaved NOTIFY changed)

public:
    explicit HardwareControl(QObject *parent = nullptr);
    QVariantMap data() const { return m_data; }
    bool available() const { return m_service && !m_cli.isEmpty(); }
    bool busy() const { return m_process != nullptr || m_fanUpdating || m_cpuUpdating; }
    QString error() const { return m_error; }
    bool staticAura() const { return m_staticAura; }
    QVariantMap fanCurves() const { return m_fanCurves; }
    QString fanProfile() const { return m_fanProfile; }
    QStringList cpuManagers() const { return m_cpuManagers; }
    bool cpuDrift() const;
    bool cpuPresetSaved() const { return hasCpuPreset(m_data.value("profile").toString()); }
    Q_INVOKABLE bool hasCpuPreset(const QString &profile) const;

    Q_INVOKABLE void requestFanSpeeds();
    Q_INVOKABLE void setActive(bool active);
    Q_INVOKABLE void setMonitoringSuspended(bool suspended);
    Q_INVOKABLE void setFirmware(const QString &key, int value, bool restore = false);
    Q_INVOKABLE void setProfile(const QString &profile);
    Q_INVOKABLE void setChargeLimit(int value);
    Q_INVOKABLE void setKeyboardBrightness(int value);
    Q_INVOKABLE void setAuraColor(const QString &color);
    Q_INVOKABLE void loadFanProfile(const QString &profile);
    Q_INVOKABLE void setCpuSetting(const QString &key, const QString &value);
    Q_INVOKABLE void saveCpuPreset(bool save);
    Q_INVOKABLE void setCurve(const QString &fan, const QString &profile, const QString &points, const QString &baseline);
    Q_INVOKABLE void enableCurve(const QString &fan, const QString &profile, bool enabled);
    Q_INVOKABLE void resetCurves(const QString &profile);

    static QString validatedCurve(const QString &text, int pointCount);
    static bool validValue(const QVariantMap &attribute, int value);
    static QVariantMap parseSavedCurves(const QString &output);

Q_SIGNALS:
    void fanSpeedsReady(const QVariantMap &speeds);
    void changed();

private Q_SLOTS:
    void servicePropertiesChanged(const QString &interface, const QVariantMap &values, const QStringList &invalidated);

private:
    void refresh();
    void inspectCpuManagers();
    void applyCpu(const QVariantMap &values);
    void discoverAura();
    void refreshFanProfile();
    void sendFanRequest(const QDBusMessage &request, const QString &failure);
    void run(const QStringList &arguments, std::function<void(const QString &)> received = {}, std::function<void(bool)> completed = {});
    QVariantMap m_data;
    QVariantMap m_fanCurves;
    QString m_fanProfile;
    QString m_cli;
    QString m_error;
    QTimer *m_timer;
    bool m_monitoringSuspended = false;
    QProcess *m_process = nullptr;
    bool m_service = false;
    bool m_active = false;
    bool m_fanSampling = false;
    bool m_sampling = false;
    bool m_staticAura = false;
    bool m_fanReload = false;
    bool m_fanUpdating = false;
    bool m_cpuUpdating = false;
    QVariantMap m_expectedCpu;
    QString m_expectedProfile;
    QStringList m_cpuManagers;
    quint64 m_total = 0;
    quint64 m_idle = 0;
    double m_energy = -1;
    qint64 m_energyTime = 0;
};
