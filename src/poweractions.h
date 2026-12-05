#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>
#include <qqmlintegration.h>

class PowerActions : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QStringList actions READ actions NOTIFY changed)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY changed)
    Q_PROPERTY(QString activeProfile READ activeProfile NOTIFY changed)
    Q_PROPERTY(bool busy READ busy NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY changed)

public:
    explicit PowerActions(QObject *parent = nullptr);
    QStringList actions() const { return m_actions; }
    QStringList profiles() const { return m_profiles; }
    QString activeProfile() const { return m_activeProfile; }
    bool busy() const { return m_busy; }
    QString error() const { return m_error; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshProfiles();
    Q_INVOKABLE void perform(const QString &action, bool confirmed = false);
    Q_INVOKABLE void setProfile(const QString &profile);

Q_SIGNALS:
    void changed();

private Q_SLOTS:
    void profilesChanged(const QString &interface, const QVariantMap &values, const QStringList &invalidated);

private:
    void readProfiles(int provider, int generation);
    QStringList m_actions;
    QStringList m_profiles;
    QString m_activeProfile;
    QString m_error;
    int m_generation = 0;
    int m_provider = -1;
    bool m_busy = false;
};
