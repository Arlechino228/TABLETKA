#pragma once

#include "asushardware.h"

#include <QObject>
#include <QThread>
#include <QTimer>
#include <qqmlintegration.h>
#include <atomic>
#include <functional>

class HardwareControl : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap data READ data NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
    Q_PROPERTY(QString diagnostics READ diagnostics NOTIFY changed)
    Q_PROPERTY(QString lastResult READ lastResult NOTIFY changed)
    Q_PROPERTY(bool readOnly READ readOnly WRITE setReadOnly NOTIFY changed)
    Q_PROPERTY(bool readOnlyLocked READ readOnlyLocked CONSTANT)
    Q_PROPERTY(QVariantList presets READ presets NOTIFY changed)
    Q_PROPERTY(QVariantMap automaticProfiles READ automaticProfiles NOTIFY changed)
    Q_PROPERTY(bool applyAtStartup READ applyAtStartup WRITE setApplyAtStartup NOTIFY changed)

public:
    using Factory = std::function<std::unique_ptr<WindowsHardware::Backend>()>;
    explicit HardwareControl(QObject *parent = nullptr);
    HardwareControl(Factory factory, const QString &settingsPath, QObject *parent = nullptr);
    ~HardwareControl() override;

    QVariantMap data() const { return m_snapshot.data; }
    bool busy() const { return m_busy; }
    QString error() const { return m_snapshot.error; }
    QString diagnostics() const { return m_snapshot.diagnostics; }
    QString lastResult() const { return m_lastResult; }
    bool readOnly() const { return m_readOnly; }
    bool readOnlyLocked() const { return m_readOnlyLocked; }
    QVariantList presets() const;
    QVariantMap automaticProfiles() const { return m_automatic; }
    bool applyAtStartup() const { return m_applyAtStartup; }

    Q_INVOKABLE void setActive(bool active);
    Q_INVOKABLE void refresh();
    Q_INVOKABLE void copyDiagnostics() const;
    Q_INVOKABLE void applyPower(const QString &source, const QVariantMap &values);
    Q_INVOKABLE void savePreset(const QString &name, const QString &source);
    Q_INVOKABLE void editPreset(const QString &id, const QString &name, bool duplicate, const QString &source);
    Q_INVOKABLE void deletePreset(const QString &id);
    Q_INVOKABLE void applyPreset(const QString &id, const QString &source);

    Q_INVOKABLE void setAutomaticProfile(const QString &source, const QString &id);
    void setApplyAtStartup(bool enabled);
    void powerSourceChanged(const QString &source, bool startup = false);
    void setReadOnly(bool readOnly);
    void suspend(bool suspended);

Q_SIGNALS:
    void changed();

private:
    class Worker;
    void sample(bool rediscover = false);
    void completed(WindowsHardware::Snapshot snapshot, quint64 epoch, const QString &result = {});
    void persistPresets();
    void maybeApplyAutomatic();
    QVariantMap preset(const QString &id) const;
    QVariantMap powerSettings(const QString &source) const;

    QThread m_thread;
    QTimer m_timer;
    Worker *m_worker;
    WindowsHardware::Snapshot m_snapshot;
    QString m_settingsPath;
    QVariantList m_presets;
    QString m_lastResult;
    QVariantMap m_automatic;
    QString m_lastSource;
    QString m_automaticPending;
    bool m_applyAtStartup = false;
    bool m_active = false;
    bool m_busy = false;
    bool m_pending = false;
    bool m_rediscover = true;
    quint64 m_epoch = 0;
    bool m_suspended = false;
    bool m_readOnly = false;
    bool m_readOnlyLocked = false;
    std::atomic_bool m_writesAllowed = false;
};
