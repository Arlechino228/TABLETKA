#pragma once

#include <QLocalServer>
#include <QLockFile>
#include <memory>

class InstanceBroker : public QObject
{
    Q_OBJECT
public:
    enum Result { Primary, Forwarded, Failed };
    Result start(const QString &command);

Q_SIGNALS:
    void commandReceived(const QString &command);

private:
    QLocalServer m_server;
    std::unique_ptr<QLockFile> m_lock;
};
