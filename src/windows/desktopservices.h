#pragma once

#include <QObject>
#include <QPoint>
#include <QPointer>
#include <QTimer>
#include <QRegion>
#include <QStringList>
#include <QVariantMap>
#include <QWindow>
#include <qqmlintegration.h>

class QSystemTrayIcon;

// These types keep the shared QML contracts available while native Windows
// desktop integrations are added. Event sources stay quiet until supported.
class InputRegion : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    ~InputRegion() override;
    Q_INVOKABLE void setShape(QWindow *window, const QRectF &rect, qreal bottomRadius, qreal topRadius, qreal ear);
    Q_INVOKABLE void setPassthrough(QWindow *window, bool enabled);
    Q_INVOKABLE bool reserve(QWindow *window, int height);
    Q_INVOKABLE void setKeyboard(QWindow *window, bool enabled, bool exclusive = false);
    Q_INVOKABLE void setLayer(QWindow *, bool) {}
    Q_INVOKABLE void setBlur(QWindow *, const QRectF &, qreal, bool) {}

private:
    QRegion m_region;
    WId m_window = 0;
    WId m_appBar = 0;
};

class BlurSettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString effect READ effect NOTIFY changed)
    Q_PROPERTY(int strength MEMBER m_strength NOTIFY changed)
public:
    using QObject::QObject;
    QString effect() const { return {}; }
    Q_INVOKABLE void refresh() {}
Q_SIGNALS:
    void changed();
private:
    int m_strength = 12;
};

class WindowActivator : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE void activate(const QString &, const QString & = {}, bool = false) {}
    Q_INVOKABLE QString originHint(const QString &) const { return {}; }
};

class Notifier : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    void setTray(QSystemTrayIcon *tray);
    Q_INVOKABLE void timerDone(const QString &title = QStringLiteral("Timer done"), const QString &body = {});
private:
    QPointer<QSystemTrayIcon> m_tray;
};

class NotificationWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    using QObject::QObject;
    Q_INVOKABLE void invokeAction(uint, const QString &) {}
Q_SIGNALS:
    void notified(const QVariantMap &notification);
};

class PlasmaSettings : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE void setOsdEnabled(bool) {}
    Q_INVOKABLE void setPopupsEnabled(bool) {}
    Q_INVOKABLE void hidePopupsFor(const QString &) {}
};

class JobWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
public:
    using QObject::QObject;
Q_SIGNALS:
    void enabledChanged();
    void updated(const QString &key, const QVariantMap &props);
    void ended(const QString &key, int code, const QString &error);
    void ownerGone(const QString &sender);
private:
    bool m_enabled = false;
};

class FullScreenWatcher : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled MEMBER m_enabled NOTIFY enabledChanged)
    Q_PROPERTY(QString screenName MEMBER m_screenName NOTIFY screenNameChanged)
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(bool trackCursor READ trackCursor WRITE setTrackCursor NOTIFY trackCursorChanged)
    Q_PROPERTY(bool cursorAvailable READ cursorAvailable NOTIFY cursorChanged)
    Q_PROPERTY(QPoint cursor READ cursor NOTIFY cursorChanged)
    Q_PROPERTY(QVariantMap foreground READ foreground NOTIFY switched)
public:
    explicit FullScreenWatcher(QObject *parent = nullptr);
    ~FullScreenWatcher() override;
    bool trackCursor() const { return m_trackCursor; }
    void setTrackCursor(bool on);
    bool active() const;
    QVariantMap foreground() const { return m_foreground; }
    bool cursorAvailable() const { return m_trackCursor; }
    QPoint cursor() const { return m_cursor; }
Q_SIGNALS:
    void enabledChanged();
    void screenNameChanged();
    void activeChanged();
    void trackCursorChanged();
    void cursorChanged();
    void switched();
private:
    Q_SLOT void refreshForeground();
    bool m_enabled = false;
    bool m_trackCursor = false;
    QString m_screenName;
    QTimer m_cursorTimer;
    QPoint m_cursor;
    QVariantMap m_foreground;
    QList<quintptr> m_hooks;
};

class PanelShortcut : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    using QObject::QObject;
Q_SIGNALS:
    void activated();
    void clipboardActivated();
};
