#include "clipboardplatform.h"

#include <KSystemClipboard>
#include <utility>

void ClipboardPlatform::watch(QObject *receiver, std::function<void(const QMimeData *)> onClipboardChanged)
{
    // Wayland data-control sees clipboard changes even while TABLETKA is unfocused.
    auto *clip = KSystemClipboard::instance();
    QObject::connect(clip, &KSystemClipboard::changed, receiver,
                     [clip, onClipboardChanged = std::move(onClipboardChanged)](QClipboard::Mode mode) {
        if (mode == QClipboard::Clipboard)
            onClipboardChanged(clip->mimeData(QClipboard::Clipboard));
    });
}

void ClipboardPlatform::copy(QMimeData *mime)
{
    KSystemClipboard::instance()->setMimeData(mime, QClipboard::Clipboard);
}
