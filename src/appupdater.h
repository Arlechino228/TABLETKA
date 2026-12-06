#pragma once

#include "updateverification.h"
#include <QCryptographicHash>
#include <QFile>
#include <QNetworkAccessManager>
#include <QSettings>
#include <QTemporaryDir>
#include <qqmlintegration.h>
#include <functional>
#include <memory>

class AppUpdater : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString currentVersion READ currentVersion CONSTANT)
    Q_PROPERTY(QString availableVersion MEMBER m_version NOTIFY changed)
    Q_PROPERTY(QString notes MEMBER m_notes NOTIFY changed)
    Q_PROPERTY(QString status MEMBER m_status NOTIFY changed)
    Q_PROPERTY(double progress MEMBER m_progress NOTIFY changed)
    Q_PROPERTY(bool busy MEMBER m_busy NOTIFY changed)
    Q_PROPERTY(bool ready MEMBER m_ready NOTIFY changed)
    Q_PROPERTY(bool canDownload READ canDownload NOTIFY changed)
    Q_PROPERTY(bool canInstall READ canInstall CONSTANT)
    Q_PROPERTY(bool automaticCheck READ automaticCheck WRITE setAutomaticCheck NOTIFY preferencesChanged)
    Q_PROPERTY(bool automaticDownload READ automaticDownload WRITE setAutomaticDownload NOTIFY preferencesChanged)
    Q_PROPERTY(bool automaticInstall READ automaticInstall WRITE setAutomaticInstall NOTIFY preferencesChanged)
    Q_PROPERTY(bool notifications READ notifications WRITE setNotifications NOTIFY preferencesChanged)
    Q_PROPERTY(int channel READ channel WRITE setChannel NOTIFY preferencesChanged)

public:
    explicit AppUpdater(QObject *parent = nullptr);
    QString currentVersion() const;
    bool canDownload() const { return canInstall() && m_package.size > 0 && !m_busy && !m_ready; }
    bool canInstall() const { return !m_mode.isEmpty(); }
    bool automaticCheck() const;
    bool automaticDownload() const;
    bool automaticInstall() const;
    bool notifications() const;
    int channel() const;
    void setAutomaticCheck(bool value);
    void setAutomaticDownload(bool value);
    void setAutomaticInstall(bool value);
    void setNotifications(bool value);
    void setChannel(int value);

    Q_INVOKABLE void check();
    Q_INVOKABLE void download();
    Q_INVOKABLE void install();

Q_SIGNALS:
    void changed();
    void preferencesChanged();
    void updateAvailable(const QString &version);

private:
    QNetworkReply *request(const QUrl &url);
    QUrl assetUrl(const QString &tag, const QString &name) const;
    void get(const QUrl &url, qsizetype limit, std::function<void(QByteArray)> next);
    void fail(const QString &message);
    void set(const QString &key, const QVariant &value);
    void clearOffer();
    void readInstallResult();

    QSettings m_settings;
    QNetworkAccessManager m_network;
    const QString m_mode;
    const QString m_name;
    QString m_tag;
    QString m_version;
    QString m_notes;
    QString m_status;
    QByteArray m_manifest;
    QByteArray m_signature;
    Update::Package m_package;
    std::shared_ptr<QTemporaryDir> m_stage;
    double m_progress = 0;
    bool m_busy = false;
    bool m_ready = false;
};
