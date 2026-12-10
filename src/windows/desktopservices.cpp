#include "desktopservices.h"

#include <QApplication>
#include <QCursor>
#include <QHash>
#include <QPainterPath>
#include <QScreen>
#include <QSystemTrayIcon>
#include <QTransform>
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <algorithm>

namespace {
QHash<HWINEVENTHOOK, FullScreenWatcher *> watchers;

void CALLBACK windowChanged(HWINEVENTHOOK hook, DWORD event, HWND window, LONG object, LONG child, DWORD, DWORD)
{
    if (event != EVENT_SYSTEM_FOREGROUND && (window != GetForegroundWindow() || object != OBJID_WINDOW || child))
        return;
    if (auto *watcher = watchers.value(hook))
        QMetaObject::invokeMethod(watcher, "refreshForeground", Qt::QueuedConnection);
}
}

InputRegion::~InputRegion()
{
    reserve(nullptr, 0);
}

void InputRegion::setPassthrough(QWindow *window, bool enabled)
{
    const auto hwnd = reinterpret_cast<HWND>(window->winId());
    const auto old = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    const auto flags = enabled ? old | WS_EX_TRANSPARENT : old & ~WS_EX_TRANSPARENT;
    if (old != flags) {
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, flags);
        if ((GetWindowLongPtrW(hwnd, GWL_EXSTYLE) & WS_EX_TRANSPARENT) == (flags & WS_EX_TRANSPARENT))
            SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                         SWP_FRAMECHANGED | SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER);
    }
}

bool InputRegion::reserve(QWindow *window, int height)
{
    APPBARDATA data{};
    data.cbSize = sizeof(data);
    const WId id = window && height > 0 ? window->winId() : 0;
    if (m_appBar && id != m_appBar) {
        data.hWnd = reinterpret_cast<HWND>(m_appBar);
        SHAppBarMessage(ABM_REMOVE, &data);
        m_appBar = 0;
    }
    if (!id)
        return true;
    data.hWnd = reinterpret_cast<HWND>(id);
    MONITORINFO monitor{sizeof(monitor)};
    if (!GetMonitorInfoW(MonitorFromWindow(data.hWnd, MONITOR_DEFAULTTONEAREST), &monitor))
        return false;
    if (!m_appBar) {
        data.uCallbackMessage = WM_APP + 12;
        if (!SHAppBarMessage(ABM_NEW, &data))
            return false;
        m_appBar = id;
    }
    data.uEdge = ABE_TOP;
    data.rc = monitor.rcMonitor;
    SHAppBarMessage(ABM_QUERYPOS, &data);
    data.rc.bottom = data.rc.top + qRound(height * window->devicePixelRatio());
    if (SHAppBarMessage(ABM_SETPOS, &data)) {
        window->setProperty("reservedTop", (data.rc.top - monitor.rcMonitor.top) / window->devicePixelRatio());
        return true;
    }
    reserve(nullptr, 0);
    return false;
}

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
    connect(this, &FullScreenWatcher::screenNameChanged, this, [this] {
        refreshForeground();
        Q_EMIT activeChanged();
    });
    for (const DWORD event : {EVENT_SYSTEM_FOREGROUND, EVENT_OBJECT_LOCATIONCHANGE,
                              EVENT_SYSTEM_MINIMIZESTART, EVENT_SYSTEM_MINIMIZEEND}) {
        if (const auto hook = SetWinEventHook(event, event, nullptr, windowChanged, 0, 0,
                                             WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS)) {
            watchers.insert(hook, this);
            m_hooks.append(reinterpret_cast<quintptr>(hook));
        }
    }
    QTimer::singleShot(0, this, &FullScreenWatcher::refreshForeground);
    auto *foregroundPoll = new QTimer(this);
    connect(foregroundPoll, &QTimer::timeout, this, &FullScreenWatcher::refreshForeground);
    foregroundPoll->start(750);
    m_cursorTimer.setInterval(33);
    connect(&m_cursorTimer, &QTimer::timeout, this, [this] {
        const auto cursor = QCursor::pos();
        if (m_cursor != cursor) {
            m_cursor = cursor;
            Q_EMIT cursorChanged();
        }
    });
}

FullScreenWatcher::~FullScreenWatcher()
{
    for (const auto id : m_hooks) {
        const auto hook = reinterpret_cast<HWINEVENTHOOK>(id);
        watchers.remove(hook);
        UnhookWinEvent(hook);
    }
}

bool FullScreenWatcher::active() const
{
    return m_foreground.value("fullscreen").toBool()
        && m_foreground.value("output").toString() == m_screenName;
}

void FullScreenWatcher::refreshForeground()
{
    QVariantMap next{{"ready", true}};
    const auto foreground = GetForegroundWindow();
    DWORD pid = 0;
    GetWindowThreadProcessId(foreground, &pid);
    if (pid == GetCurrentProcessId())
        return;
    MONITORINFOEXW monitor{};
    monitor.cbSize = sizeof(monitor);
    RECT frame{};
    DWORD cloaked = 0;
    wchar_t windowClass[64]{};
    if (foreground)
        GetClassNameW(foreground, windowClass, int(std::size(windowClass)));
    if (foreground)
        DwmGetWindowAttribute(foreground, DWMWA_CLOAKED, &cloaked, sizeof(cloaked));
    if (foreground && IsWindowVisible(foreground) && !IsIconic(foreground) && !cloaked
        && foreground != GetShellWindow() && wcscmp(windowClass, L"WorkerW") != 0
        && wcscmp(windowClass, L"Progman") != 0 && wcscmp(windowClass, L"Shell_TrayWnd") != 0
        && GetMonitorInfoW(MonitorFromWindow(foreground, MONITOR_DEFAULTTONEAREST), &monitor)
        && (SUCCEEDED(DwmGetWindowAttribute(foreground, DWMWA_EXTENDED_FRAME_BOUNDS, &frame, sizeof(frame)))
            || GetWindowRect(foreground, &frame))) {
        const auto screens = QGuiApplication::screens();
        const auto target = std::find_if(screens.cbegin(), screens.cend(), [&](QScreen *screen) {
            return screen->name() == m_screenName;
        });
        if (target != screens.cend()) {
            const auto origin = (*target)->geometry().topLeft();
            MONITORINFOEXW targetMonitor{};
            targetMonitor.cbSize = sizeof(targetMonitor);
            RECT overlap{};
            const auto handle = MonitorFromPoint(POINT{origin.x(), origin.y()}, MONITOR_DEFAULTTONULL);
            if (handle && GetMonitorInfoW(handle, &targetMonitor)
                && targetMonitor.rcMonitor.left == origin.x() && targetMonitor.rcMonitor.top == origin.y()
                && IntersectRect(&overlap, &frame, &targetMonitor.rcMonitor))
                monitor = targetMonitor;
        }
        const auto deviceName = QString::fromWCharArray(monitor.szDevice);
        const QPoint nativeOrigin(monitor.rcMonitor.left, monitor.rcMonitor.top);
        // Qt may report the EDID name while Win32 reports the display device name.
        // On Windows Qt scales the screen size while retaining its native origin.
        const auto found = std::find_if(screens.cbegin(), screens.cend(), [&](QScreen *screen) {
            return screen->name() == deviceName || screen->geometry().topLeft() == nativeOrigin;
        });
        if (found != screens.cend()) {
            auto *screen = *found;
            const auto scale = screen->devicePixelRatio();
            const auto origin = screen->geometry().topLeft();
            const auto logical = [&](const RECT &rect) {
                return QRectF(origin.x() + (rect.left - monitor.rcMonitor.left) / scale,
                              origin.y() + (rect.top - monitor.rcMonitor.top) / scale,
                              (rect.right - rect.left) / scale, (rect.bottom - rect.top) / scale);
            };
            const auto geometry = logical(frame);
            const bool fullscreen = !IsZoomed(foreground) && geometry.contains(QRectF(screen->geometry()).adjusted(2, 2, -2, -2));
            next.insert("output", screen->name());
            next.insert("geometry", geometry);
            next.insert("work", logical(monitor.rcWork));
            next.insert("fullscreen", fullscreen);
            next.insert("maximized", bool(IsZoomed(foreground)));
        }
        if (const auto process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid)) {
            wchar_t path[32768];
            DWORD length = std::size(path);
            if (QueryFullProcessImageNameW(process, 0, path, &length))
                next.insert("app", QString::fromWCharArray(path, length).section(u'\\', -1));
            CloseHandle(process);
        }
    }
    if (next != m_foreground) {
        m_foreground = next;
        Q_EMIT switched();
        Q_EMIT activeChanged();
    }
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
