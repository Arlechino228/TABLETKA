#include "wifinetworks.h"
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTimer>

QVariantList WifiNetworks::parse(const QString &output)
{
    QVariantList rows;
    for (const auto &line : output.split('\n', Qt::SkipEmptyParts)) {
        QStringList fields;
        QString field;
        bool escaped = false;
        for (const auto ch : line) {
            if (escaped) { field += ch; escaped = false; }
            else if (ch == '\\') escaped = true;
            else if (ch == ':') { fields.append(field); field.clear(); }
            else field += ch;
        }
        fields.append(field);
        if (fields.size() != 6 || fields[2].isEmpty() || fields[1].isEmpty())
            continue;
        bool ok = false;
        const int signal = fields[4].toInt(&ok);
        if (!ok || signal < 0 || signal > 100)
            continue;
        const QVariantMap row{{"active", fields[0] == "*"}, {"device", fields[1]}, {"ssid", fields[2]},
                              {"bssid", fields[3]}, {"signal", signal}, {"security", fields[5]}};
        if (fields[0] == "*") rows.prepend(row);
        else rows.append(row);
    }
    return rows;
}

void WifiNetworks::refresh(bool rescan)
{
    run({"-t","-e","yes","-f","IN-USE,DEVICE,SSID,BSSID,SIGNAL,SECURITY","device","wifi","list",
         "--rescan",rescan && !m_scanSuspended ? "yes" : "no"}, true);
}

void WifiNetworks::connectNetwork(const QString &bssid, const QString &device, const QString &password)
{
    static const QRegularExpression mac("^(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$");
    if (!mac.match(bssid).hasMatch() || password.contains('\n') || password.contains('\r') || password.contains(QChar(0)))
        return;
    for (const auto &entry : m_networks) {
        const auto row = entry.toMap();
        if (row.value("bssid") != bssid || row.value("device") != device || row.value("active").toBool())
            continue;
        QStringList args{"device","wifi","connect",bssid,"ifname",device};
        QByteArray input;
        if (!password.isEmpty()) {
            args.prepend("--ask");
            input = password.toUtf8() + '\n';
        }
        run(args, false, input);
        return;
    }
}

void WifiNetworks::disconnectNetwork(const QString &device)
{
    for (const auto &entry : m_networks) {
        const auto row = entry.toMap();
        if (row.value("active").toBool() && row.value("device") == device) {
            run({"device","disconnect",device}, false);
            return;
        }
    }
}

void WifiNetworks::run(QStringList args, bool scan, QByteArray input)
{
    if (busy())
        return;
    const auto cli = QStandardPaths::findExecutable("nmcli");
    if (cli.isEmpty()) {
        m_error = tr("NetworkManager’s nmcli client is unavailable.");
        Q_EMIT changed();
        return;
    }
    auto *process = new QProcess(this);
    m_process = process;
    m_error.clear();
    auto env = QProcessEnvironment::systemEnvironment();
    env.insert("LC_ALL", "C");
    process->setProcessEnvironment(env);
    const auto finish = [this, process, scan](bool ok) {
        if (m_process != process)
            return;
        m_process = nullptr;
        if (ok && scan)
            m_networks = parse(QString::fromUtf8(process->readAllStandardOutput()));
        if (!ok)
            m_error = scan ? tr("Could not list Wi-Fi networks. Check that NetworkManager and Wi-Fi are enabled.")
                           : tr("NetworkManager could not complete the request. Check the password or saved connection.");
        process->deleteLater();
        if (ok && !scan)
            refresh(false);
        else
            Q_EMIT changed();
    };
    connect(process, &QProcess::started, this, [process, input] {
        if (!input.isEmpty())
            process->write(input);
        process->closeWriteChannel();
    });
    connect(process, &QProcess::finished, this, [finish](int code, QProcess::ExitStatus status) {
        finish(code == 0 && status == QProcess::NormalExit);
    });
    connect(process, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) finish(false);
    });
    QTimer::singleShot(30000, process, [process] {
        if (process->state() != QProcess::NotRunning) process->kill();
    });
    args.prepend("25");
    args.prepend("--wait");
    Q_EMIT changed();
    process->start(cli, args);
}
