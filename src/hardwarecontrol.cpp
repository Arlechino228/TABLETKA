#include "hardwarecontrol.h"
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
#include <chrono>
#include <cmath>
#include <sys/stat.h>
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

namespace {
constexpr auto service = "xyz.ljones.Asusd";
#ifndef TABLETKA_CPU_HELPER
#define TABLETKA_CPU_HELPER "/usr/lib/tabletka/tabletka-cpu-policy"
#endif

bool cpuHelperInstalled()
{
    const QString helper = QStringLiteral(TABLETKA_CPU_HELPER);
    struct stat status {};
    if (::access("/usr/bin/pkexec", X_OK) != 0
        || ::lstat(QFile::encodeName(helper).constData(), &status) != 0
        || !S_ISREG(status.st_mode) || status.st_uid != 0 || (status.st_mode & 0022)
        || ::access(QFile::encodeName(helper).constData(), X_OK) != 0)
        return false;
    for (QDir parent(QFileInfo(helper).absolutePath()); ; parent.cdUp()) {
        if (::lstat(QFile::encodeName(parent.absolutePath()).constData(), &status) != 0
            || !S_ISDIR(status.st_mode) || status.st_uid != 0 || (status.st_mode & 0022))
            return false;
        if (parent.isRoot())
            return true;
    }
}

QString read(const QString &path);

QVariantMap cpuData()
{
    auto values = CpuPolicy::read();
    const bool helper = cpuHelperInstalled();
    values["helper"] = helper;
    if (!helper) {
        if (::access("/usr/bin/pkexec", X_OK) != 0)
            values["helperReason"] = QObject::tr("Polkit authorization (pkexec) is unavailable.");
        else if (!QFileInfo::exists(QStringLiteral(TABLETKA_CPU_HELPER)))
            values["helperReason"] = QObject::tr("Install the TABLETKA CpuPolicy component to authorize changes.");
        else
            values["helperReason"] = QObject::tr("The CPU helper must be installed as a trusted system executable.");
    }
    values["pstate"] = read("/sys/devices/system/cpu/amd_pstate/status");
    return values;
}
constexpr auto fanConfig = "/etc/asusd/fan_curves.ron";
const QHash<QString, uint> fanProfileIds{{"balanced", 0}, {"performance", 1}, {"quiet", 2}};
constexpr auto profilePath = "/sys/firmware/acpi/platform_profile";
constexpr auto armoury = "/sys/class/firmware-attributes/asus-armoury/attributes/";
const QStringList firmwareKeys = {"ppt_apu_sppt", "ppt_platform_sppt", "panel_overdrive",
                                  "gpu_mux_mode", "dgpu_disable", "egpu_enable"};

QString read(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()).trimmed() : QString();
}

QVariant numeric(const QString &path, double divisor = 1)
{
    bool ok = false;
    const auto value = read(path).toDouble(&ok);
    return ok && std::isfinite(value) ? QVariant(value / divisor) : QVariant();
}

QStringList words(const QString &value)
{
    return value.split(QRegularExpression("\\s+"), Qt::SkipEmptyParts);
}

QString findHwmon(const QString &name)
{
    const QDir root("/sys/class/hwmon");
    for (const auto &dir : root.entryList({"hwmon*"}, QDir::Dirs)) {
        const auto path = root.filePath(dir) + '/';
        if (read(path + "name") == name)
            return path;
    }
    return {};
}

QVariantMap attribute(const QString &key)
{
    const auto path = QString::fromLatin1(armoury) + key + '/';
    QVariantMap result;
    const QVariant current = numeric(path + "current_value");
    if (!current.isValid())
        return result;
    result.insert("value", current);
    for (const auto *name : {"min_value", "max_value", "scalar_increment", "default_value"}) {
        const QVariant value = numeric(path + name);
        if (value.isValid())
            result.insert(name, value);
    }
    QVariantList choices;
    for (const auto &token : read(path + "possible_values").split(QRegularExpression("[;\\s]+"), Qt::SkipEmptyParts)) {
        bool ok = false;
        int choice = token.toInt(&ok);
        if (ok)
            choices.append(choice);
    }
    result.insert("choices", choices);
    return result;
}

const QStringList brightnessLevels = {"off", "low", "med", "high"};
const QString keyboard = "/sys/class/leds/asus::kbd_backlight/";
const QString battery = "/sys/class/power_supply/BAT0/charge_control_end_threshold";

struct Sample {
    QVariantMap data;
    quint64 total = 0;
    quint64 idle = 0;
    double energy = -1;
    double energyRange = 0;
    qint64 time = 0;
};

Sample collect()
{
    Sample sample;
    auto &data = sample.data;
    const auto cpu = findHwmon("k10temp");
    const auto gpu = findHwmon("amdgpu");
    const auto fans = findHwmon("asus");
    if (!cpu.isEmpty())
        data["cpuTemp"] = numeric(cpu + "temp1_input", 1000);
    if (!gpu.isEmpty()) {
        data["gpuTemp"] = numeric(gpu + "temp1_input", 1000);
        data["gpuMHz"] = numeric(gpu + "freq1_input", 1e6);
        data["gpuWatts"] = numeric(gpu + "power1_average", 1e6);
        data["gpuLoad"] = numeric(gpu + "device/gpu_busy_percent");
        if (!data.value("gpuLoad").isValid())
            data["gpuLoad"] = numeric(QDir(gpu).absoluteFilePath("../../gpu_busy_percent"));
    }
    if (!fans.isEmpty()) {
        for (int i : {1, 2}) {
            const QString prefix = fans + QStringLiteral("fan%1_").arg(i);
            const auto label = read(prefix + "label");
            if (label == "cpu_fan" || label == "gpu_fan")
                data[label == "cpu_fan" ? "cpuFan" : "gpuFan"] = numeric(prefix + "input");
        }
    }
    const auto stat = words(read("/proc/stat").section('\n', 0, 0));
    if (stat.size() >= 9) {
        for (int i = 1; i <= 8; ++i)
            sample.total += stat[i].toULongLong();
        sample.idle = stat[4].toULongLong() + stat[5].toULongLong();
    }
    double freq = 0;
    double maxFreq = 0;
    double limitFreq = 0;
    int count = 0;
    const QDir cpufreq("/sys/devices/system/cpu/cpufreq");
    for (const auto &policy : cpufreq.entryList({"policy*"}, QDir::Dirs)) {
        const auto value = numeric(cpufreq.filePath(policy + "/scaling_cur_freq"), 1000);
        const auto hardwareMax = numeric(cpufreq.filePath(policy + "/amd_pstate_max_freq"), 1000);
        const auto reportedMax = numeric(cpufreq.filePath(policy + "/cpuinfo_max_freq"), 1000);
        maxFreq = qMax(maxFreq, hardwareMax.isValid() ? hardwareMax.toDouble() : reportedMax.toDouble());
        limitFreq = qMax(limitFreq, numeric(cpufreq.filePath(policy + "/scaling_max_freq"), 1000).toDouble());
        if (value.isValid()) {
            freq += value.toDouble();
            ++count;
        }
    }
    if (count)
        data["cpuMHz"] = freq / count;
    if (maxFreq > 0)
        data["cpuMaxMHz"] = maxFreq;
    if (limitFreq > 0)
        data["cpuLimitMHz"] = limitFreq;
    const auto memory = read("/proc/meminfo");
    static const QRegularExpression totalRe("(?m)^MemTotal:\\s+(\\d+)");
    static const QRegularExpression availableRe("(?m)^MemAvailable:\\s+(\\d+)");
    const auto total = totalRe.match(memory).captured(1).toDouble();
    const auto available = availableRe.match(memory);
    if (total > 0 && available.hasMatch()) {
        data["ramUsed"] = (total - available.captured(1).toDouble()) / (1024 * 1024);
        data["ramTotal"] = total / (1024 * 1024);
    }
    const QDir powercap("/sys/class/powercap");
    for (const auto &entry : powercap.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const auto path = powercap.filePath(entry) + '/';
        if (!read(path + "name").startsWith("package-"))
            continue;
        const auto energy = numeric(path + "energy_uj");
        if (!energy.isValid())
            continue;
        sample.energy = energy.toDouble();
        sample.energyRange = numeric(path + "max_energy_range_uj").toDouble();
        sample.time = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
        break;
    }
    data["cpuPolicy"] = cpuData();
    const auto profileBefore = read(profilePath);
    data["profile"] = profileBefore;
    data["profiles"] = words(read(QString::fromLatin1(profilePath) + "_choices"));
    QVariantMap firmware;
    for (const auto &key : firmwareKeys)
        firmware.insert(key, attribute(key));
    data["firmware"] = firmware;
    data["chargeLimit"] = numeric(battery);
    data["keyboard"] = numeric(keyboard + "brightness");
    data["keyboardMax"] = numeric(keyboard + "max_brightness");
    return sample;
}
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
        m_timer->start();
        discoverAura();
    } else {
        loadFanProfile({});
        m_timer->stop();
    }
}

void HardwareControl::refresh()
{
    if (!m_active || m_sampling)
        return;
    m_sampling = true;
    auto *watcher = new QFutureWatcher<Sample>(this);
    connect(watcher, &QFutureWatcher<Sample>::finished, this, [this, watcher] {
        auto sample = watcher->result();
        watcher->deleteLater();
        m_sampling = false;
        if (!m_active)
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
