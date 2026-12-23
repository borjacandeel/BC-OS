#pragma once
#include <QPointF>
#include <QRectF>
#include <QtMath>

// Forma del efecto genio, común a la GPU (GenieMesh) y al dibujado por software (GenieItem).
// Se calcula siempre «hacia abajo»; con el Dock a un lado, quien dibuja gira las coordenadas (toDown / fromDown).
//   1) los lados se curvan hacia el hueco del Dock mientras el borde de abajo se estira hasta él;
//   2) el borde de arriba baja por el embudo y la ventana acaba siendo, exactamente, la miniatura del Dock.
struct GenieShape {
    enum Side { Down, Left, Right };
    qreal x0, y0, w, h;       // ventana
    qreal fx, fy, fw, fh;     // miniatura del Dock
    qreal top, bottom, bend;  // fotograma actual

    static qreal clamp01(qreal x) { return x < 0 ? 0 : (x > 1 ? 1 : x); }
    static qreal ss(qreal t) { t = clamp01(t); return t * t * (3 - 2 * t); }

    static QRectF toDown(const QRectF &r, int side) {
        if (side == Left) return QRectF(r.y(), -r.right(), r.height(), r.width());
        if (side == Right) return QRectF(r.y(), r.x(), r.height(), r.width());
        return r;
    }
    static QPointF fromDown(qreal x, qreal y, int side) {
        return side == Left ? QPointF(-y, x) : side == Right ? QPointF(y, x) : QPointF(x, y);
    }
    // Miniatura final: la ventana entera cabe en el icono, con sus proporciones
    static QRectF tile(const QRectF &from, const QPointF &target, qreal icon) {
        const qreal k = icon / qMax<qreal>(1, qMax(from.width(), from.height()));
        const qreal w = from.width() * k, h = from.height() * k;
        return QRectF(target.x() - w / 2, target.y() - h / 2, w, h);
    }
    GenieShape(const QRectF &from, const QPointF &target, qreal icon, qreal p, int side = Down) {
        const QRectF a = toDown(from, side), b = toDown(tile(from, target, icon), side);
        x0 = a.x(); y0 = a.y(); w = a.width(); h = a.height();
        fx = b.x(); fy = b.y(); fw = b.width(); fh = b.height();
        bend = ss(p / 0.40);
        const qreal eb = ss(p / 0.52), et = ss((p - 0.24) / 0.76);
        bottom = y0 + h + (fy + fh - y0 - h) * eb;
        top = y0 + (fy - y0) * et;
    }
    // Bordes izquierdo y derecho a la altura y
    void sides(qreal y, qreal &l, qreal &r) const {
        const qreal s = bend * ss((y - y0) / qMax<qreal>(1, fy - y0));
        l = x0 + (fx - x0) * s;
        r = x0 + w + (fx + fw - x0 - w) * s;
    }
};
