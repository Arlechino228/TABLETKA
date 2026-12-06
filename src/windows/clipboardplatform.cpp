#include "clipboardplatform.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <utility>

void ClipboardPlatform::watch(QObject *receiver, std::function<void(const QMimeData *)> onClipboardChanged)
{
    auto *clip = QGuiApplication::clipboard();
    QObject::connect(clip, &QClipboard::dataChanged, receiver,
                     [clip, onClipboardChanged = std::move(onClipboardChanged)] {
        const auto *mime = clip->mimeData();
        if (!mime || mime->hasFormat(QStringLiteral("application/x-qt-windows-mime;value=\"ExcludeClipboardContentFromMonitorProcessing\"")))
            return;
        const auto history = mime->data(QStringLiteral("application/x-qt-windows-mime;value=\"CanIncludeInClipboardHistory\""));
        if (history != QByteArray(4, '\0'))
            onClipboardChanged(mime);
    });
}

void ClipboardPlatform::copy(QMimeData *mime)
{
    QGuiApplication::clipboard()->setMimeData(mime);
}
