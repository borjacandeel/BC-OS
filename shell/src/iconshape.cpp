#include "iconshape.h"
#include <QPainter>
#include <QPainterPath>
#include <algorithm>
#include <cmath>
#include <vector>

namespace {
// La silueta del tema: superelipse que ocupa 448 de 512 (márgenes de 32), medida en los propios iconos
QPainterPath silhouette(const QRectF &r) {
    QPainterPath p;
    constexpr double n = 2.0 / 4.8;
    for (int i = 0; i <= 256; ++i) {
        const double a = i * 2 * M_PI / 256, c = std::cos(a), s = std::sin(a);
        const QPointF q(r.center().x() + std::copysign(std::pow(std::abs(c), n), c) * r.width() / 2,
                        r.center().y() + std::copysign(std::pow(std::abs(s), n), s) * r.height() / 2);
        i ? p.lineTo(q) : p.moveTo(q);
    }
    return p;
}
struct Shape { QRect box; double fill = 0, light = 0; bool own = false; };
Shape study(const QImage &im) {
    Shape s;
    int x0 = im.width(), y0 = im.height(), x1 = -1, y1 = -1;
    qint64 solid = 0; double lum = 0;
    for (int y = 0; y < im.height(); ++y) {
        const QRgb *l = reinterpret_cast<const QRgb *>(im.constScanLine(y));
        for (int x = 0; x < im.width(); ++x) if (qAlpha(l[x]) > 110) {
            x0 = std::min(x0, x); x1 = std::max(x1, x); y0 = std::min(y0, y); y1 = std::max(y1, y);
            const QRgb c = qUnpremultiply(l[x]);
            ++solid; lum += (0.299 * qRed(c) + 0.587 * qGreen(c) + 0.114 * qBlue(c)) / 255;
        }
    }
    if (x1 < 0) return s;
    s.box = QRect(QPoint(x0, y0), QPoint(x1, y1));
    s.fill = double(solid) / (double(s.box.width()) * s.box.height());
    s.light = lum / solid;
    const double ratio = double(s.box.width()) / s.box.height();
    s.own = s.fill > 0.9 && ratio > 0.94 && ratio < 1.065;       // un cuadrado o un cuadrado redondeado
    return s;
}
}

// Dibuja el recorte «box» en «at». Al reducir, promediando todos los píxeles: QPainter solo mira los cuatro vecinos y un
// icono de 512 px bajaba a 50 con dientes de sierra
static void place(QPainter &p, const QRectF &at, const QImage &src, const QRect &box) {
    const QSize to(std::max(1, int(std::ceil(at.width()))), std::max(1, int(std::ceil(at.height()))));
    if (box.width() > to.width() * 1.1) {
        const QImage small = src.copy(box).scaled(to, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        p.drawImage(at, small, small.rect());
    } else p.drawImage(at, src, box);
}

QImage IconShape::plate(const QImage &icon, int side) {
    const QImage src = icon.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const Shape s = study(src);
    if (s.box.isEmpty() || side < 8) return icon;
    QImage out(side, side, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    const QRectF body(side / 16.0, side / 16.0, side * 0.875, side * 0.875);
    const QPainterPath path = silhouette(body);
    QPainter p(&out);
    p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    QLinearGradient g(body.topLeft(), body.bottomLeft());
    const bool dark = s.light > 0.86;                            // dibujos casi blancos: sobre placa oscura, que si no no se ven
    g.setColorAt(0, dark ? QColor(74, 74, 80) : QColor(255, 255, 255));
    g.setColorAt(1, dark ? QColor(38, 38, 42) : QColor(226, 227, 232));
    if (s.own) {
        // Trae su placa: un punto más grande que la nuestra para que sus esquinas queden fuera, y recortada
        QImage lay(side, side, QImage::Format_ARGB32_Premultiplied);
        lay.fill(Qt::transparent);
        QPainter q(&lay);
        q.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        q.fillPath(path, src.pixelColor(s.box.center().x(), s.box.top() + s.box.height() / 12));
        const double grow = side * 0.013;
        place(q, body.adjusted(-grow, -grow, grow, grow), src, s.box);
        q.setCompositionMode(QPainter::CompositionMode_DestinationIn);
        QImage mask(side, side, QImage::Format_ARGB32_Premultiplied);
        mask.fill(Qt::transparent);
        { QPainter m(&mask); m.setRenderHint(QPainter::Antialiasing); m.fillPath(path, Qt::black); }
        q.drawImage(0, 0, mask);
        q.end();
        p.drawImage(0, 0, lay);
    } else {
        p.fillPath(path, g);
        QSizeF fit = QSizeF(s.box.size()).scaled(body.size() * 0.74, Qt::KeepAspectRatio);
        // Dibujos que solo existen en pequeño (48 px o menos): casi a su tamaño, sin estirarlos hasta que se vean borrosos
        const double most = std::max(1.2, body.width() * 0.42 / std::max(s.box.width(), s.box.height()));
        if (fit.width() > s.box.width() * most) fit = QSizeF(s.box.size()) * most;
        QRectF at(QPointF(0, 0), fit);
        at.moveCenter(body.center());
        place(p, at, src, s.box);
    }
    // Filo de luz, como el de los iconos del tema
    QLinearGradient rim(body.topLeft(), body.bottomLeft());
    rim.setColorAt(0, QColor(255, 255, 255, 110)); rim.setColorAt(0.35, QColor(255, 255, 255, 20)); rim.setColorAt(1, QColor(255, 255, 255, 36));
    p.setPen(QPen(QBrush(rim), std::max(1.0, side / 170.0)));
    p.drawPath(silhouette(body.adjusted(0.5, 0.5, -0.5, -0.5)));
    return out;
}

QImage IconShape::tint(const QImage &icon, const QColor &color) {
    QImage im = icon.convertToFormat(QImage::Format_ARGB32);
    const Shape s = study(im.convertToFormat(QImage::Format_ARGB32_Premultiplied));
    if (s.box.isEmpty()) return icon;
    // Color del fondo por alturas (los fondos van en degradado): el del borde izquierdo o el derecho, el que menos cambie
    const int inset = std::max(1, s.box.width() / 14), h = s.box.height();
    std::vector<QRgb> rows;
    double best = 1e18;
    for (const bool left : {true, false}) {
        std::vector<QRgb> r(h, 0);
        QRgb last = 0; double change = 0;
        for (int y = 0; y < h; ++y) {
            const QRgb *l = reinterpret_cast<const QRgb *>(im.constScanLine(s.box.top() + y));
            int a = left ? s.box.left() : s.box.right();
            const int step = left ? 1 : -1, end = s.box.center().x();
            while (a != end && qAlpha(l[a]) < 200) a += step;
            if (std::abs(end - a) > 2 * inset) {
                const QRgb u = l[a + step * inset];
                if (last) change += std::abs(qRed(u) - qRed(last)) + std::abs(qGreen(u) - qGreen(last)) + std::abs(qBlue(u) - qBlue(last));
                last = u;
            }
            r[y] = last;
        }
        for (int y = h - 1; y >= 0; --y) { if (r[y]) last = r[y]; else r[y] = last; }
        if (change < best) { best = change; rows = r; }
    }
    auto far = [](QRgb p, QRgb q) {
        const double r = qRed(p) - qRed(q), g = qGreen(p) - qGreen(q), b = qBlue(p) - qBlue(q);
        return std::sqrt(0.30 * r * r + 0.55 * g * g + 0.15 * b * b) / 255;
    };
    // La separación de referencia: el 98 % más separado llega al color pleno, sea el icono suave o contrastado
    std::vector<double> d;
    d.reserve(size_t(s.box.width()) * h / 4);
    for (int y = 0; y < h; y += 2) {
        const QRgb *l = reinterpret_cast<const QRgb *>(im.constScanLine(s.box.top() + y));
        for (int x = s.box.left(); x <= s.box.right(); x += 2) if (qAlpha(l[x]) > 200) d.push_back(far(l[x], rows[y]));
    }
    if (d.empty()) return icon;
    std::nth_element(d.begin(), d.begin() + d.size() * 97 / 100, d.end());
    const double top = std::max(0.22, d[d.size() * 97 / 100]);
    const QColor hi = QColor::fromHslF(std::max(0.f, color.hslHueF()), std::min(1.f, color.hslSaturationF()), std::clamp(color.lightnessF() * 1.12f, 0.58f, 0.74f));
    for (int y = 0; y < im.height(); ++y) {
        QRgb *l = reinterpret_cast<QRgb *>(im.scanLine(y));
        const int k = std::clamp(y - s.box.top(), 0, h - 1);
        const double f = double(k) / h, base = 46 - 22 * f;       // placa: de gris muy oscuro a casi negro
        for (int x = 0; x < im.width(); ++x) {
            if (!qAlpha(l[x])) continue;
            double v = std::clamp((far(l[x], rows[k]) / top - 0.10) / 0.80, 0.0, 1.0);
            v = v * v * (3 - 2 * v);
            if (s.own) {                                          // el filo de luz de la placa no se colorea
                const double ex = std::abs(2.0 * (x - s.box.left()) / s.box.width() - 1), ey = std::abs(2.0 * (y - s.box.top()) / h - 1);
                v *= std::clamp((0.88 - std::pow(ex, 4.8) - std::pow(ey, 4.8)) / 0.14, 0.0, 1.0);
            }
            l[x] = qRgba(int(base + (hi.red() - base) * v), int(base + (hi.green() - base) * v), int(base + 3 + (hi.blue() - base - 3) * v), qAlpha(l[x]));
        }
    }
    return im;
}

QImage IconShape::edge(const QImage &icon) {
    const QImage im = icon.convertToFormat(QImage::Format_ARGB32);
    QImage out = im;
    auto alpha = [&](int x, int y) { return im.valid(x, y) ? qAlpha(im.pixel(x, y)) : 0; };
    for (int y = 0; y < im.height(); ++y) {
        QRgb *l = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < im.width(); ++x) {
            const QRgb c = l[x]; const int a = qAlpha(c);
            if (a < 90) continue;
            // Cuánto es borde (algún vecino mucho más transparente) y cuánto se acerca a blanco: los de color se quedan igual
            const double rim = qBound(0.0, (a - qMin(qMin(alpha(x - 1, y), alpha(x + 1, y)), qMin(alpha(x, y - 1), alpha(x, y + 1)))) / 150.0, 1.0);
            const double white = qBound(0.0, (qMin(qRed(c), qMin(qGreen(c), qBlue(c))) - 170) / 50.0, 1.0);
            const double k = 1 - 0.30 * rim * white;
            l[x] = qRgba(qRound(qRed(c) * k), qRound(qGreen(c) * k), qRound(qBlue(c) * k), a);
        }
    }
    return out;
}
