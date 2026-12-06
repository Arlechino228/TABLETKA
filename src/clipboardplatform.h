#pragma once

#include <functional>

class QObject;
class QMimeData;

namespace ClipboardPlatform
{
void watch(QObject *receiver, std::function<void(const QMimeData *)> onClipboardChanged);
void copy(QMimeData *mime);
}
