#pragma once

#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <qqmlintegration.h>

class WindowsAudio;

class SystemStatus : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(int battery READ battery NOTIFY changed)
    Q_PROPERTY(bool charging READ charging NOTIFY changed)
    Q_PROPERTY(QString batteryState READ batteryState NOTIFY changed)
    Q_PROPERTY(int batteryMinutes READ batteryMinutes NOTIFY changed)
    Q_PROPERTY(double batteryWatts READ batteryWatts NOTIFY changed)
    Q_PROPERTY(int batteryHealth READ batteryHealth NOTIFY changed)
    Q_PROPERTY(int volume READ volume NOTIFY changed)
    Q_PROPERTY(bool muted READ muted NOTIFY changed)
    Q_PROPERTY(bool wifi READ wifi NOTIFY changed)
    Q_PROPERTY(bool bluetooth READ bluetooth NOTIFY changed)
    Q_PROPERTY(bool dnd READ dnd NOTIFY changed)
    Q_PROPERTY(bool keepAwake READ keepAwake NOTIFY changed)
    Q_PROPERTY(bool editMode READ editMode NOTIFY changed)
    Q_PROPERTY(bool userIdle READ userIdle NOTIFY changed)
public:
    using QObject::QObject;

    int battery() const { return m_battery; }
    bool charging() const { return m_plugged; }
    QString batteryState() const { return m_batteryState; }
    int batteryMinutes() const { return m_batteryMinutes; }
    double batteryWatts() const { return -1; }
    int batteryHealth() const { return -1; }
    int volume() const;
    bool muted() const;
    void setAudio(WindowsAudio *audio);
    bool wifi() const { return false; }
    bool bluetooth() const { return false; }
    bool dnd() const { return m_dnd; }
    bool keepAwake() const { return m_keepAwake; }
    bool editMode() const { return false; }
    bool userIdle() const { return false; }

    Q_INVOKABLE void refresh() { refreshBattery(); }
    Q_INVOKABLE void refreshBattery();
    Q_INVOKABLE void refreshEditMode() {}
    Q_INVOKABLE bool dndActive(bool = false) const { return dnd(); }
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void changeVolume(int delta);
    Q_INVOKABLE void setWifi(bool) {}
    Q_INVOKABLE void setBluetooth(bool) {}
    Q_INVOKABLE void setDnd(bool on)
    {
        if (m_dnd == on)
            return;
        m_dnd = on;
        Q_EMIT changed();
    }
    Q_INVOKABLE void setKeepAwake(bool enabled);
    Q_INVOKABLE void screenshot() {}
    Q_INVOKABLE void lock();
    Q_INVOKABLE void pickColor() {}

Q_SIGNALS:
    void changed();
    void aboutToScreenshot();
    void brightnessChanged(int percent);
    void colorPicked(const QString &hex);
private:
    QPointer<WindowsAudio> m_audio;
    bool m_dnd = false;
    bool m_keepAwake = false;
    bool m_plugged = false;
    int m_battery = -1;
    int m_batteryMinutes = -1;
    QString m_batteryState;
};

class WifiNetworks : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList networks READ networks NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    using QObject::QObject;
    QVariantList networks() const { return {}; }
    bool busy() const { return false; }
    QString error() const { return tr("Wi-Fi management is unavailable on Windows."); }
    Q_INVOKABLE void refresh(bool = true) {}
    Q_INVOKABLE void connectNetwork(const QString &, const QString &, const QString &) {}
    Q_INVOKABLE void disconnectNetwork(const QString &) {}
Q_SIGNALS:
    void changed();
};

class PowerActions : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QStringList actions READ actions NOTIFY changed)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY changed)
    Q_PROPERTY(QString activeProfile READ activeProfile NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    using QObject::QObject;
    QStringList actions() const { return {QStringLiteral("lock")}; }
    QStringList profiles() const { return m_profiles; }
    QString activeProfile() const { return m_activeProfile; }
    bool busy() const { return false; }
    QString error() const { return m_error; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshProfiles();
    Q_INVOKABLE void perform(const QString &action, bool confirmed = false);
    Q_INVOKABLE void setProfile(const QString &profile);
Q_SIGNALS:
    void changed();
private:
    QStringList m_profiles;
    QString m_activeProfile;
    QString m_error;
};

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
    using QObject::QObject;
    QVariantMap data() const { return {}; }
    bool available() const { return false; }
    bool busy() const { return false; }
    QString error() const { return tr("Hardware controls are unavailable on Windows."); }
    bool staticAura() const { return false; }
    QVariantMap fanCurves() const { return {}; }
    QString fanProfile() const { return {}; }
    QStringList cpuManagers() const { return {}; }
    bool cpuDrift() const { return false; }
    bool cpuPresetSaved() const { return false; }

    Q_INVOKABLE bool hasCpuPreset(const QString &) const { return false; }
    Q_INVOKABLE void setActive(bool) {}
    Q_INVOKABLE void setFirmware(const QString &, int, bool = false) {}
    Q_INVOKABLE void setProfile(const QString &) {}
    Q_INVOKABLE void setChargeLimit(int) {}
    Q_INVOKABLE void setKeyboardBrightness(int) {}
    Q_INVOKABLE void setAuraColor(const QString &) {}
    Q_INVOKABLE void loadFanProfile(const QString &) {}
    Q_INVOKABLE void setCpuSetting(const QString &, const QString &) {}
    Q_INVOKABLE void saveCpuPreset(bool) {}
    Q_INVOKABLE void setCurve(const QString &, const QString &, const QString &, const QString &) {}
    Q_INVOKABLE void enableCurve(const QString &, const QString &, bool) {}
    Q_INVOKABLE void resetCurves(const QString &) {}
Q_SIGNALS:
    void changed();
};

class BluetoothWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
public:
    using QObject::QObject;
    QVariantList devices() const { return {}; }
    Q_INVOKABLE void refresh() {}
Q_SIGNALS:
    void deviceChanged(const QVariantMap &device);
    void devicesChanged();
};

class CameraWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
    Q_PROPERTY(QStringList apps READ apps NOTIFY appsChanged)
public:
    using QObject::QObject;
    QStringList apps() const { return {}; }
Q_SIGNALS:
    void enabledChanged();
    void appsChanged();
private:
    bool m_enabled = false;
};

class CapsLockWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
    Q_PROPERTY(bool on READ on NOTIFY onChanged)
    Q_PROPERTY(bool numLock READ numLock NOTIFY numLockChanged)
public:
    using QObject::QObject;
    bool on() const { return false; }
    bool numLock() const { return false; }
Q_SIGNALS:
    void enabledChanged();
    void onChanged();
    void numLockChanged();
    void capsLockPressed();
    void numLockPressed();
private:
    bool m_enabled = false;
};

class UpdatesWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(QVariantList packages READ packages NOTIFY countChanged)
public:
    using QObject::QObject;
    int count() const { return -1; }
    QVariantList packages() const { return {}; }
    Q_INVOKABLE void upgrade() {}
Q_SIGNALS:
    void enabledChanged();
    void countChanged();
private:
    bool m_enabled = false;
};
