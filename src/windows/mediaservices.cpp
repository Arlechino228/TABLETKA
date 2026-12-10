#include "mediaservices.h"
#include "nativedispatch.h"

#include <QBuffer>
#include <QDateTime>
#include <QImageReader>
#include <QQmlEngine>
#include <algorithm>
#include <functional>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Storage.Streams.h>

namespace {
namespace Media = winrt::Windows::Media::Control;
namespace Streams = winrt::Windows::Storage::Streams;
using Status = winrt::Windows::Foundation::AsyncStatus;
using Session = Media::GlobalSystemMediaTransportControlsSession;
using Manager = Media::GlobalSystemMediaTransportControlsSessionManager;
using Playback = Media::GlobalSystemMediaTransportControlsSessionPlaybackStatus;

QString text(const winrt::hstring &value)
{
    return QString::fromWCharArray(value.c_str(), qsizetype(value.size()));
}

// A thumbnail is untrusted application data. Constrain both the encoded buffer
// and the decoded dimensions before handing a compact cover to QML.
QString coverUrl(QByteArray bytes)
{
    QBuffer source(&bytes);
    source.open(QIODevice::ReadOnly);
    QImageReader reader(&source);
    const QSize size = reader.size();
    if (!size.isValid() || size.width() > 4096 || size.height() > 4096)
        return {};
    if (size.width() > 512 || size.height() > 512)
        reader.setScaledSize(size.scaled(512, 512, Qt::KeepAspectRatio));
    const auto image = reader.read();
    QByteArray encoded;
    QBuffer target(&encoded);
    if (image.isNull() || !target.open(QIODevice::WriteOnly) || !image.save(&target, "PNG"))
        return {};
    return QStringLiteral("data:image/png;base64,") + QString::fromLatin1(encoded.toBase64());
}

void readCover(const Streams::IRandomAccessStreamReference &thumbnail, std::function<void(QString)> publish)
{
    if (!thumbnail)
        return;
    thumbnail.OpenReadAsync().Completed([publish = std::move(publish)](const auto &operation, Status status) {
        if (status != Status::Completed)
            return;
        try {
            const auto stream = operation.GetResults();
            const auto size = stream.Size();
            if (size == 0 || size > 4 * 1024 * 1024)
                return;
            const Streams::DataReader reader(stream.GetInputStreamAt(0));
            reader.LoadAsync(uint32_t(size)).Completed([reader, size, publish](const auto &read, Status readStatus) {
                if (readStatus != Status::Completed)
                    return;
                try {
                    const auto loaded = read.GetResults();
                    if (loaded != size)
                        return;
                    QByteArray bytes(qsizetype(loaded), Qt::Uninitialized);
                    auto *begin = reinterpret_cast<uint8_t *>(bytes.data());
                    reader.ReadBytes(winrt::array_view<uint8_t>(begin, begin + loaded));
                    publish(coverUrl(std::move(bytes)));
                } catch (const winrt::hresult_error &) {
                }
            });
        } catch (const winrt::hresult_error &) {
        }
    });
}
}

struct WindowsPlayer::Native
{
    explicit Native(Session value) : session(std::move(value)) {}
    Session session;
    std::shared_ptr<NativeDispatch<WindowsPlayer>> dispatch;
    Session::MediaPropertiesChanged_revoker media;
    Session::PlaybackInfoChanged_revoker playback;
    Session::TimelinePropertiesChanged_revoker timeline;
    QString identity;
};

WindowsPlayer::WindowsPlayer(std::unique_ptr<Native> native, QObject *parent)
    : QObject(parent), m_native(std::move(native))
{
    m_native->identity = text(m_native->session.SourceAppUserModelId());
    m_native->dispatch = std::make_shared<NativeDispatch<WindowsPlayer>>(this);
    const auto dispatch = m_native->dispatch;
    try {
        m_native->media = m_native->session.MediaPropertiesChanged(winrt::auto_revoke, [dispatch](auto &&, auto &&) {
            dispatch->post([](WindowsPlayer *player) { player->updateMetadata(); });
        });
        m_native->playback = m_native->session.PlaybackInfoChanged(winrt::auto_revoke, [dispatch](auto &&, auto &&) {
            dispatch->post([](WindowsPlayer *player) { player->updatePlayback(); });
        });
        m_native->timeline = m_native->session.TimelinePropertiesChanged(winrt::auto_revoke, [dispatch](auto &&, auto &&) {
            dispatch->post([](WindowsPlayer *player) { player->updatePosition(); });
        });
        updatePlayback();
        updateMetadata();
    } catch (...) {
        dispatch->close();
        throw;
    }
}

WindowsPlayer::~WindowsPlayer()
{
    m_native->dispatch->close();
}

QString WindowsPlayer::identity() const
{
    return m_native->identity;
}

void WindowsPlayer::updateMetadata()
{
    const auto revision = ++m_revision;
    const auto dispatch = m_native->dispatch;
    try {
        m_native->session.TryGetMediaPropertiesAsync().Completed([dispatch, revision](const auto &operation, Status status) {
            if (status != Status::Completed)
                return;
            try {
                const auto media = operation.GetResults();
                if (!media)
                    return;
                dispatch->post([revision, title = text(media.Title()), artist = text(media.Artist()),
                                album = text(media.AlbumTitle())](WindowsPlayer *player) {
                    if (revision != player->m_revision)
                        return;
                    const bool trackChanged = title != player->m_track;
                    const bool artistChanged = artist != player->m_artist;
                    const bool albumChanged = album != player->m_album;
                    player->m_track = title;
                    player->m_artist = artist;
                    player->m_album = album;
                    if ((trackChanged || artistChanged || albumChanged) && !player->m_artUrl.isEmpty()) {
                        player->m_artUrl.clear();
                        Q_EMIT player->artUrlChanged();
                    }
                    if (trackChanged)
                        Q_EMIT player->trackChanged();
                    if (artistChanged)
                        Q_EMIT player->artistChanged();
                    if (albumChanged)
                        Q_EMIT player->metadataChanged();
                });
                readCover(media.Thumbnail(), [dispatch, revision](QString url) {
                    dispatch->post([revision, url = std::move(url)](WindowsPlayer *player) {
                        if (player->m_revision == revision && player->m_artUrl != url) {
                            player->m_artUrl = url;
                            Q_EMIT player->artUrlChanged();
                        }
                    });
                });
            } catch (const winrt::hresult_error &) {
            }
        });
    } catch (const winrt::hresult_error &) {
    }
}

void WindowsPlayer::updatePlayback()
{
    try {
        const auto info = m_native->session.GetPlaybackInfo();
        if (!info)
            return;
        switch (info.PlaybackStatus()) {
        case Playback::Playing: m_status = 2; break;
        case Playback::Paused: m_status = 3; break;
        case Playback::Stopped: m_status = 1; break;
        default: m_status = 0; break;
        }
        const auto rate = info.PlaybackRate();
        m_rate = rate ? rate.Value() : 1;
        const auto controls = info.Controls();
        m_next = controls && controls.IsNextEnabled();
        m_previous = controls && controls.IsPreviousEnabled();
        m_canSeek = controls && controls.IsPlaybackPositionEnabled();
        updatePosition();
        Q_EMIT playbackStatusChanged();
    } catch (const winrt::hresult_error &) {
    }
}

void WindowsPlayer::updatePosition()
{
    try {
        const auto timeline = m_native->session.GetTimelineProperties();
        if (!timeline)
            return;
        m_start = timeline.StartTime().count() / 10;
        m_length = std::max<qint64>(0, timeline.EndTime().count() / 10 - m_start);
        m_position = std::max<qint64>(0, timeline.Position().count() / 10 - m_start);
        const auto age = std::chrono::duration_cast<std::chrono::microseconds>(winrt::clock::now() - timeline.LastUpdatedTime()).count();
        m_sampleTime = QDateTime::currentMSecsSinceEpoch();
        if (m_status == 2 && timeline.LastUpdatedTime().time_since_epoch().count() > 0 && age > 0)
            m_position += qint64(age * m_rate);
        Q_EMIT positionChanged();
    } catch (const winrt::hresult_error &) {
    }
}

qint64 WindowsPlayer::position() const
{
    const auto elapsed = m_status == 2 && m_sampleTime > 0
        ? std::max<qint64>(0, QDateTime::currentMSecsSinceEpoch() - m_sampleTime) : 0;
    const auto current = std::max<qint64>(0, m_position + qint64(elapsed * 1000 * m_rate));
    return m_length > 0 ? std::min(current, m_length) : current;
}

void WindowsPlayer::setPosition(qint64 value)
{
    if (!m_canSeek || m_length <= 0)
        return;
    try {
        m_native->session.TryChangePlaybackPositionAsync((m_start + std::clamp<qint64>(value, 0, m_length)) * 10);
    } catch (const winrt::hresult_error &) {
    }
}

void WindowsPlayer::PlayPause()
{
    try {
        const auto info = m_native->session.GetPlaybackInfo();
        const auto controls = info ? info.Controls() : nullptr;
        if (!controls)
            return;
        if (controls.IsPlayPauseToggleEnabled())
            m_native->session.TryTogglePlayPauseAsync();
        else if (m_status == 2 && controls.IsPauseEnabled())
            m_native->session.TryPauseAsync();
        else if (m_status != 2 && controls.IsPlayEnabled())
            m_native->session.TryPlayAsync();
    } catch (const winrt::hresult_error &) {
    }
}

void WindowsPlayer::Next()
{
    if (!m_next)
        return;
    try {
        m_native->session.TrySkipNextAsync();
    } catch (const winrt::hresult_error &) {
    }
}

void WindowsPlayer::Previous()
{
    if (!m_previous)
        return;
    try {
        m_native->session.TrySkipPreviousAsync();
    } catch (const winrt::hresult_error &) {
    }
}

struct WindowsMedia::Native
{
    Manager manager{nullptr};
    Manager::SessionsChanged_revoker sessions;
    std::shared_ptr<NativeDispatch<WindowsMedia>> dispatch;
};

WindowsMedia::WindowsMedia(QObject *parent) : QObject(parent), m_native(std::make_unique<Native>())
{
    const auto dispatch = m_native->dispatch = std::make_shared<NativeDispatch<WindowsMedia>>(this);
    try {
        Manager::RequestAsync().Completed([dispatch](const auto &operation, Status status) {
            if (status != Status::Completed)
                return;
            try {
                dispatch->post([manager = operation.GetResults(), dispatch](WindowsMedia *media) {
                    try {
                        if (!manager)
                            return;
                        media->m_native->manager = manager;
                        media->m_native->sessions = manager.SessionsChanged(winrt::auto_revoke, [dispatch](auto &&, auto &&) {
                            dispatch->post([](WindowsMedia *receiver) { receiver->refresh(); });
                        });
                        media->refresh();
                    } catch (const winrt::hresult_error &) {
                    }
                });
            } catch (const winrt::hresult_error &) {
            }
        });
    } catch (const winrt::hresult_error &) {
    }
}

WindowsMedia::~WindowsMedia()
{
    m_native->dispatch->close();
}

void WindowsMedia::refresh()
{
    QVariantList players;
    try {
        for (const auto &session : m_native->manager.GetSessions()) {
            WindowsPlayer *match = nullptr;
            for (const auto &item : m_players) {
                auto *player = item.value<WindowsPlayer *>();
                if (player->m_native->session == session) {
                    match = player;
                    break;
                }
            }
            if (!match) {
                try {
                    match = new WindowsPlayer(std::make_unique<WindowsPlayer::Native>(session), this);
                } catch (const winrt::hresult_error &) {
                    continue;
                }
            }
            players.append(QVariant::fromValue(match));
        }
    } catch (const winrt::hresult_error &) {
        return;
    }
    if (players == m_players)
        return;
    const auto previous = std::exchange(m_players, players);
    Q_EMIT playersChanged();
    for (const auto &item : previous) {
        if (!players.contains(item))
            item.value<WindowsPlayer *>()->deleteLater();
    }
}

WindowsPlayer *WindowsMedia::find(const QString &identity, const QString &title) const
{
    for (const auto &item : m_players) {
        auto *player = item.value<WindowsPlayer *>();
        if (player->identity() == identity && player->property("track").toString() == title)
            return player;
    }
    return nullptr;
}

void MprisSeeks::askPosition(const QString &identity, const QString &title)
{
    auto *engine = qmlEngine(this);
    auto *media = engine ? engine->singletonInstance<WindowsMedia *>("Island", "WindowsMedia") : nullptr;
    if (auto *player = media ? media->find(identity, title) : nullptr) {
        player->updatePosition();
        Q_EMIT positionRead(identity, title, player->position());
    }
}
