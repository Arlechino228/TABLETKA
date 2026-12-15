#pragma once

#include "updateverification.h"
#include <QCryptographicHash>
#include <QFile>
#include <QElapsedTimer>
#include <QNetworkAccessManager>
#include <QSettings>
#include <QTemporaryDir>
#include <QPointer>
#include <QNetworkReply>
#include <QTimer>
#include <QVariantList>
#include <functional>
#include <memory>

struct UpdateTarget {
    QString mode;
    QString asset;
    QString installation;
    QString stateDirectory;
    QString helper;
    std::function<bool(const QString &, const QString &, const QString &, const QString &, int)> start;
    std::function<Update::Package(const QByteArray &, const QString &, const QString &)> compatiblePackage;
};

class AppUpdater : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString published MEMBER m_published NOTIFY changed)
    Q_PROPERTY(double speed MEMBER m_speed NOTIFY changed)
    Q_PROPERTY(bool newer MEMBER m_newer NOTIFY changed)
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
    Q_PROPERTY(QString platform READ platform CONSTANT)
    Q_PROPERTY(QString architecture READ architecture CONSTANT)
    Q_PROPERTY(QString installation READ installation CONSTANT)
    Q_PROPERTY(QString checkedAt READ checkedAt NOTIFY changed)
    Q_PROPERTY(qint64 packageSize READ packageSize NOTIFY changed)
    Q_PROPERTY(bool manifestVerified READ manifestVerified NOTIFY changed)
    Q_PROPERTY(QVariantList history READ history NOTIFY changed)
    Q_PROPERTY(bool canRollback READ canRollback NOTIFY changed)
    Q_PROPERTY(int interval READ interval WRITE setInterval NOTIFY preferencesChanged)
    Q_PROPERTY(bool notifications READ notifications WRITE setNotifications NOTIFY preferencesChanged)
    Q_PROPERTY(int channel READ channel WRITE setChannel NOTIFY preferencesChanged)

public:
    AppUpdater(QNetworkAccessManager *transport, QByteArray key, UpdateTarget target, QObject *parent = nullptr);
    QString currentVersion() const;
    bool canDownload() const { return m_newer && m_package.size > 0 && !m_busy && !m_ready; }
    bool canInstall() const { return !m_target.mode.isEmpty(); }
    bool automaticCheck() const;
    bool automaticDownload() const;
    QString platform() const;
    QString architecture() const;
    QString installation() const;
    QString checkedAt() const;
    qint64 packageSize() const { return m_package.size; }
    bool manifestVerified() const { return !m_manifest.isEmpty(); }
    QVariantList history() const;
    bool canRollback() const;
    int interval() const;
    void setSuspended(bool value);
    void setInterval(int hours);
    bool notifications() const;
    int channel() const;
    void setAutomaticCheck(bool value);
    void setAutomaticDownload(bool value);

    void setNotifications(bool value);
    void setChannel(int value);

    Q_INVOKABLE void check();
    Q_INVOKABLE void download();
    Q_INVOKABLE void install();
    Q_INVOKABLE void cancel();
    Q_INVOKABLE void rollback();
    Q_INVOKABLE void restart();
    Q_INVOKABLE void reset();

Q_SIGNALS:
    void changed();
    void preferencesChanged();
    void restartRequested();
    void updateAvailable(const QString &version);

private:
    QNetworkReply *request(const QUrl &url);
    void get(const QUrl &url, qsizetype limit, std::function<void(QByteArray)> next);
    void fail(const QString &message);
    void set(const QString &key, const QVariant &value);
    void clearOffer();
    void startHelper(const QString &action);

    void offerActions();
    void pollIfDue();
    bool m_suspended = false;
    bool m_pending = false;
    bool m_newer = false;
    QElapsedTimer m_elapsed;
    double m_speed = 0;
    QString m_published;
    QSettings m_settings;
    QNetworkAccessManager *m_network;
    const QByteArray m_key;
    QPointer<QNetworkReply> m_reply;
    QTimer m_timer;
    QByteArray m_etag;
    QByteArray m_releaseCache;
    bool m_cancelled = false;
    const UpdateTarget m_target;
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
