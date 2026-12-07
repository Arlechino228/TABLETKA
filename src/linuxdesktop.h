#pragma once

#include <QObject>
#include <QSystemTrayIcon>

class QAction;
class QMenu;

class LinuxDesktop : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.tabletka.Desktop")
    Q_PROPERTY(QString searchShortcut READ searchShortcut NOTIFY shortcutStatusChanged)
    Q_PROPERTY(bool wayland READ wayland CONSTANT)
    Q_PROPERTY(bool locked READ locked NOTIFY lockedChanged)
    Q_PROPERTY(QString shortcutStatus READ shortcutStatus NOTIFY shortcutStatusChanged)

public:
    explicit LinuxDesktop(QObject *parent = nullptr);
    ~LinuxDesktop() override;
    bool acquire();
    static bool forward(const QString &action);
    void setup();
    void notifyUpdate(const QString &version);
    bool wayland() const;
    bool locked() const { return m_locked; }
    QString shortcutStatus() const;
    QString searchShortcut() const;

public Q_SLOTS:
    Q_SCRIPTABLE void activate(const QString &action);
    void setLocked(bool locked);

Q_SIGNALS:
    void command(const QString &action);
    void lockedChanged();
    void shortcutStatusChanged();

private:
    QSystemTrayIcon m_tray;
    QMenu *m_menu = nullptr;
    QList<QAction *> m_shortcuts;
    bool m_locked = false;
    bool m_restarting = false;
};
