#include "appconfig.h"

#include <QDir>
#include <QStandardPaths>

QString AppConfig::defaultPath()
{
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(directory);
    return QDir(directory).filePath(QStringLiteral("dynamic-island.conf"));
}

// The autostart setting is kept in QML for the future Windows implementation.
bool AppConfig::autostart() const
{
    return false;
}

QString AppConfig::autostartPath()
{
    return {};
}

void AppConfig::setAutostart(bool)
{
}
