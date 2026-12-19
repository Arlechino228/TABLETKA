#pragma once
#include <QObject>
#include <QVariantList>
#include <qqmlintegration.h>

class QProcess;
class WifiNetworks : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList networks READ networks NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)
public:
    using QObject::QObject;
    QVariantList networks() const { return m_networks; }
    bool busy() const { return m_process != nullptr; }
    QString error() const { return m_error; }
    Q_INVOKABLE void refresh(bool rescan = true);
    Q_INVOKABLE void setScanSuspended(bool suspended) { m_scanSuspended = suspended; }
    Q_INVOKABLE void connectNetwork(const QString &bssid, const QString &device, const QString &password);
    Q_INVOKABLE void disconnectNetwork(const QString &device);
    static QVariantList parse(const QString &output);
Q_SIGNALS:
    void changed();
private:
    void run(QStringList args, bool scan, QByteArray input = {});
    QVariantList m_networks;
    QString m_error;
    bool m_scanSuspended = false;
    QProcess *m_process = nullptr;
};
