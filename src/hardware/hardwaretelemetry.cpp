#include "hardwaretelemetry.h"
#include "cpupolicy.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <QRegularExpression>
#include <chrono>
#include <cmath>
#include <sys/stat.h>
#include <unistd.h>

namespace HardwareTelemetry {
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
QString read(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()).trimmed() : QString();
}

QVariant numeric(const QString &path, double divisor)
{
    bool ok = false;
    const auto value = read(path).toDouble(&ok);
    return ok && std::isfinite(value) ? QVariant(value / divisor) : QVariant();
}

QStringList words(const QString &value)
{
    return value.split(QRegularExpression("\\s+"), Qt::SkipEmptyParts);
}

static QString findHwmon(const QString &name)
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

QVariantMap fanSpeeds()
{
    QVariantMap data;
    const auto fans = findHwmon("asus");
    if (!fans.isEmpty()) {
        for (int i : {1, 2}) {
            const QString prefix = fans + QStringLiteral("fan%1_").arg(i);
            const auto label = read(prefix + "label");
            if (label == "cpu_fan" || label == "gpu_fan")
                data[label == "cpu_fan" ? "cpuFan" : "gpuFan"] = numeric(prefix + "input");
        }
    }
    return data;
}

Sample collect()
{
    Sample sample;
    auto &data = sample.data;
    const auto cpu = findHwmon("k10temp");
    const auto gpu = findHwmon("amdgpu");
    data = fanSpeeds();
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
