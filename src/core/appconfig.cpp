#include "appconfig.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QProcess>
#include <QRegularExpression>
#include <QTimer>
#include <unistd.h>

QString AppConfig::defaultPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/dynamic-island.conf");
}

QString AppConfig::autostartPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/autostart/dynamic-island.desktop");
}

AppConfig::AppConfig(QObject *parent)
    : AppConfig(defaultPath(), parent)
{
}

AppConfig::AppConfig(const QString &path, QObject *parent)
    : QObject(parent)
    , m_path(path)
{
    // Create it before the settings page can write to it, so it is never readable by others.
    QFile file(path);
    if (!file.exists() && file.open(QIODevice::WriteOnly))
        file.close();
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
}

bool AppConfig::autostart() const
{
    return QFile::exists(autostartPath());
}

void AppConfig::setAutostart(bool on)
{
    if (on == autostart())
        return;
    const QString entry = autostartPath();
    if (on) {
        QDir().mkpath(QFileInfo(entry).path());
        QFile file(entry);
        if (!file.open(QIODevice::WriteOnly))
            return;
        file.write("[Desktop Entry]\nType=Application\nName=Dynamic Island\nComment=Song and controls at the top of the screen\nExec=");
        file.write(QCoreApplication::applicationFilePath().toUtf8());
        file.write("\nIcon=tabletka\nTerminal=false\nX-KDE-autostart-after=panel\n");
    } else {
        QFile::remove(entry);
    }
    Q_EMIT autostartChanged();
}


void AppConfig::probeInstalledVersion()
{
    if (m_versionProbeRunning)
        return;

    const auto path = QDir::home().filePath(QStringLiteral(".local/bin/dynamic-island"));
    const QFileInfo program(path);
    if (!program.isFile() || !program.isExecutable() || program.canonicalFilePath() != path
        || program.ownerId() != geteuid()) {
        if (!m_installedVersion.isEmpty()) {
            m_installedVersion.clear();
            Q_EMIT installedVersionChanged();
        }
        return;
    }
    if (path == QCoreApplication::applicationFilePath()) {
        m_installedVersion = QCoreApplication::applicationVersion();
        Q_EMIT installedVersionChanged();
        return;
    }
    m_versionProbeRunning = true;
    auto *process = new QProcess(this);
    connect(process, &QProcess::errorOccurred, this, [this, process](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_versionProbeRunning = false;
            process->deleteLater();
        }
    });
    connect(process, &QProcess::finished, this, [this, process](int code, QProcess::ExitStatus exit) {
        const auto output = QString::fromUtf8(process->readAllStandardOutput()).trimmed();
        static const QRegularExpression version(QStringLiteral(R"(\A[0-9]+\.[0-9]+\.[0-9]+(?:-(?:dev|beta)\.[0-9]+)?\z)"));
        m_installedVersion = code == 0 && exit == QProcess::NormalExit && version.match(output).hasMatch()
            ? output : QString();
        m_versionProbeRunning = false;
        Q_EMIT installedVersionChanged();
        process->deleteLater();
    });
    QTimer::singleShot(3000, process, [process] {
        if (process->state() != QProcess::NotRunning)
            process->kill();
    });
    process->start(path, {QStringLiteral("--version")});
}
