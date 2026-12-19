#include "hardwarecontrol.h"
#include "hardwaretelemetry.h"
#include "cpupolicy.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QFutureWatcher>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QSettings>
#include <QTimer>
#include <QtConcurrentRun>
#include <algorithm>
#include <cmath>
#include <unistd.h>

// Wire type of xyz.ljones.FanCurves.SetFanCurve: (sayayb).
struct AsusFanCurve {
    QString fan;
    QByteArray pwm;
    QByteArray temperatures;
    bool enabled = false;
};
Q_DECLARE_METATYPE(AsusFanCurve)
static QDBusArgument &operator<<(QDBusArgument &argument, const AsusFanCurve &curve)
{
    argument.beginStructure();
    argument << curve.fan << curve.pwm << curve.temperatures << curve.enabled;
    argument.endStructure();
    return argument;
}
static const QDBusArgument &operator>>(const QDBusArgument &argument, AsusFanCurve &curve)
{
    argument.beginStructure();
    argument >> curve.fan >> curve.pwm >> curve.temperatures >> curve.enabled;
    argument.endStructure();
    return argument;
}

using namespace HardwareTelemetry;

namespace {
constexpr auto service = "xyz.ljones.Asusd";
constexpr auto fanConfig = "/etc/asusd/fan_curves.ron";
const QHash<QString, uint> fanProfileIds{{"balanced", 0}, {"performance", 1}, {"quiet", 2}};
const QStringList brightnessLevels = {"off", "low", "med", "high"};

}

HardwareControl::HardwareControl(QObject *parent) : QObject(parent),
    m_cli(QStandardPaths::findExecutable("asusctl")), m_timer(new QTimer(this))
{
    qDBusRegisterMetaType<AsusFanCurve>();
    m_timer->setInterval(1600);
    connect(m_timer, &QTimer::timeout, this, &HardwareControl::refresh);
    auto *configWatcher = new QFileSystemWatcher(this);
    configWatcher->addPath(QString::fromLatin1(fanConfig));
    connect(configWatcher, &QFileSystemWatcher::fileChanged, this, [this, configWatcher](const QString &path) {
        QTimer::singleShot(150, this, [this, configWatcher, path] {
            if (!configWatcher->files().contains(path) && QFile::exists(path))
                configWatcher->addPath(path);
            if (!m_fanProfile.isEmpty())
                loadFanProfile(m_fanProfile);
        });
    });
    auto bus = QDBusConnection::systemBus();
    bus.connect(service, QString(), QStringLiteral("org.freedesktop.DBus.Properties"),
                QStringLiteral("PropertiesChanged"), this,
                SLOT(servicePropertiesChanged(QString,QVariantMap,QStringList)));
    auto *watcher = new QDBusServiceWatcher(service, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &owner) {
        m_service = !owner.isEmpty();
        m_staticAura = false;
        m_fanCurves.clear();
        m_fanReload = !m_fanProfile.isEmpty();
        if (m_service) {
            discoverAura();
            refreshFanProfile();
        }
        Q_EMIT changed();
    });
    auto query = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner");
    query << QString::fromLatin1(service);
    auto *probe = new QDBusPendingCallWatcher(bus.asyncCall(query, 2000), this);
    connect(probe, &QDBusPendingCallWatcher::finished, this, [this, probe] {
        const auto reply = probe->reply();
        m_service = reply.type() == QDBusMessage::ReplyMessage && reply.arguments().value(0).toBool();
        if (m_service) {
            discoverAura();
            refreshFanProfile();
        }
        probe->deleteLater();
        Q_EMIT changed();
    });
}

void HardwareControl::servicePropertiesChanged(const QString &interface, const QVariantMap &, const QStringList &)
{
    if (interface.startsWith(QLatin1String("xyz.ljones.")))
        refresh();
}

// The toolbar only needs tachometers. Leave full telemetry off until CTRL opens.
void HardwareControl::requestFanSpeeds()
{
    if (m_active || m_monitoringSuspended || m_fanSampling)
        return;
    m_fanSampling = true;
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher] {
        m_fanSampling = false;
        watcher->deleteLater();
        if (!m_active && !m_monitoringSuspended)
            Q_EMIT fanSpeedsReady(watcher->result());
    });
    watcher->setFuture(QtConcurrent::run(HardwareTelemetry::fanSpeeds));
}

void HardwareControl::setActive(bool active)
{
    if (m_active == active)
        return;
    m_active = active;
    m_total = m_idle = 0;
    m_energy = -1;
    if (active) {
        m_error.clear();
        inspectCpuManagers();
        refresh();
        if (!m_monitoringSuspended)
            m_timer->start();
        discoverAura();
    } else {
        loadFanProfile({});
        m_timer->stop();
    }
}

void HardwareControl::setMonitoringSuspended(bool suspended)
{
    if (m_monitoringSuspended == suspended)
        return;
    m_monitoringSuspended = suspended;
    m_total = m_idle = 0;
    m_energy = -1;
    if (m_active && !suspended) {
        m_timer->start();
        refresh();
    } else {
        m_timer->stop();
    }
}

void HardwareControl::refresh()
{
    if (!m_active || m_sampling || m_monitoringSuspended)
        return;
    m_sampling = true;
    auto *watcher = new QFutureWatcher<Sample>(this);
    connect(watcher, &QFutureWatcher<Sample>::finished, this, [this, watcher] {
        auto sample = watcher->result();
        watcher->deleteLater();
        m_sampling = false;
        if (!m_active || m_monitoringSuspended)
            return;
        if (m_total && sample.total > m_total && sample.idle >= m_idle) {
            const auto elapsed = sample.total - m_total;
            const auto idle = sample.idle - m_idle;
            if (idle <= elapsed)
                sample.data["cpuLoad"] = 100.0 * (elapsed - idle) / elapsed;
        }
        m_total = sample.total;
        m_idle = sample.idle;
        if (sample.energy >= 0 && m_energy >= 0 && sample.time > m_energyTime) {
            double delta = sample.energy - m_energy;
            if (delta < 0 && sample.energyRange > 0)
                delta += sample.energyRange;
            if (delta >= 0)
                sample.data["cpuWatts"] = delta / (1000.0 * (sample.time - m_energyTime));
        }
        m_energy = sample.energy;
        m_energyTime = sample.time;
        m_data = std::move(sample.data);
        Q_EMIT changed();
    });
    watcher->setFuture(QtConcurrent::run(collect));
}

bool HardwareControl::validValue(const QVariantMap &attr, int value)
{
    const auto choices = attr.value("choices").toList();
    if (!choices.isEmpty())
        return std::any_of(choices.begin(), choices.end(), [value](const QVariant &choice) { return choice.toInt() == value; });
    if (!attr.contains("min_value") || !attr.contains("max_value"))
        return false;
    const int min = attr.value("min_value").toInt();
    const int max = attr.value("max_value").toInt();
    const int step = qMax(1, attr.value("scalar_increment", 1).toInt());
    return value >= min && value <= max && (qint64(value) - min) % step == 0;
}

QString HardwareControl::validatedCurve(const QString &text, int pointCount)
{
    if (pointCount <= 0 || text.size() > 160)
        return {};
    const auto parts = text.split(',');
    if (parts.size() != pointCount)
        return {};
    static const QRegularExpression point("^\\s*(\\d{1,3})[cC]\\s*:\\s*(\\d{1,3})\\s*$");
    int lastTemp = -1, lastPwm = -1;
    QStringList clean;
    for (const auto &part : parts) {
        const auto match = point.match(part);
        if (!match.hasMatch())
            return {};
        const int temp = match.captured(1).toInt();
        const int pwm = match.captured(2).toInt();
        if (temp <= lastTemp || temp > 100 || pwm < lastPwm || pwm > 255)
            return {};
        lastTemp = temp;
        lastPwm = pwm;
        clean.append(QStringLiteral("%1c:%2").arg(temp).arg(pwm));
    }
    return clean.join(',');
}

void HardwareControl::setFirmware(const QString &key, int value, bool restore)
{
    if (!firmwareKeys.contains(key))
        return;
    const auto attr = attribute(key);
    if (restore) {
        if (!attr.contains("default_value"))
            return;
        value = attr.value("default_value").toInt();
    }
    if (validValue(attr, value))
        run({"armoury", "set", key, QString::number(value)});
}

void HardwareControl::setProfile(const QString &profile)
{
    if (!words(read(QString::fromLatin1(profilePath) + "_choices")).contains(profile)
        || !m_active || !available() || busy())
        return;
    m_error.clear();
    run({"profile", "set", profile}, {}, [this, profile](bool ok) {
        if (!ok || read(profilePath) != profile) {
            m_error = tr("ASUS did not activate the requested platform profile.");
            return;
        }
        m_expectedCpu.clear();
        const auto preset = fanProfileIds.contains(profile) ? QSettings().value("cpuPolicies/" + profile).toMap() : QVariantMap();
        if (!preset.isEmpty())
            applyCpu(preset);
    });
}

void HardwareControl::setChargeLimit(int value)
{
    // Bounds are the installed asusctl battery API contract, not power limits.
    if (numeric(battery).isValid() && value >= 20 && value <= 100)
        run({"battery", "limit", QString::number(value)});
}

void HardwareControl::setKeyboardBrightness(int value)
{
    if (numeric(keyboard + "brightness").isValid() && value >= 0 && value < brightnessLevels.size()
        && value <= numeric(keyboard + "max_brightness").toInt())
        run({"leds", "set", brightnessLevels[value]});
}

void HardwareControl::discoverAura()
{
    run({"aura", "effect"}, [this](const QString &output) {
        static const QRegularExpression mode(QStringLiteral("(?m)^\\s*Static\\s*$"));
        m_staticAura = mode.match(output).hasMatch();
    });
}

void HardwareControl::setAuraColor(const QString &color)
{
    static const QRegularExpression rgb(QStringLiteral("^[0-9a-fA-F]{6}$"));
    if (m_staticAura && rgb.match(color).hasMatch())
        run({"aura", "effect", "static", "--colour", color});
}

QVariantMap HardwareControl::parseSavedCurves(const QString &output)
{
    // asusctl prints a RON record for each fan. Read only the fields used by the editor.
    static const QRegularExpression record(
        QStringLiteral(R"(fan:\s*(CPU|GPU)\s*,\s*pwm:\s*[\[(]([^\])]+)[\])]\s*,\s*temp:\s*[\[(]([^\])]+)[\])]\s*,\s*enabled:\s*(true|false))"));
    QVariantMap curves;
    auto matches = record.globalMatch(output);
    while (matches.hasNext()) {
        const auto match = matches.next();
        auto values = [](const QString &text) {
            auto parts = text.split(',', Qt::SkipEmptyParts);
            for (auto &part : parts)
                part = part.trimmed();
            return parts;
        };
        const auto duty = values(match.captured(2));
        const auto temperatures = values(match.captured(3));
        if (duty.size() != 8 || temperatures.size() != duty.size())
            continue;
        QStringList points;
        for (int i = 0; i < duty.size(); ++i)
            points.append(temperatures[i] + "c:" + duty[i]);
        const auto clean = validatedCurve(points.join(','), 8);
        if (!clean.isEmpty())
            curves[match.captured(1).toLower()] = QVariantMap{
                {"points", clean}, {"enabled", match.captured(4) == "true"}};
    }
    return curves;
}

void HardwareControl::loadFanProfile(const QString &profile)
{
    const QString selected = fanProfileIds.contains(profile) ? profile : QString();
    if (selected != m_fanProfile) {
        m_fanProfile = selected;
        m_fanCurves.clear();
        Q_EMIT changed();
    }
    m_fanReload = !selected.isEmpty();
    refreshFanProfile();
}

void HardwareControl::refreshFanProfile()
{
    if (!m_fanReload || !m_active || !available() || busy())
        return;
    m_fanReload = false;
    const auto selected = m_fanProfile;
    run({"fan-curve", "--mod-profile", selected}, [this, selected](const QString &output) {
        if (selected == m_fanProfile)
            m_fanCurves = parseSavedCurves(output);
    });
}

void HardwareControl::inspectCpuManagers()
{
    const auto request = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus",
                                                       "org.freedesktop.DBus", "ListNames");
    auto *reply = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(request, 1500), this);
    connect(reply, &QDBusPendingCallWatcher::finished, this, [this, reply] {
        const auto names = reply->reply().arguments().value(0).toStringList();
        reply->deleteLater();
        m_cpuManagers.clear();
        if (names.contains("net.hadess.PowerProfiles") || names.contains("org.freedesktop.UPower.PowerProfiles"))
            m_cpuManagers.append(tr("Power Profiles"));
        if (names.contains("com.redhat.tuned") || names.contains("org.tuned.Tuned"))
            m_cpuManagers.append(tr("tuned"));
        if (names.contains("xyz.ljones.Asusd"))
            m_cpuManagers.append(tr("asusd"));
        Q_EMIT changed();
    });
}

bool HardwareControl::cpuDrift() const
{
    if (m_cpuUpdating || m_expectedProfile != m_data.value("profile").toString())
        return false;
    const auto actual = m_data.value("cpuPolicy").toMap();
    for (auto it = m_expectedCpu.begin(); it != m_expectedCpu.end(); ++it)
        if (actual.value(it.key()) != it.value())
            return true;
    return false;
}

bool HardwareControl::hasCpuPreset(const QString &profile) const
{
    return fanProfileIds.contains(profile) && QSettings().contains("cpuPolicies/" + profile);
}

void HardwareControl::saveCpuPreset(bool save)
{
    if (!m_active || busy())
        return;
    const QString profile = read(profilePath);
    if (!fanProfileIds.contains(profile))
        return;
    QSettings settings;
    const auto key = "cpuPolicies/" + profile;
    if (!save) {
        settings.remove(key);
        m_expectedCpu.clear();
    } else {
        const auto current = CpuPolicy::read();
        QVariantMap preset;
        if (const auto boost = current.value("boost").toString(); boost == "0" || boost == "1")
            preset["boost"] = boost;
        for (const auto *field : {"epp", "governor"})
            if (current.value(QString::fromLatin1(field) + "Choices").toStringList().contains(current.value(field).toString()))
                preset[field] = current.value(field);
        if (!preset.isEmpty())
            settings.setValue(key, preset);
    }
    settings.sync();
    if (settings.status() != QSettings::NoError)
        m_error = tr("Could not save the CPU preferences.");
    Q_EMIT changed();
}

void HardwareControl::setCpuSetting(const QString &key, const QString &value)
{
    if (key == "boost" || key == "epp" || key == "governor")
        applyCpu({{key, value}});
}

void HardwareControl::applyCpu(const QVariantMap &values)
{
    if (!m_active || busy() || values.isEmpty())
        return;
    m_error.clear();
    auto finish = [this, values](const QString &error) {
        m_cpuUpdating = false;
        m_error = error;
        m_expectedCpu.clear();
        if (error.isEmpty()) {
            m_expectedCpu = values;
            m_expectedProfile = read(profilePath);
        }
        m_data["cpuPolicy"] = cpuData(); // Read back even after rejection or cancellation.
        refresh();
        Q_EMIT changed();
    };

    if (!cpuHelperInstalled()) {
        auto error = CpuPolicy::apply(CpuPolicy::systemRoot, values);
        if (error.startsWith("Permission denied"))
            error = tr("Install the TABLETKA CPU policy helper to authorize this change.");
        finish(error);
        return;
    }

    auto *process = new QProcess(this);
    m_cpuUpdating = true;
    QStringList args{QStringLiteral("--disable-internal-agent"), QStringLiteral(TABLETKA_CPU_HELPER)};
    for (auto it = values.begin(); it != values.end(); ++it)
        args << it.key() << it.value().toString();
    connect(process, &QProcess::finished, this, [process, finish](int code, QProcess::ExitStatus exit) {
        QString error = QString::fromUtf8(process->readAllStandardError()).trimmed();
        if (code == 126 || code == 127)
            error = tr("CPU policy authorization was cancelled or denied.");
        else if (code == 0 && exit == QProcess::NormalExit)
            error.clear();
        else if (error.isEmpty())
            error = tr("The CPU policy helper did not complete the request.");
        process->deleteLater();
        finish(error);
    });
    connect(process, &QProcess::errorOccurred, this, [process, finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            process->deleteLater();
            finish(tr("Could not start CPU policy authorization."));
        }
    });
    Q_EMIT changed();
    process->start("/usr/bin/pkexec", args);
}

void HardwareControl::setCurve(const QString &fan, const QString &profile, const QString &points, const QString &baseline)
{
    if ((fan != "cpu" && fan != "gpu") || profile != m_fanProfile || !fanProfileIds.contains(profile))
        return;
    const auto clean = validatedCurve(points, 8);
    if (clean.isEmpty() || baseline.isEmpty()) {
        m_error = tr("Enter all curve points in ascending temperature order, with nondecreasing PWM (0–255).");
        Q_EMIT changed();
        return;
    }
    // Read the daemon's saved profile again before overwriting a draft.
    run({"fan-curve", "--mod-profile", profile}, [this, fan, profile, clean, baseline](const QString &output) {
        if (profile != m_fanProfile)
            return;
        m_fanCurves = parseSavedCurves(output);
        if (baseline != m_fanCurves.value(fan).toMap().value("points").toString()) {
            m_error = tr("The saved curve changed or could not be read. Reset the draft to reload it.");
            return;
        }
        AsusFanCurve curve;
        curve.fan = fan.toUpper();
        curve.enabled = m_fanCurves.value(fan).toMap().value("enabled").toBool();
        for (const auto &point : clean.split(',')) {
            curve.temperatures.append(static_cast<char>(point.section('c', 0, 0).toInt()));
            curve.pwm.append(static_cast<char>(point.section(':', 1, 1).toInt()));
        }
        auto request = QDBusMessage::createMethodCall(service, "/xyz/ljones", "xyz.ljones.FanCurves", "SetFanCurve");
        request << fanProfileIds.value(profile) << QVariant::fromValue(curve);
        sendFanRequest(request, tr("ASUS service could not apply the saved fan curve."));
    });
}

void HardwareControl::enableCurve(const QString &fan, const QString &profile, bool enabled)
{
    if ((fan != "cpu" && fan != "gpu") || profile != m_fanProfile || busy()
        || !fanProfileIds.contains(profile) || !m_fanCurves.contains(fan))
        return;
    m_fanReload = true;
    run({"fan-curve", "--mod-profile", profile, "--fan", fan, "--enable-fan-curve", enabled ? "true" : "false"});
}

void HardwareControl::resetCurves(const QString &profile)
{
    if (!m_active || !available() || busy() || profile != m_fanProfile
        || !fanProfileIds.contains(profile) || m_fanCurves.isEmpty())
        return;
    auto request = QDBusMessage::createMethodCall(service, "/xyz/ljones", "xyz.ljones.FanCurves", "SetCurvesToDefaults");
    request << fanProfileIds.value(profile);
    sendFanRequest(request, tr("ASUS service could not restore firmware curves for the selected profile."));
}

void HardwareControl::sendFanRequest(const QDBusMessage &request, const QString &failure)
{
    m_fanUpdating = true;
    m_error.clear();
    Q_EMIT changed();
    auto *reply = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(request, 6000), this);
    connect(reply, &QDBusPendingCallWatcher::finished, this, [this, reply, failure] {
        m_fanUpdating = false;
        const bool ok = reply->reply().type() == QDBusMessage::ReplyMessage;
        reply->deleteLater();
        m_fanReload = !m_fanProfile.isEmpty();
        refreshFanProfile();
        if (!ok)
            m_error = failure;
        Q_EMIT changed();
    });
}

void HardwareControl::run(const QStringList &arguments, std::function<void(const QString &)> received, std::function<void(bool)> completed)
{
    if (!m_active || !available() || busy())
        return;
    auto *process = new QProcess(this);
    m_process = process;
    if (!received)
        m_error.clear();
    auto finish = [this, process, received, completed](bool ok) {
        if (m_process != process)
            return;
        m_process = nullptr;
        const auto output = QString::fromUtf8(process->readAllStandardOutput());
        const auto diagnostics = QString::fromUtf8(process->readAllStandardError()).trimmed();
        const bool succeeded = ok && !output.contains("[ERROR") && !diagnostics.contains("[ERROR")
                               && !output.contains("not supported", Qt::CaseInsensitive);
        if (completed) {
            completed(succeeded);
        } else if (received) {
            received(succeeded ? output : QString());
        } else if (!succeeded) {
            m_error = diagnostics.isEmpty() ? tr("ASUS service did not complete the request.") : diagnostics.section('\n', 0, 0).left(200);
        }
        process->deleteLater();
        refresh();
        Q_EMIT changed();
        // Queue the reload after a write or a profile change, without clearing a write error.
        refreshFanProfile();
    };
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) {
        finish(code == 0 && status == QProcess::NormalExit);
    });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    QTimer::singleShot(6000, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    Q_EMIT changed();
    process->start(m_cli, arguments);
}
