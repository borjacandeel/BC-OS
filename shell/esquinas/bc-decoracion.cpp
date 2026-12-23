// Marco de las apps Qt de terceros en Wayland (QT_WAYLAND_DECORATION=bc): barra con el semáforo de BC y las CUATRO
// esquinas redondeadas y suavizadas, sin necesitar 3D. El contenido de la app es un rectángulo que pinta ella misma, así
// que abajo queda una franja del color de la ventana donde cabe la curva (la de Qt, «adwaita», deja rectas las de abajo).
// Usa la interfaz privada de Qt: bc-session solo lo activa si se compiló con la misma versión de Qt que hay instalada.
#include <QCursor>
#include <QGuiApplication>
#include <QPainter>
#include <QPainterPath>
#include <QPalette>
#include <QProcess>
#include <QTimer>
#include <QWindow>
#include <QtWaylandClient/private/qwaylandabstractdecoration_p.h>
#include <QtWaylandClient/private/qwaylanddecorationplugin_p.h>
#include <QtWaylandClient/private/qwaylandshellsurface_p.h>
#include <QtWaylandClient/private/qwaylandwindow_p.h>

using namespace QtWaylandClient;

class BcDecoration : public QWaylandAbstractDecoration {
    static constexpr int Radius = 16, Title = 32, Bottom = 11, Side = 1, Grab = 6;   // Grab: margen invisible para redimensionar
    static constexpr int Size = 14, Gap = 9, Left = 18;                              // semáforo (Theme.qml)
    enum Button { None, Close, Min, Zoom };

public:
    bool plain() const {   // a pantalla completa o maximizada: sin curva ni margen
        return waylandWindow() && (waylandWindow()->windowStates() & (Qt::WindowMaximized | Qt::WindowFullScreen));
    }
    QMargins margins(MarginsType t = Full) const override {
        const int g = plain() ? 0 : Grab;
        const QMargins shadow(g, g, g, g), frame = plain() ? QMargins(0, Title, 0, 0) : QMargins(Side, Title, Side, Bottom);
        return t == ShadowsOnly ? shadow : t == ShadowsExcluded ? frame : shadow + frame;
    }

protected:
    QRectF frame() const {
        const QSize s = waylandWindow()->surfaceSize();
        const int g = plain() ? 0 : Grab;
        return QRectF(g, g, s.width() - 2 * g, s.height() - 2 * g);
    }
    QRectF button(int i) const {
        const QRectF f = frame();
        return {f.x() + Left + (i - 1) * (Size + Gap), f.y() + (Title - Size) / 2.0, qreal(Size), qreal(Size)};
    }
    bool has(int i) const {
        const Qt::WindowFlags fl = window()->flags();
        if (!(fl & Qt::CustomizeWindowHint) && (fl & Qt::WindowType_Mask) != Qt::Dialog) return i != Zoom || resizable();
        return i == Close ? !(fl & Qt::CustomizeWindowHint) || (fl & Qt::WindowCloseButtonHint)
             : i == Min ? bool(fl & Qt::WindowMinimizeButtonHint) : (fl & Qt::WindowMaximizeButtonHint) && resizable();
    }
    bool resizable() const { return window()->minimumSize() != window()->maximumSize() || window()->minimumSize().isEmpty(); }

    void paint(QPaintDevice *device) override {
        const QPalette pal = QGuiApplication::palette();
        const QColor bg = pal.color(QPalette::Active, QPalette::Window), fg = pal.color(QPalette::Active, QPalette::WindowText);
        const bool dark = bg.lightnessF() < 0.5, active = waylandWindow()->isActive();
        const QRectF f = frame();
        const qreal r = plain() ? 0 : Radius;
        QPainter p(device);
        p.setRenderHint(QPainter::Antialiasing);
        p.setCompositionMode(QPainter::CompositionMode_Source);
        p.fillRect(QRectF(QPointF(0, 0), QSizeF(waylandWindow()->surfaceSize())), Qt::transparent);
        p.setCompositionMode(QPainter::CompositionMode_SourceOver);
        p.setPen(Qt::NoPen);
        p.setBrush(bg);
        p.drawRoundedRect(f, r, r);
        if (!plain()) {   // filo, como el de las ventanas de BC
            p.setBrush(Qt::NoBrush);
            p.setPen(QPen(dark ? QColor(255, 255, 255, 40) : QColor(0, 0, 0, 40), 1));
            p.drawRoundedRect(f.adjusted(0.5, 0.5, -0.5, -0.5), r - 0.5, r - 0.5);
        }
        p.setPen(Qt::NoPen);
        static const QColor on[] = {{}, QColor("#FF5F57"), QColor("#FEBC2E"), QColor("#28C840")};
        for (int i = Close; i <= Zoom; ++i) {
            const QRectF b = button(i);
            QColor c = on[i];
            if (!has(i) || !(active || m_over)) c = dark ? QColor(255, 255, 255, 56) : QColor(0, 0, 0, 46);
            if (m_down == i) c = c.darker(128);
            p.setBrush(c);
            p.drawEllipse(b);
            if (!m_over || !has(i)) continue;
            p.setPen(QPen(QColor(0, 0, 0, 150), 1.5, Qt::SolidLine, Qt::RoundCap));
            const QPointF o = b.center();
            const qreal k = 2.6;
            if (i == Close) { p.drawLine(o + QPointF(-k, -k), o + QPointF(k, k)); p.drawLine(o + QPointF(k, -k), o + QPointF(-k, k)); }
            else { p.drawLine(o + QPointF(-k - 0.6, 0), o + QPointF(k + 0.6, 0)); if (i == Zoom) p.drawLine(o + QPointF(0, -k - 0.6), o + QPointF(0, k + 0.6)); }
            p.setPen(Qt::NoPen);
        }
        QFont font = QGuiApplication::font();
        font.setPixelSize(13);
        font.setWeight(QFont::Bold);
        p.setFont(font);
        QColor tc = fg;
        if (!active) tc.setAlphaF(0.5);
        p.setPen(tc);
        const int side = Left + 3 * Size + 2 * Gap + 12;
        const QRectF tr(f.x() + side, f.y(), f.width() - 2 * side, Title);
        if (tr.width() > 20) p.drawText(tr, Qt::AlignCenter, QFontMetricsF(font).elidedText(waylandWindow()->windowTitle(), Qt::ElideRight, tr.width()));
    }

    Qt::Edges edges(const QPointF &q) const {
        if (plain() || !resizable()) return {};
        const QRectF f = frame();
        const qreal in = 4, corner = 14;
        const bool l = q.x() < f.left() + in, r = q.x() > f.right() - in, t = q.y() < f.top() + in, b = q.y() > f.bottom() - in;
        const bool nl = q.x() < f.left() + corner, nr = q.x() > f.right() - corner, nt = q.y() < f.top() + corner, nb = q.y() > f.bottom() - corner;
        Qt::Edges e;
        if (l || ((t || b) && nl)) e |= Qt::LeftEdge; else if (r || ((t || b) && nr)) e |= Qt::RightEdge;
        if (t || ((l || r) && nt)) e |= Qt::TopEdge; else if (b || ((l || r) && nb)) e |= Qt::BottomEdge;
        return e;
    }
    int hit(const QPointF &q) const {
        for (int i = Close; i <= Zoom; ++i) if (has(i) && button(i).adjusted(-4, -6, 4, 6).contains(q)) return i;
        return None;
    }
    void hover(bool on) { if (on != m_over) { m_over = on; repaint(); } }
    void repaint() { update(); window()->requestUpdate(); }
    void press(int i) {
        if (i == Close) QTimer::singleShot(0, window(), [w = window()] { w->close(); });
        else if (i == Min) { if (!ctl("minimize")) window()->showMinimized(); }
        else if (i == Zoom) toggleZoom();
    }
    // sway no atiende las peticiones de minimizar ni maximizar: las hace el panel. Hyprland sí maximiza
    static bool ctl(const char *a) { return QProcess::startDetached(QStringLiteral("bc-ctl"), {QLatin1String(a)}); }
    void toggleZoom() {
        if (!qEnvironmentVariableIsEmpty("SWAYSOCK") && ctl("zoom")) return;
        window()->setWindowStates(window()->windowStates() ^ Qt::WindowMaximized);
    }

    bool handleMouse(QWaylandInputDevice *dev, const QPointF &q, const QPointF &, Qt::MouseButtons b, Qt::KeyboardModifiers) override {
        const QRectF f = frame();
        const QRectF all = button(Close).united(button(Zoom)).adjusted(-6, -6, 6, 6);
        const Qt::Edges e = edges(q);
        const bool title = q.y() < f.top() + Title;
        hover(!e && all.contains(q));
        const Qt::CursorShape sh = e == (Qt::LeftEdge | Qt::TopEdge) || e == (Qt::RightEdge | Qt::BottomEdge) ? Qt::SizeFDiagCursor
            : e == (Qt::RightEdge | Qt::TopEdge) || e == (Qt::LeftEdge | Qt::BottomEdge) ? Qt::SizeBDiagCursor
            : (e & (Qt::LeftEdge | Qt::RightEdge)) ? Qt::SizeHorCursor : e ? Qt::SizeVerCursor : Qt::ArrowCursor;
#if QT_CONFIG(cursor)
        waylandWindow()->applyCursor(dev, QCursor(sh));
#endif
        if (isLeftClicked(b)) {
            m_down = e ? None : hit(q);
            if (m_down) repaint();
            else if (e) startResize(dev, e, b);
            else if (title) {
                if (m_last.isValid() && m_last.elapsed() < 400) { m_last.invalidate(); if (has(Zoom)) toggleZoom(); }
                else { m_last.start(); m_move = q; }
            }
        } else if (isLeftReleased(b)) {
            const int d = m_down;
            m_down = None; m_move = {};
            if (d) { repaint(); if (hit(q) == d) press(d); }
        } else if (isRightClicked(b) && title) showWindowMenu(dev);
        else if ((b & Qt::LeftButton) && !m_move.isNull() && (q - m_move).manhattanLength() > 3) { m_move = {}; m_last.invalidate(); if (auto *sh = waylandWindow()->shellSurface()) sh->move(dev); }
        setMouseButtons(b);
        return true;
    }
    bool handleTouch(QWaylandInputDevice *dev, const QPointF &q, const QPointF &, QEventPoint::State st, Qt::KeyboardModifiers) override {
        if (st != QEventPoint::Pressed) return false;
        if (const int i = hit(q)) { press(i); return true; }
        const Qt::Edges e = edges(q);
        if (e) startResize(dev, e, Qt::LeftButton); else if (q.y() < frame().top() + Title) startMove(dev, Qt::LeftButton); else return false;
        return true;
    }

private:
    bool m_over = false;
    int m_down = None;
    QPointF m_move;
    QElapsedTimer m_last;
};

class BcDecorationPlugin : public QWaylandDecorationPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QWaylandDecorationFactoryInterface_iid FILE "bc-decoracion.json")
public:
    QWaylandAbstractDecoration *create(const QString &, const QStringList &) override { return new BcDecoration; }
};

#include "bc-decoracion.moc"
