#include "cpupolicy.h"

#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <unistd.h>

namespace {
QString get(const QString &path)
{
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QString::fromUtf8(file.readAll()).trimmed() : QString();
}

QStringList policies(const QString &root)
{
    QStringList result;
    const QDir dir(root);
    static const QRegularExpression name(QStringLiteral("^policy[0-9]+$"));
    for (const auto &entry : dir.entryList({"policy*"}, QDir::Dirs | QDir::NoSymLinks))
        if (name.match(entry).hasMatch())
            result.append(dir.filePath(entry));
    return result;
}

QStringList choices(const QStringList &paths, const QString &field)
{
    QStringList result;
    bool first = true;
    for (const auto &path : paths) {
        const auto available = get(path + '/' + field).split(QRegularExpression("\\s+"), Qt::SkipEmptyParts);
        if (first) {
            result = available;
            first = false;
        } else {
            for (int i = result.size() - 1; i >= 0; --i)
                if (!available.contains(result[i]))
                    result.removeAt(i);
        }
    }
    return result;
}

QString summary(const QStringList &values)
{
    if (values.isEmpty() || values.contains(QString()))
        return {};
    for (const auto &value : values)
        if (value != values.first())
            return QStringLiteral("mixed");
    return values.first();
}

bool binary(const QString &value) { return value == "0" || value == "1"; }

struct Write { QString path; QString before; QString after; };
bool write(const QString &path, const QString &value)
{
    QFile file(path);
    const auto bytes = (value + '\n').toLatin1();
    return file.open(QIODevice::WriteOnly | QIODevice::Unbuffered) && file.write(bytes) == bytes.size();
}
}

QVariantMap CpuPolicy::read(const QString &root)
{
    const auto paths = policies(root);
    const auto global = get(root + "/boost");
    QStringList boost, governors, preferences, drivers;
    bool boostWritable = !paths.isEmpty(), eppWritable = boostWritable, governorWritable = boostWritable;
    const auto writable = [](const QString &file) { return ::access(QFile::encodeName(file).constData(), W_OK) == 0; };
    for (const auto &policy : paths) {
        auto state = get(policy + "/boost");
        if (!binary(state)) {
            state = binary(global) ? global : QString();
            boostWritable &= writable(root + "/boost");
        } else {
            boostWritable &= writable(policy + "/boost");
        }
        if (global == "0")
            state = "0";
        eppWritable &= writable(policy + "/energy_performance_preference");
        governorWritable &= writable(policy + "/scaling_governor");
        boost.append(state);
        governors.append(get(policy + "/scaling_governor"));
        preferences.append(get(policy + "/energy_performance_preference"));
        drivers.append(get(policy + "/scaling_driver"));
    }
    auto eppChoices = choices(paths, "energy_performance_available_preferences");
    eppChoices.removeAll("custom"); // A custom EPP requires a numeric value, not this token.
    return {{"boost", paths.isEmpty() ? QString() : summary(boost)},
            {"driver", summary(drivers)}, {"epp", summary(preferences)}, {"governor", summary(governors)},
            {"boostWritable", boostWritable && (global != "0" || writable(root + "/boost"))},
            {"eppWritable", eppWritable}, {"governorWritable", governorWritable},
            {"eppChoices", eppChoices}, {"governorChoices", choices(paths, "scaling_available_governors")}};
}

QString CpuPolicy::apply(const QString &root, const QVariantMap &values, bool checkWritable)
{
    const auto paths = policies(root);
    if (paths.isEmpty() || values.isEmpty())
        return QStringLiteral("No CPU policies are available.");
    const auto state = read(root);
    QList<Write> operations;
    auto add = [&operations](const QString &path, const QString &value) {
        const auto before = get(path);
        if (before != value)
            operations.append({path, before, value});
    };
    for (const auto &key : values.keys())
        if (key != "boost" && key != "epp" && key != "governor")
            return QStringLiteral("Unknown CPU control.");
    if (values.contains("governor")) {
        const auto value = values.value("governor").toString();
        if (!state.value("governorChoices").toStringList().contains(value))
            return QStringLiteral("That governor is not supported by every CPU policy.");
        for (const auto &path : paths)
            add(path + "/scaling_governor", value);
    }
    if (values.contains("epp")) {
        const auto value = values.value("epp").toString();
        if (!state.value("eppChoices").toStringList().contains(value))
            return QStringLiteral("That energy preference is not supported by every CPU policy.");
        for (const auto &path : paths)
            add(path + "/energy_performance_preference", value);
    }
    if (values.contains("boost")) {
        const auto value = values.value("boost").toString();
        if (!binary(value) || state.value("boost").toString().isEmpty())
            return QStringLiteral("CPU Boost is not supported by every CPU policy.");
        const auto globalPath = root + "/boost";
        const auto global = get(globalPath);
        QStringList adjustable;
        for (const auto &path : paths)
            if (binary(get(path + "/boost")))
                adjustable.append(path + "/boost");
        // A disabled global gate prevents writes to individual boost controls.
        if (adjustable.size() != paths.size()) {
            if (!binary(global))
                return QStringLiteral("No complete CPU Boost control is available.");
            add(globalPath, value);
        } else if (value == "1" && global == "0") {
            add(globalPath, "1");
        }
        // Include per-policy writes even when a global write may update those files.
        for (const auto &path : adjustable) {
            if (value == "0" && (global == "0" || adjustable.size() != paths.size()))
                continue;
            const auto before = get(path);
            if (before != value || global == "0")
                operations.append({path, before, value});
        }
    }
    for (const auto &operation : operations) {
        if (operation.before.isEmpty() || (checkWritable && ::access(QFile::encodeName(operation.path).constData(), W_OK) != 0))
            return QStringLiteral("Permission denied for CPU policy controls.");
    }
    for (int i = 0; i < operations.size(); ++i) {
        const auto &operation = operations[i];
        if (get(operation.path) == operation.after || write(operation.path, operation.after))
            continue;
        for (int j = i - 1; j >= 0; --j)
            write(operations[j].path, operations[j].before);
        return QStringLiteral("The kernel rejected a CPU policy setting. Check the current values.");
    }
    const auto after = read(root);
    for (auto it = values.begin(); it != values.end(); ++it)
        if (after.value(it.key()).toString() != it.value().toString())
            return QStringLiteral("CPU settings did not match the request after kernel readback.");
    return {};
}
