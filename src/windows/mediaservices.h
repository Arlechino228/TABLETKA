#pragma once

#include <QObject>
#include <QVariantList>
#include <memory>
#include <qqmlintegration.h>

class WindowsPlayer : public QObject
{
    Q_OBJECT
    QML_ANONYMOUS
    Q_PROPERTY(QString identity READ identity CONSTANT)
    Q_PROPERTY(QString desktopEntry READ identity CONSTANT)
    Q_PROPERTY(QString track MEMBER m_track NOTIFY trackChanged)
    Q_PROPERTY(QString artist MEMBER m_artist NOTIFY artistChanged)
    Q_PROPERTY(QString album MEMBER m_album NOTIFY metadataChanged)
    Q_PROPERTY(QString artUrl MEMBER m_artUrl NOTIFY artUrlChanged)
    Q_PROPERTY(int playbackStatus MEMBER m_status NOTIFY playbackStatusChanged)
    Q_PROPERTY(bool canGoNext MEMBER m_next NOTIFY playbackStatusChanged)
    Q_PROPERTY(bool canGoPrevious MEMBER m_previous NOTIFY playbackStatusChanged)
    Q_PROPERTY(bool canSeek MEMBER m_canSeek NOTIFY playbackStatusChanged)
    Q_PROPERTY(bool canRaise READ canRaise CONSTANT)
    Q_PROPERTY(bool canSetVolume READ canSetVolume CONSTANT)
    Q_PROPERTY(qint64 position READ position WRITE setPosition NOTIFY positionChanged)
    Q_PROPERTY(qint64 length MEMBER m_length NOTIFY positionChanged)
    Q_PROPERTY(double rate MEMBER m_rate NOTIFY playbackStatusChanged)
public:
    ~WindowsPlayer() override;
    QString identity() const;
    bool canRaise() const { return false; }
    bool canSetVolume() const { return false; }
    qint64 position() const;
    void setPosition(qint64 position);
    Q_INVOKABLE void PlayPause();
    Q_INVOKABLE void Next();
    Q_INVOKABLE void Previous();
    Q_INVOKABLE void updatePosition();

Q_SIGNALS:
    void trackChanged();
    void artistChanged();
    void metadataChanged();
    void artUrlChanged();
    void playbackStatusChanged();
    void positionChanged();

private:
    friend class WindowsMedia;
    struct Native;
    explicit WindowsPlayer(std::unique_ptr<Native> native, QObject *parent);
    void updateMetadata();
    void updatePlayback();

    std::unique_ptr<Native> m_native;
    QString m_track;
    QString m_artist;
    QString m_album;
    QString m_artUrl;
    qint64 m_length = 0;
    qint64 m_start = 0;
    qint64 m_position = 0;
    qint64 m_sampleTime = 0;
    quint64 m_revision = 0;
    double m_rate = 1;
    int m_status = 0;
    bool m_next = false;
    bool m_previous = false;
    bool m_canSeek = false;
};

class WindowsMedia : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList players READ players NOTIFY playersChanged)
public:
    explicit WindowsMedia(QObject *parent = nullptr);
    ~WindowsMedia() override;
    QVariantList players() const { return m_players; }
    WindowsPlayer *find(const QString &identity, const QString &title) const;
Q_SIGNALS:
    void playersChanged();

private:
    struct Native;
    void refresh();
    std::unique_ptr<Native> m_native;
    QVariantList m_players;
};

class MprisSeeks : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
public:
    using QObject::QObject;
    Q_INVOKABLE void askPosition(const QString &identity, const QString &title);
Q_SIGNALS:
    void seeked(const QString &identity, const QString &title, qlonglong position);
    void positionRead(const QString &identity, const QString &title, qlonglong position);
};
