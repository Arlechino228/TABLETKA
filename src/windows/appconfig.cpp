#include "appconfig.h"

#include <QCoreApplication>
#include <QDir>
#include <QSettings>
#include <QStandardPaths>

QString AppConfig::defaultPath()
{
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(directory);
    return QDir(directory).filePath(QStringLiteral("dynamic-island.conf"));
}

namespace {
QString runCommand()
{
    QString command = QStringLiteral("\"%1\"").arg(QDir::toNativeSeparators(QCoreApplication::applicationFilePath()));
    if (QCoreApplication::arguments().contains(QStringLiteral("--development")))
        command += QStringLiteral(" --development --hardware-read-only");
    return command;
}
}

QString AppConfig::autostartPath()
{
    return QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run");
}

bool AppConfig::autostart() const
{
    const QSettings startup(autostartPath(), QSettings::NativeFormat);
    return startup.value(QCoreApplication::applicationName()).toString() == runCommand();
}

void AppConfig::setAutostart(bool enabled)
{
    QSettings startup(autostartPath(), QSettings::NativeFormat);
    const auto key = QCoreApplication::applicationName();
    if (enabled)
        startup.setValue(key, runCommand());
    else
        startup.remove(key);
    startup.sync();
    Q_EMIT autostartChanged();
}
