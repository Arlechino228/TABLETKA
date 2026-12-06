#include "desktopservices.h"

#include <QApplication>
#include <QCursor>
#include <QPainterPath>
#include <QSystemTrayIcon>
#include <QTransform>
#include <windows.h>
#include <algorithm>

void InputRegion::setShape(QWindow *window, const QRectF &rect, qreal bottomRadius, qreal topRadius, qreal ear)
{
    if (!window)
        return;

    QRegion region;
    if (!rect.isEmpty()) {
        const qreal left = rect.left();
        const qreal top = rect.top();
        const qreal right = rect.right();
        const qreal bottom = rect.bottom();
        const qreal bottomR = std::clamp(bottomRadius, 0.0, std::min(rect.height(), rect.width() / 2));
        const qreal topR = std::clamp(topRadius, 0.0, std::min(rect.height() - bottomR, rect.width() / 2));
        ear = std::clamp(ear, 0.0, rect.height() - bottomR);
        QPainterPath path;
        path.moveTo(left + topR - ear, top);
        path.lineTo(right - topR + ear, top);
        if (topR > 0) {
            path.arcTo(right - 2 * topR, top, 2 * topR, 2 * topR, 90, -90);
        } else if (ear > 0) {
            path.arcTo(right, top, 2 * ear, 2 * ear, 90, 90);
        }
        path.lineTo(right, bottom - bottomR);
        if (bottomR > 0)
            path.arcTo(right - 2 * bottomR, bottom - 2 * bottomR, 2 * bottomR, 2 * bottomR, 0, -90);
        path.lineTo(left + bottomR, bottom);
        if (bottomR > 0)
            path.arcTo(left, bottom - 2 * bottomR, 2 * bottomR, 2 * bottomR, 270, -90);
        path.lineTo(left, top + topR + ear);
        if (topR > 0) {
            path.arcTo(left, top, 2 * topR, 2 * topR, 180, -90);
        } else if (ear > 0) {
            path.arcTo(left - 2 * ear, top, 2 * ear, 2 * ear, 0, 90);
        }
        path.closeSubpath();
        const qreal scale = window->devicePixelRatio();
        region = QRegion(QTransform::fromScale(scale, scale).map(path).toFillPolygon().toPolygon());
    }
    const WId id = window->winId();
    if (id == m_window && region == m_region)
        return;
    HRGN native = CreateRectRgn(0, 0, 0, 0);
    if (!native)
        return;
    for (const QRect &part : region) {
        HRGN piece = CreateRectRgn(part.x(), part.y(), part.x() + part.width(), part.y() + part.height());
        if (!piece || CombineRgn(native, native, piece, RGN_OR) == ERROR) {
            if (piece)
                DeleteObject(piece);
            DeleteObject(native);
            return;
        }
        DeleteObject(piece);
    }
    if (SetWindowRgn(reinterpret_cast<HWND>(id), native, TRUE)) {
        m_window = id;
        m_region = region;
    } else {
        DeleteObject(native);
    }
}

void InputRegion::setKeyboard(QWindow *window, bool enabled, bool exclusive)
{
    if (!window)
        return;

    const auto handle = reinterpret_cast<HWND>(window->winId());
    const LONG_PTR previous = GetWindowLongPtrW(handle, GWL_EXSTYLE);
    const LONG_PTR flags = enabled ? previous & ~WS_EX_NOACTIVATE : previous | WS_EX_NOACTIVATE;
    if (flags != previous)
        SetWindowLongPtrW(handle, GWL_EXSTYLE, flags);
    if (enabled && exclusive)
        window->requestActivate();
}

void Notifier::setTray(QSystemTrayIcon *tray)
{
    m_tray = tray;
}

void Notifier::timerDone(const QString &title, const QString &body)
{
    if (m_tray && QSystemTrayIcon::supportsMessages())
        m_tray->showMessage(title, body);
    else
        QApplication::beep();
}

FullScreenWatcher::FullScreenWatcher(QObject *parent) : QObject(parent)
{
    m_cursorTimer.setInterval(33);
    connect(&m_cursorTimer, &QTimer::timeout, this, [this] {
        const auto cursor = QCursor::pos();
        if (m_cursor != cursor) {
            m_cursor = cursor;
            Q_EMIT cursorChanged();
        }
    });
}

void FullScreenWatcher::setTrackCursor(bool on)
{
    if (m_trackCursor == on)
        return;

    m_trackCursor = on;
    if (on) {
        m_cursor = QCursor::pos();
        m_cursorTimer.start();
    } else {
        m_cursorTimer.stop();
    }
    Q_EMIT trackCursorChanged();
    Q_EMIT cursorChanged();
}
