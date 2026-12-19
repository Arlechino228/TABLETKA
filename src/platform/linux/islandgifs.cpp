#include "islandgifs.h"

#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QImageReader>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QtConcurrentRun>

namespace {
constexpr int maxFile = 12 * 1024 * 1024;
constexpr int maxSide = 2048;
constexpr int maxFrames = 600;
constexpr qint64 maxDecoded = 192 * 1024 * 1024;

QString libraryPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/tabletka/island-gifs");
}

// Check block boundaries before feeding data to Qt's decoder. In particular, a
// truncated stream can still yield a plausible first frame.
bool validBlocks(const QByteArray &data, const QSize &canvas, int &frames)
{
    qsizetype pos = 13;
    const auto byte = [&](qsizetype i) { return static_cast<unsigned char>(data.at(i)); };
    const auto word = [&](qsizetype i) { return int(byte(i)) + 256 * byte(i + 1); };
    const auto tableSize = [](int flags) { return flags & 0x80 ? 3 * (2 << (flags & 7)) : 0; };
    const auto skipBlocks = [&]() {
        while (pos < data.size()) {
            const int count = byte(pos++);
            if (count == 0)
                return true;
            pos += count;
        }
        return false;
    };

    pos += tableSize(byte(10));
    const qint64 frameBytes = qint64(canvas.width()) * canvas.height() * 4;
    while (pos < data.size()) {
        switch (byte(pos++)) {
        case 0x3b:
            return frames > 0 && pos == data.size();
        case 0x21:
            if (pos == data.size())
                return false;
            ++pos; // Extension label.
            break;
        case 0x2c: {
            if (data.size() - pos < 9)
                return false;
            const int width = word(pos + 4);
            const int height = word(pos + 6);
            if (width <= 0 || height <= 0 || word(pos) + width > canvas.width()
                || word(pos + 2) + height > canvas.height())
                return false;
            if (++frames > maxFrames || frames * frameBytes > maxDecoded)
                return false;
            pos += 9 + tableSize(byte(pos + 8));
            if (pos >= data.size() || byte(pos) < 2 || byte(pos) > 8)
                return false;
            ++pos; // LZW minimum code size.
            break;
        }
        default:
            return false;
        }
        if (!skipBlocks())
            return false;
    }
    return false;
}
}

QVariantMap IslandGifs::importLocal(const QUrl &source, const QString &directory)
{
    const auto error = [](const QString &message) {
        return QVariantMap{{QStringLiteral("error"), message}};
    };
    if (!source.isLocalFile() || !source.host().isEmpty() || !QFileInfo(source.toLocalFile()).isFile())
        return error(tr("Choose a local GIF file."));

    QFile input(source.toLocalFile());
    if (!input.open(QIODevice::ReadOnly))
        return error(tr("The file could not be opened."));
    if (input.size() > maxFile)
        return error(tr("The GIF exceeds 12 MiB."));
    QByteArray data = input.read(maxFile + 1);
    if (data.size() > maxFile || input.error() != QFileDevice::NoError)
        return error(tr("The GIF could not be read within the size limit."));
    if (data.size() < 14 || (!data.startsWith("GIF89a") && !data.startsWith("GIF87a")))
        return error(tr("The file is not a GIF."));

    const uchar *header = reinterpret_cast<const uchar *>(data.constData());
    const QSize canvas(header[6] + 256 * header[7], header[8] + 256 * header[9]);
    if (canvas.isEmpty() || canvas.width() > maxSide || canvas.height() > maxSide)
        return error(tr("GIF dimensions must be between 1 and 2048 pixels per side."));
    int frames = 0;
    if (!validBlocks(data, canvas, frames))
        return error(tr("The GIF is damaged or exceeds the frame or decoded memory limit."));

    QBuffer buffer(&data);
    buffer.open(QIODevice::ReadOnly);
    QImageReader reader(&buffer, "gif");
    for (int i = 0; i < frames; ++i) {
        const QImage frame = reader.read();
        if (frame.isNull() || frame.size() != canvas)
            return error(tr("Qt could not decode every frame of this GIF."));
    }

    const QString asset = QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Sha256).toHex());
    const QDir folder(directory);
    if (!QDir().mkpath(directory))
        return error(tr("TABLETKA could not create its GIF library."));
    QSaveFile output(folder.filePath(asset + QStringLiteral(".gif")));
    if (!output.open(QIODevice::WriteOnly)
        || !output.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner)
        || output.write(data) != data.size() || !output.commit())
        return error(tr("TABLETKA could not save the GIF."));
    return {{QStringLiteral("asset"), asset}};
}

QUrl IslandGifs::source(const QString &asset) const
{
    static const QRegularExpression hash(QStringLiteral("^[a-f0-9]{64}$"));
    if (!hash.match(asset).hasMatch())
        return {};
    return QUrl::fromLocalFile(QDir(libraryPath()).filePath(asset + QStringLiteral(".gif")));
}

void IslandGifs::importFile(const QUrl &source)
{
    if (m_busy)
        return;
    m_busy = true;
    emit busyChanged();
    auto *watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcherBase::finished, this, [this, watcher] {
        const auto result = watcher->result();
        watcher->deleteLater();
        m_busy = false;
        emit busyChanged();
        emit imported(result.value(QStringLiteral("asset")).toString(), result.value(QStringLiteral("error")).toString());
    });
    watcher->setFuture(QtConcurrent::run([source] { return importLocal(source, libraryPath()); }));
}
