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
    Q_PROPERTY(int designCapacity READ designCapacity NOTIFY changed)
    Q_PROPERTY(int fullChargeCapacity READ fullChargeCapacity NOTIFY changed)
    Q_PROPERTY(QString wifiStatus READ wifiStatus NOTIFY changed)
    Q_PROPERTY(QString bluetoothStatus READ bluetoothStatus NOTIFY changed)
    Q_PROPERTY(QString wifiNetwork READ wifiNetwork NOTIFY changed)
    Q_PROPERTY(int wifiSignal READ wifiSignal NOTIFY changed)
    Q_PROPERTY(bool radioBusy READ radioBusy NOTIFY changed)
    Q_PROPERTY(QString radioError READ radioError NOTIFY changed)
    Q_PROPERTY(QVariantList availableNetworks MEMBER m_networks NOTIFY connectionDetailsChanged)
    Q_PROPERTY(QVariantList pairedDevices MEMBER m_devices NOTIFY connectionDetailsChanged)
    Q_PROPERTY(bool connectionDetailsBusy MEMBER m_detailsBusy NOTIFY connectionDetailsChanged)
    Q_PROPERTY(QString connectionDetailsError MEMBER m_detailsError NOTIFY connectionDetailsChanged)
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
    double batteryWatts() const { return m_watts; }
    int batteryHealth() const { return m_health; }
    int designCapacity() const { return m_designCapacity; }
    int fullChargeCapacity() const { return m_fullChargeCapacity; }
    int volume() const;
    bool muted() const;
    void setAudio(WindowsAudio *audio);
    bool wifi() const { return m_wifi == QStringLiteral("on"); }
    bool bluetooth() const { return m_bluetooth == QStringLiteral("on"); }
    QString wifiStatus() const { return m_wifi; }
    QString bluetoothStatus() const { return m_bluetooth; }
    QString wifiNetwork() const { return m_wifiNetwork; }
    int wifiSignal() const { return m_wifiSignal; }
    bool radioBusy() const { return m_radioBusy; }
    QString radioError() const { return m_radioError; }
    bool dnd() const { return m_dnd; }
    bool keepAwake() const { return m_keepAwake; }
    bool editMode() const { return false; }
    bool userIdle() const { return false; }

    Q_INVOKABLE void refresh() { refreshBattery(); refreshRadios(); }
    Q_INVOKABLE void refreshBattery();
    Q_INVOKABLE void refreshEditMode() {}
    Q_INVOKABLE bool dndActive(bool = false) const { return dnd(); }
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void changeVolume(int delta);
    Q_INVOKABLE void setWifi(bool on) { refreshRadios(1, on); }
    Q_INVOKABLE void setBluetooth(bool on) { refreshRadios(2, on); }
    Q_INVOKABLE void openSystemSettings(const QString &page);
    Q_INVOKABLE void refreshNetworks(bool scan = false);
    Q_INVOKABLE void refreshDevices();
    Q_INVOKABLE void changeNetwork(const QString &adapter, const QString &profile, bool disconnect);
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
    void connectionDetailsChanged();
    void aboutToScreenshot();
    void brightnessChanged(int percent);
    void colorPicked(const QString &hex);
private:
    void queryConnectionDetails(const QString &page, bool scan = false,
                                const QString &adapter = {}, const QString &profile = {}, bool disconnect = false);
    void refreshRadios(int change = 0, bool enable = false);
    QPointer<WindowsAudio> m_audio;
    bool m_dnd = false;
    bool m_keepAwake = false;
    bool m_plugged = false;
    int m_battery = -1;
    int m_batteryMinutes = -1;
    double m_watts = -1;
    int m_health = -1;
    int m_designCapacity = -1;
    int m_fullChargeCapacity = -1;
    QString m_batteryState;
    QString m_wifi;
    QString m_bluetooth;
    QString m_wifiNetwork;
    QString m_radioError;
    int m_wifiSignal = -1;
    bool m_radioBusy = false;
    QVariantList m_networks;
    QVariantList m_devices;
    QString m_detailsError;
    bool m_detailsBusy = false;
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
    Q_PROPERTY(QString powerMode READ powerMode NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    using QObject::QObject;
    QStringList actions() const;
    QStringList profiles() const { return m_profiles; }
    QString activeProfile() const { return m_activeProfile; }
    QString powerMode() const { return m_powerMode; }
    bool busy() const { return false; }
    QString error() const { return m_error; }
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshProfiles();
    Q_INVOKABLE void perform(const QString &action, bool confirmed = false);
    Q_INVOKABLE void setProfile(const QString &profile);
    Q_INVOKABLE void setPowerMode(const QString &mode);
Q_SIGNALS:
    void changed();
private:
    QStringList m_profiles;
    QString m_activeProfile;
    QString m_powerMode;
    QString m_error;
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
