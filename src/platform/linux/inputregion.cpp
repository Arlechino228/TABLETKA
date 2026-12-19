#include "inputregion.h"

#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QPainterPath>
#include <QGuiApplication>
#include <QRegion>
#include <QScreen>

QRect InputRegion::maskRect(const QRectF &rect)
{
    const QRect r = rect.toAlignedRect();
    return r.isEmpty() ? QRect(r.topLeft(), QSize(1, 1)) : r;
}

void InputRegion::set(QWindow *window, const QRectF &rect)
{
    const QRegion mask(maskRect(rect));
    if (window && window->mask() != mask)
        window->setMask(mask);
}

void InputRegion::setRegions(QWindow *window, const QVariantList &regions)
{
    QRegion mask;
    for (const auto &value : regions) {
        const auto rect = value.toRectF();
        if (!rect.isEmpty())
            mask += rect.toAlignedRect();
    }
    if (mask.isEmpty()) {
        setPassthrough(window);
    } else if (window && window->mask() != mask) {
        window->setMask(mask);
    }
}

void InputRegion::setShellEdge(QWindow *window, int position)
{
    if (!window || !QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
        return;
    using Layer = LayerShellQt::Window;
    auto *layer = Layer::get(window);
    const auto edge = position == 6 ? Layer::AnchorLeft : position == 7 ? Layer::AnchorRight
        : position >= 3 && position <= 5 ? Layer::AnchorBottom : Layer::AnchorTop;
    layer->setAnchors(edge);
    layer->setExclusiveEdge(edge);
}

void InputRegion::setKeyboard(QWindow *window, bool on, bool exclusive)
{
    if (window)
        LayerShellQt::Window::get(window)->setKeyboardInteractivity(!on      ? LayerShellQt::Window::KeyboardInteractivityNone
                                                                     : exclusive ? LayerShellQt::Window::KeyboardInteractivityExclusive
                                                                                 : LayerShellQt::Window::KeyboardInteractivityOnDemand);
}

void InputRegion::setLayer(QWindow *window, bool overlay)
{
    if (window)
        LayerShellQt::Window::get(window)->setLayer(overlay ? LayerShellQt::Window::LayerOverlay : LayerShellQt::Window::LayerTop);
}

QRegion InputRegion::roundedRegion(const QRectF &rect, qreal radius)
{
    if (rect.isEmpty())
        return {};
    QPainterPath path;
    path.addRoundedRect(rect, radius, radius);
    return QRegion(path.toFillPolygon().toPolygon());
}

void InputRegion::setBlur(QWindow *window, const QRectF &rect, qreal radius, bool on)
{
    if (!window)
        return;
    const QRegion region = roundedRegion(rect, radius);
    KWindowEffects::enableBlurBehind(window, on && !region.isEmpty(), region);
}

void InputRegion::setBlurRegions(QWindow *window, const QVariantList &regions, qreal radius)
{
    if (!window)
        return;
    QRegion blur;
    for (const auto &value : regions)
        blur += roundedRegion(value.toRectF(), radius);
    KWindowEffects::enableBlurBehind(window, !blur.isEmpty(), blur);
}

void InputRegion::setPassthrough(QWindow *window)
{
    // Qt translates an empty QRegion to the default (full surface) Wayland input
    // region. A nonempty rectangle outside the surface leaves no input targets.
    const QRegion mask(QRect(-2, -2, 1, 1));
    if (window && window->mask() != mask)
        window->setMask(mask);
}

void InputRegion::reserve(QWindow *window, int height)
{
    if (window && QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
        LayerShellQt::Window::get(window)->setExclusiveZone(height > 0 ? height : -1);
}

QRect InputRegion::workArea(QWindow *window) const
{
    return window && window->screen() ? window->screen()->availableGeometry() : QRect();
}
