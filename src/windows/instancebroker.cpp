#include "instancebroker.h"

#include <QCryptographicHash>
#include <QDir>
#include <QLocalSocket>
#include <QStandardPaths>
#include <QThread>
#include <windows.h>

InstanceBroker::Result InstanceBroker::start(const QString &command)
{
    DWORD session = 0;
    if (!ProcessIdToSessionId(GetCurrentProcessId(), &session))
        return Failed;
    const auto profile = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    if (profile.isEmpty() || !QDir().mkpath(profile))
        return Failed;
    const auto identity = QCryptographicHash::hash(profile.toCaseFolded().toUtf8(), QCryptographicHash::Sha256).toHex();
    const auto name = QStringLiteral("TABLETKA-%1-%2").arg(QString::fromLatin1(identity)).arg(session);
    m_lock = std::make_unique<QLockFile>(QDir(profile).filePath(name + QStringLiteral(".lock")));
    m_lock->setStaleLockTime(0);
    if (!m_lock->tryLock()) {
        for (int attempt = 0; attempt < 15; ++attempt) {
            QLocalSocket client;
            client.connectToServer(name);
            if (client.waitForConnected(100)) {
                client.write(command.toLatin1() + '\n');
                return client.bytesToWrite() == 0 || client.waitForBytesWritten(500) ? Forwarded : Failed;
            }
            QThread::msleep(40);
        }
        return Failed;
    }

    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    connect(&m_server, &QLocalServer::newConnection, this, [this] {
        while (auto *client = m_server.nextPendingConnection()) {
            client->setReadBufferSize(32);
            const auto read = [this, client] {
                if (!client->canReadLine()) {
                    if (client->bytesAvailable() >= 32)
                        client->abort();
                    return;
                }
                const auto action = QString::fromLatin1(client->readLine().trimmed());
                const QStringList commands{"search", "settings", "smart", "toggle", "restart", "quit", "launch"};
                if (commands.contains(action))
                    Q_EMIT commandReceived(action);
                client->disconnectFromServer();
            };
            connect(client, &QLocalSocket::readyRead, this, read);
            connect(client, &QLocalSocket::disconnected, client, &QObject::deleteLater);
            read();
        }
    });
    return m_server.listen(name) ? Primary : Failed;
}
