#include "windowshardwarecontrol.h"
#include "appconfig.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QSettings>
#include <QUuid>
#include <utility>

class HardwareControl::Worker : public QObject
{
public:
    explicit Worker(Factory factory) : factory(std::move(factory)) {}
    WindowsHardware::Backend &backend()
    {
        if (!instance)
            instance = factory();
        return *instance;
    }

private:
    Factory factory;
    std::unique_ptr<WindowsHardware::Backend> instance;
};

HardwareControl::HardwareControl(QObject *parent)
    : HardwareControl(WindowsHardware::createBackend, AppConfig::defaultPath(), parent)
{
}

HardwareControl::HardwareControl(Factory factory, const QString &settingsPath, QObject *parent)
    : QObject(parent), m_worker(new Worker(std::move(factory))), m_settingsPath(settingsPath)
{
    m_snapshot.data.insert("windows", true);
    const QSettings settings(m_settingsPath, QSettings::IniFormat);
    m_readOnlyLocked = QCoreApplication::arguments().contains(QStringLiteral("--hardware-read-only"));
    m_readOnly = m_readOnlyLocked || settings.value("WindowsHardware/readOnly", false).toBool();
    m_writesAllowed = !m_readOnly;
    m_presets = settings.value("WindowsHardware/presets").toList();
    m_automatic = settings.value("WindowsHardware/automaticProfiles").toMap();
    m_applyAtStartup = settings.value("WindowsHardware/applyAtStartup", false).toBool();
    m_worker->moveToThread(&m_thread);
    connect(&m_thread, &QThread::finished, m_worker, &QObject::deleteLater);
    m_thread.start();
    m_timer.setInterval(3000);
    connect(&m_timer, &QTimer::timeout, this, [this] { sample(); });
}

HardwareControl::~HardwareControl()
{
    m_writesAllowed = false;
    m_thread.quit();
    m_thread.wait();
}

void HardwareControl::setActive(bool active)
{
    if (m_active == active)
        return;
    m_active = active;
    if (active && !m_suspended) {
        sample();
        m_timer.start();
    } else {
        m_timer.stop();
    }
}

void HardwareControl::suspend(bool suspended)
{
    if (m_suspended == suspended)
        return;
    m_suspended = suspended;
    m_writesAllowed = !m_suspended && !m_readOnly;
    if (suspended) {
        ++m_epoch;
        m_rediscover = true;
        m_timer.stop();
        m_snapshot.data.remove("cpuFan");
        m_snapshot.data.remove("gpuFan");
        m_snapshot.data.remove("gpuTemp");
        m_snapshot.data.remove("cpuTemp");
        m_snapshot.data.remove("cpuClockMhz");
        m_snapshot.data.remove("firmware");
        m_snapshot.data.remove("chassisFan");
        m_snapshot.data.remove("windowsPower");
        Q_EMIT changed();
    } else if (m_active || !m_automaticPending.isEmpty()) {
        sample(true);
        if (m_active)
            m_timer.start();
    }
}

void HardwareControl::refresh()
{
    sample(true);
}

void HardwareControl::sample(bool rediscover)
{
    m_rediscover |= rediscover;
    if (m_pending || m_busy || m_suspended)
        return;
    m_pending = true;
    const bool reset = std::exchange(m_rediscover, false);
    QMetaObject::invokeMethod(m_worker, [this, reset, epoch = m_epoch] {
        auto snapshot = m_worker->backend().read(reset);
        QMetaObject::invokeMethod(this, [this, snapshot = std::move(snapshot), epoch]() mutable {
            completed(std::move(snapshot), epoch);
        }, Qt::QueuedConnection);
    }, Qt::QueuedConnection);
}

void HardwareControl::completed(WindowsHardware::Snapshot snapshot, quint64 epoch, const QString &result)
{
    if (result.isEmpty())
        m_pending = false;
    else
        m_busy = false;
    if (!result.isEmpty())
        m_lastResult = result;
    const bool current = !m_suspended && epoch == m_epoch;
    if (current)
        m_snapshot = std::move(snapshot);
    Q_EMIT changed();
    if (result.isEmpty() && current)
        maybeApplyAutomatic();
    else if (!m_automaticPending.isEmpty())
        sample();
    if (m_active && m_rediscover)
        sample();
}

QVariantMap HardwareControl::powerSettings(const QString &source) const
{
    return m_snapshot.data.value("windowsPower").toMap().value(source).toMap();
}

void HardwareControl::applyPower(const QString &source, const QVariantMap &values)
{
    if (m_busy || m_suspended || m_readOnly || values.isEmpty()
        || (source != "ac" && source != "dc"))
        return;
    const auto expected = powerSettings(source);
    if (expected.isEmpty())
        return;

    m_busy = true;
    Q_EMIT changed();
    QMetaObject::invokeMethod(m_worker, [this, source, values, expected, epoch = m_epoch] {
        const auto error = m_writesAllowed ? m_worker->backend().setPower(source, values, expected)
                                           : tr("Windows power update canceled.");
        auto snapshot = m_worker->backend().read(false);
        const auto result = error.isEmpty() ? tr("Windows power settings applied and verified.") : error;
        QMetaObject::invokeMethod(this, [this, snapshot = std::move(snapshot), result, epoch]() mutable {
            completed(std::move(snapshot), epoch, result);
        }, Qt::QueuedConnection);
    }, Qt::QueuedConnection);
}

void HardwareControl::setReadOnly(bool readOnly)
{
    if (m_busy || m_readOnly == readOnly || m_readOnlyLocked)
        return;
    m_readOnly = readOnly;
    m_writesAllowed = !m_suspended && !m_readOnly;
    if (readOnly)
        m_automaticPending.clear();
    QSettings settings(m_settingsPath, QSettings::IniFormat);
    settings.setValue("WindowsHardware/readOnly", readOnly);
    Q_EMIT changed();
}

void HardwareControl::copyDiagnostics() const
{
    QGuiApplication::clipboard()->setText(m_snapshot.diagnostics
        + QStringLiteral("\n") + tr("Read-only mode: %1").arg(m_readOnly ? tr("On") : tr("Off"))
        + QStringLiteral("\n") + tr("Last operation: %1").arg(m_lastResult.isEmpty() ? tr("None") : m_lastResult));
}

QVariantList HardwareControl::presets() const
{
    QVariantList result{
        QVariantMap{{"id", "quiet"}, {"name", tr("Quiet")}, {"mode", "efficiency"}, {"boost", 0}},
        QVariantMap{{"id", "balanced"}, {"name", tr("Balanced")}, {"mode", "balanced"}, {"boost", 1}},
        QVariantMap{{"id", "gaming"}, {"name", tr("Gaming")}, {"mode", "performance"}, {"boost", 1}},
        QVariantMap{{"id", "maximum"}, {"name", tr("Maximum Performance")}, {"mode", "performance"}, {"boost", 2}}
    };
    result.append(m_presets);
    return result;
}

QVariantMap HardwareControl::preset(const QString &id) const
{
    for (const auto &value : presets()) {
        const auto preset = value.toMap();
        if (preset.value("id") == id)
            return preset;
    }
    return {};
}

void HardwareControl::persistPresets()
{
    QSettings settings(m_settingsPath, QSettings::IniFormat);
    settings.setValue("WindowsHardware/presets", m_presets);
    settings.sync();
    if (settings.status() != QSettings::NoError)
        m_lastResult = tr("Windows preset preferences could not be saved.");
    Q_EMIT changed();
}

void HardwareControl::savePreset(const QString &name, const QString &source)
{
    const auto current = powerSettings(source);
    QVariantMap values{{"id", QUuid::createUuid().toString(QUuid::WithoutBraces)},
                       {"name", name.trimmed().left(64)}, {"custom", true}};
    for (const QString &key : {QStringLiteral("mode"), QStringLiteral("min"), QStringLiteral("max"), QStringLiteral("boost")}) {
        if (current.value(key + "Writable").toBool())
            values.insert(key, current.value(key));
    }
    if (!name.trimmed().isEmpty() && values.size() > 3 && m_presets.size() < 64) {
        m_presets.append(values);
        persistPresets();
    }
}

void HardwareControl::editPreset(const QString &id, const QString &name, bool duplicate, const QString &source)
{
    QVariantMap value = preset(id);
    if (value.isEmpty() || name.trimmed().isEmpty())
        return;
    value.insert("name", name.trimmed().left(64));
    if (duplicate && m_presets.size() < 64) {
        if (!value.value("custom").toBool()) {
            const auto current = powerSettings(source);
            if (!current.value("modeWritable").toBool())
                value.remove("mode");
            if (!current.value("boostWritable").toBool())
                value.remove("boost");
            if (!value.contains("mode") && !value.contains("boost"))
                return;
        }
        value.insert("id", QUuid::createUuid().toString(QUuid::WithoutBraces));
        value.insert("custom", true);
        m_presets.append(value);
        persistPresets();
    } else if (!duplicate) {
        for (auto &item : m_presets) {
            if (item.toMap().value("id") == id) {
                item = value;
                persistPresets();
                return;
            }
        }
    }
}

void HardwareControl::deletePreset(const QString &id)
{
    for (qsizetype index = 0; index < m_presets.size(); ++index) {
        if (m_presets[index].toMap().value("id") == id) {
            m_presets.removeAt(index);
            for (const QString &source : {QStringLiteral("ac"), QStringLiteral("dc")}) {
                if (m_automatic.value(source) == id)
                    setAutomaticProfile(source, {});
            }
            persistPresets();
            return;
        }
    }
}

void HardwareControl::applyPreset(const QString &id, const QString &source)
{
    auto values = preset(id);
    values.remove("id");
    values.remove("name");
    const bool custom = values.take("custom").toBool();
    if (!custom) {
        const auto current = powerSettings(source);
        for (auto it = values.begin(); it != values.end();) {
            if (current.value(it.key() + "Writable").toBool())
                ++it;
            else
                it = values.erase(it);
        }
    }
    applyPower(source, values);
}

void HardwareControl::setAutomaticProfile(const QString &source, const QString &id)
{
    if ((source != "ac" && source != "dc") || (!id.isEmpty() && preset(id).isEmpty()))
        return;
    m_automatic.insert(source, id);
    QSettings settings(m_settingsPath, QSettings::IniFormat);
    settings.setValue("WindowsHardware/automaticProfiles", m_automatic);
    Q_EMIT changed();
}

void HardwareControl::setApplyAtStartup(bool enabled)
{
    if (m_applyAtStartup == enabled)
        return;
    m_applyAtStartup = enabled;
    QSettings settings(m_settingsPath, QSettings::IniFormat);
    settings.setValue("WindowsHardware/applyAtStartup", enabled);
    Q_EMIT changed();
}

void HardwareControl::powerSourceChanged(const QString &source, bool startup)
{
    if (source != "ac" && source != "dc") {
        m_automaticPending.clear();
        return;
    }
    const auto previous = std::exchange(m_lastSource, source);
    if ((!startup && (previous.isEmpty() || previous == source)) || (startup && !m_applyAtStartup))
        return;
    m_automaticPending = m_readOnly || m_automatic.value(source).toString().isEmpty() ? QString() : source;
    if (!m_automaticPending.isEmpty())
        sample();
}

void HardwareControl::maybeApplyAutomatic()
{
    if (m_pending || m_busy || m_suspended || m_readOnly || m_automaticPending.isEmpty())
        return;
    const auto source = std::exchange(m_automaticPending, QString());
    applyPreset(m_automatic.value(source).toString(), source);
}