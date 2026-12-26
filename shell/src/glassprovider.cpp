#include <QVector>
#include <QPainterPath>
#include <cmath>
#include "glassprovider.h"
#include "renderengine.h"
#include <cmath>
#include <QFile>
#include <QFileInfo>
#include <QPainter>
#include <QPainterPath>
#include <QStandardPaths>
#include <QCryptographicHash>
#include <QDir>
#include <QImageReader>
#include <QtMath>

GlassProvider::GlassProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}

QString GlassProvider::wallpaperPath() {
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/wallpaper");
    if (f.open(QIODevice::ReadOnly)) {
        const QString p = QString::fromUtf8(f.readLine()).trimmed();
        if (!p.isEmpty() && QFileInfo(p).isFile()) return p;
    }
    for (const QString &p : {QStringLiteral("/usr/share/bc/wallpapers/liquid-abismo.jpg")})
        if (QFileInfo(p).isFile()) return p;
    return QStringLiteral(":/BCShell/assets/wallpaper-default.png");
}

// Reducción a mitades sucesivas (cada paso promedia 2×2: elimina el tramado y el ruido): el resultado pequeño es todo
// lo que hace falta guardar del desenfoque (unos pocos KB), la ampliación suave se rehace al cargar.
QImage GlassProvider::blurSmall(const QImage &src, int r) {
    if (src.isNull()) return src;
    const int target = qMax(8, src.height() / qMax(2, r / 2));
    QImage small = src.convertToFormat(QImage::Format_RGB32);
    while (small.height() / 2 >= target) small = small.scaled(small.width() / 2, small.height() / 2, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    return small;
}

// Ampliación de 2 en 2 (cada paso bilineal suaviza el anterior): sin los bloques que dejaba ampliar ×8 de golpe
QImage GlassProvider::blurUp(const QImage &small, const QSize &full) {
    if (small.isNull()) return small;
    QImage up = small;
    while (up.width() * 2 < full.width()) up = up.scaled(up.width() * 2, up.height() * 2, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    return up.scaled(full, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_ARGB32_Premultiplied);
}

QImage GlassProvider::blurred(const QImage &src, int r) { return blurUp(blurSmall(src, r), src.size()); }

// Decodifica el fondo YA al tamaño de la pantalla (QImageReader escala al decodificar: un JPEG de 6K no se carga
// entero) y lo recorta como sway «fill».
QImage GlassProvider::loadCover(const QString &path, int sw, int sh) {
    QImageReader rd(path);
    rd.setAutoTransform(true);
    const QSize s = rd.size();
    if (s.isValid() && s.width() > 0 && s.height() > 0) {
        const qreal k = qMax(qreal(sw) / s.width(), qreal(sh) / s.height());
        if (k < 1) rd.setScaledSize(QSize(qCeil(s.width() * k), qCeil(s.height() * k)));
    }
    QImage src = rd.read();
    if (src.isNull()) return src;
    src = src.scaled(sw, sh, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    return src.copy((src.width() - sw) / 2, (src.height() - sh) / 2, sw, sh);
}

// Caché en disco del desenfoque (~/.cache/bc/glass/): la clave incluye ruta, fecha del fondo, pantalla y radio
QString GlassProvider::diskCachePath(const QString &key) {
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/bc/glass");
    return dir + QLatin1Char('/') + QString::fromLatin1(QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Sha1).toHex()) + QStringLiteral(".png");
}

QImage GlassProvider::blurredBackground(const QString &path, int sw, int sh, int radius) {
    const QString key = path + QLatin1Char('|') + QString::number(QFileInfo(path).lastModified().toSecsSinceEpoch())
                        + QStringLiteral("|%1x%2|r%3").arg(sw).arg(sh).arg(radius);
    const QString disk = diskCachePath(key);
    QImage small(disk);
    if (small.isNull()) {
        QImage src = loadCover(path, sw, sh);
        if (src.isNull()) src = loadCover(QStringLiteral(":/BCShell/assets/wallpaper-default.png"), sw, sh);
        small = blurSmall(src, radius);
        if (!small.isNull() && QDir().mkpath(QFileInfo(disk).absolutePath())) {
            const QString tmp = disk + QStringLiteral(".tmp");
            if (small.save(tmp, "PNG")) { QFile::remove(disk); QFile::rename(tmp, disk); }
        }
    }
    return blurUp(small, QSize(sw, sh));
}

QImage GlassProvider::requestImage(const QString &id, QSize *size, const QSize &) {
    QStringList p = id.section('?', 0, 0).split('_');
    // «1.5x_…»: escala de la pantalla. Esquinas, filo y sombra se dibujan en píxeles reales (a tamaño lógico se veían
    // blandos en Retina y con escalas de 125 y 150 %, y además Qt los estiraba en cada fotograma)
    double sc = 1;
    if (p.value(0).endsWith('x')) sc = qBound(1.0, p.takeFirst().chopped(1).toDouble(), 4.0);
    if (p.value(0) == "filo" && p.size() >= 7) {      // solo el filo, para el desenfoque del compositor: filo_ancho_alto_radio_borde_interior_grosor
        QImage im(qBound(1, qRound(p[1].toInt() * sc), 8192), qBound(1, qRound(p[2].toInt() * sc), 8192), QImage::Format_ARGB32_Premultiplied);
        im.fill(Qt::transparent);
        rimLight(im, qRound(p[3].toInt() * sc), QColor::fromRgba(p[4].toUInt(nullptr, 16)), QColor::fromRgba(p[5].toUInt(nullptr, 16)), qBound(1, p[6].toInt(), 4), p.value(7) == "L", qMax(1, qRound(sc)));
        if (size) *size = im.size();
        return im;
    }
    if (p.size() < 7) return {};
    const int w = qMax(1, p[2].toInt()), h = qMax(1, p[3].toInt());
    const int r = p[4].toInt(), sw = qMax(1, p[5].toInt()), sh = qMax(1, p[6].toInt());
    // Superficie que entra desde fuera de la pantalla (avisos): se usa la franja más cercana, nunca un cristal vacío
    // (se veían los iconos del escritorio a través del aviso)
    const int x = qBound(1 - w, p[0].toInt(), sw - 1), y = qBound(1 - h, p[1].toInt(), sh - 1);
    const QString path = wallpaperPath();
    // Radio del desenfoque según el nivel de BC Adaptive Renderer (px a 1080p: ultra 32 … mínimo 18)
    // Barras laterales («L») y paneles con texto («P»): desenfoque ×6, solo queda una mancha de color; con el normal se
    // adivinaba el logo del fondo entre las filas
    const bool soft = p.value(8) == "L" || p.value(8) == "P";
    const int radius = qMax(10, RenderEngine::blurPxAtomic() * sh / 1080) * (soft ? 6 : 1);
    const QString key = path + QString::number(QFileInfo(path).lastModified().toSecsSinceEpoch()) + QString("@%1x%2r%3").arg(sw).arg(sh).arg(radius);
    QImage blur;
    {
        QMutexLocker l(&m_lock);
        if (!m_blur.contains(key)) {
            if (m_blur.size() >= 4) m_blur.clear();
            m_blur.insert(key, blurredBackground(path, sw, sh, radius));
        }
        blur = m_blur.value(key);
    }
    // Barra lateral que solo cambia de alto (se arrastra el borde de la ventana): el tratamiento de brillo se hace una vez
    // para toda la columna de pantalla y cada paso solo copia su trozo
    const bool sat = p.value(9) == "M" || !RenderEngine::lensAtomic();
    bool treated = false; int bx = 0;
    if (p.value(8) == "L" && p.size() == 18 && sat && blur.format() != QImage::Format_Invalid) {
        const bool dark = QColor::fromRgba(QRgb(p[10].toUInt(nullptr, 16))).lightnessF() < 0.5;
        const QString ck = key + QString("|%1|%2|%3").arg(x).arg(w).arg(dark);
        QMutexLocker l(&m_lock);
        if (ck == m_columnKey) {                       // segunda petición seguida en el mismo sitio: merece la pena
            const int x0 = qMax(0, x);
            if (m_column.isNull()) { m_column = blur.copy(x0, 0, qMin(sw, x + w) - x0, blur.height()).convertToFormat(QImage::Format_RGB32); legible(m_column, dark, true); }
            blur = m_column; bx = x0; treated = true;
        } else { m_columnKey = ck; m_column = {}; }
    }
    // «full»: el fondo desenfocado entero; Glass lo desplaza mientras la ventana se mueve (sin recortar en cada fotograma)
    QImage out(w, h, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    QPainter pa(&out);
    pa.setRenderHint(QPainter::Antialiasing);
    // (sin setClipPath: QPainter no suaviza los bordes de un recorte; la forma se aplica al final con una máscara
    // dibujada con antialias, así las esquinas redondeadas no se ven pixeladas)
    // Si la superficie se sale de la pantalla (ventana más baja que el borde, barra lateral larga…), se prolonga
    // el borde del fondo desenfocado en vez de dejar un hueco transparente con un corte visible.
    const QRect src(x, y, w, h), ok = src & blur.rect().translated(bx, 0);
    if (!ok.isEmpty()) {
        const int ox = ok.left() - x, oy = ok.top() - y;
        pa.drawImage(QPoint(ox, oy), blur, ok.translated(-bx, 0));
        if (ok.bottom() < src.bottom())
            pa.drawImage(QRect(ox, ok.bottom() + 1 - y, ok.width(), src.bottom() - ok.bottom()), blur, QRect(ok.left() - bx, ok.bottom(), ok.width(), 1));
        if (ok.top() > src.top())
            pa.drawImage(QRect(ox, 0, ok.width(), oy), blur, QRect(ok.left() - bx, ok.top(), ok.width(), 1));
        if (ok.right() < src.right())
            pa.drawImage(QRect(ok.right() + 1 - x, 0, src.right() - ok.right(), h), out.copy(ok.right() - x, 0, 1, h), QRect(0, 0, 1, h));
        if (ok.left() > src.left())
            pa.drawImage(QRect(0, 0, ox, h), out.copy(ox, 0, 1, h), QRect(0, 0, 1, h));
    }
    pa.end();
    // «M»: ventana en movimiento, recorte rápido sin lente; sin lente tampoco en los niveles Eficiente y Mínimo
    if (p.value(9) != "M" && RenderEngine::lensAtomic()) refract(out, r, p.value(8) == "L");   // «M»: ventana en movimiento, recorte rápido sin lente
    // Material completo en la propia imagen (tinte, reflejo, bordes y sombra): el renderizador por software mezcla UNA
    // capa por fotograma en lugar de siete. Los datos van tras el recorte:
    //   …_<tinte aarrggbb>_<reflejo ‰>_<sombreado ‰>_<borde>_<borde interior>_<grosor>_<sombra aarrggbb>_<capas de sombra>
    const bool mat = p.size() >= 18;
    const bool left = p.value(8) == "L";
    const int W = mat ? qMax(1, qRound(w * sc)) : w, H = mat ? qMax(1, qRound(h * sc)) : h;
    const double R = mat ? r * sc : r;
    auto col = [&](int i) { return QColor::fromRgba(QRgb(p.value(i).toUInt(nullptr, 16))); };
    if (mat) {
        // (el fondo de Mission Control lleva su propio oscurecido)
        if (p.value(18).isEmpty() && !treated) legible(out, col(10).lightnessF() < 0.5, sat);
        if (sc > 1) out = out.scaled(W, H, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);   // el desenfoque es suave: ampliarlo no se nota
        QPainter mp(&out);
        mp.fillRect(out.rect(), col(10));
        const double spec = qBound(0, p[11].toInt(), 1000) / 1000.0, shade = qBound(0, p[12].toInt(), 1000) / 1000.0;
        if (shade > 0) {   // campo de búsqueda de macOS 27: casi negro arriba, claro abajo
            QLinearGradient g(0, 0, 0, H);
            g.setColorAt(0, QColor::fromRgbF(0, 0, 0, shade)); g.setColorAt(1, QColor::fromRgbF(0, 0, 0, 0));
            mp.fillRect(out.rect(), g);
        }
        if (spec > 0) {
            QLinearGradient g(0, 0, 0, H);
            g.setColorAt(0, QColor::fromRgbF(1, 1, 1, spec)); g.setColorAt(0.35, QColor::fromRgbF(1, 1, 1, 0));
            g.setColorAt(1, QColor::fromRgbF(1, 1, 1, spec * 0.35));
            mp.fillRect(out.rect(), g);
        }
        if (p.value(18) == "V") {   // fondo de Mission Control: oscurecido y con viñeta, todo en la misma imagen (antes, seis capas de pantalla completa)
            mp.fillRect(out.rect(), QColor(0, 0, 0, 64));
            auto fade = [&](const QRect &r, QPointF from, QPointF to, double a) {
                QLinearGradient g(from, to);
                g.setColorAt(0, QColor::fromRgbF(0, 0, 0, a * 0.55)); g.setColorAt(1, QColor(0, 0, 0, 0));
                mp.fillRect(r, g);
            };
            const int th = int(H * 0.32), bh = int(H * 0.28), sw2 = int(W * 0.2);
            fade(QRect(0, 0, W, th), {0, 0}, {0, double(th)}, 0.55);
            fade(QRect(0, H - bh, W, bh), {0, double(H)}, {0, double(H - bh)}, 0.45);
            fade(QRect(0, 0, sw2, H), {0, 0}, {double(sw2), 0}, 0.4);
            fade(QRect(W - sw2, 0, sw2, H), {double(W), 0}, {double(W - sw2), 0}, 0.4);
        }
    }
    // Rectángulo entero (fondo de Mission Control): sin transparencia, Qt lo copia en vez de mezclarlo y no redibuja lo de debajo
    if (r == 0 && p.value(15) == "0" && p.value(17) == "0" && !ok.isEmpty()) {
        if (size) *size = out.size();
        return std::move(out).convertToFormat(QImage::Format_RGB32);
    }
    {
        QPainterPath clip;
        if (left) {
            // Solo las esquinas izquierdas redondeadas (barras laterales pegadas al borde izquierdo de la ventana)
            clip.addRoundedRect(QRectF(0, 0, W + R, H), R, R);
            clip = clip.intersected([&] { QPainterPath q; q.addRect(0, 0, W, H); return q; }());
        } else clip.addRoundedRect(QRectF(0, 0, W, H), R, R);
        QImage mask(W, H, QImage::Format_ARGB32_Premultiplied);
        mask.fill(Qt::transparent);
        QPainter mp(&mask);
        mp.setRenderHint(QPainter::Antialiasing);
        mp.fillPath(clip, Qt::white);
        mp.end();
        QPainter ap(&out);
        ap.setCompositionMode(QPainter::CompositionMode_DestinationIn);
        ap.drawImage(0, 0, mask);
    }
    if (mat) {
        const int bw = qBound(0, p[15].toInt(), 4), sl = qBound(0, p[17].toInt(), 2);
        if (bw > 0) rimLight(out, qRound(R), col(13), col(14), bw, left, qMax(1, qRound(sc)));
        if (sl > 0 && !left) {   // sombra solo por fuera (debajo del cristal no se ve): margen de 7 a los lados y 14 abajo
            QImage big(qRound((w + 2 * ShadowSide) * sc), qRound((h + ShadowBottom) * sc), QImage::Format_ARGB32_Premultiplied);
            big.fill(Qt::transparent);
            QPainter mp(&big);
            mp.setRenderHint(QPainter::Antialiasing);
            mp.setPen(Qt::NoPen);
            mp.scale(sc, sc);
            // Capas cada vez más anchas y tenues: la sombra se apaga poco a poco (con dos se veía una franja de canto marcado).
            // Solo se pinta alrededor, no debajo del cristal
            const int in = qCeil(r * 0.3) + 1;
            if (w > 2 * in && h > 2 * in) mp.setClipRegion(QRegion(0, 0, w + 2 * ShadowSide, h + ShadowBottom) - QRegion(ShadowSide + in, in, w - 2 * in, h - 2 * in));
            const int n = sl > 1 ? 7 : 3;
            for (int i = 1; i <= n; ++i) {
                QColor c = col(16); c.setAlphaF(c.alphaF() * 0.47 * 2 * (n - i + 1) / (n * (n + 1)));
                mp.setBrush(c);
                const double side = i, top = 3 - i / 7.0, bottom = 2 * i;
                const QRectF q(ShadowSide - side, top, w + 2 * side, h - top + bottom);
                const double rr = qMin(r + side, qMin(q.width(), q.height()) / 2);
                mp.drawRoundedRect(q, rr, rr);
            }
            mp.setClipping(false);
            // El cristal tiene el interior opaco: sustituye a la sombra donde está
            mp.resetTransform();
            mp.drawImage(qRound(ShadowSide * sc), 0, out);
            mp.end();
            out = big;
        }
    }
    if (size) *size = out.size();
    return out;
}

void GlassProvider::legible(QImage &img, bool dark, bool saturate) {
    // Curva de brillo: igual hasta «k»; desde ahí se acerca a «top» sin llegar nunca. En claro, la misma del revés.
    const double k = dark ? 0.16 : 0.12, top = dark ? 0.34 : 0.26;
    // ratio[l]: por cuánto se multiplica un píxel de brillo «l» (en 1/65536). Con la tabla no hay divisiones por píxel: esto
    // se rehace en cada paso al cambiar el tamaño de una ventana con barra lateral
    int ratio[256];
    for (int i = 0; i < 256; ++i) {
        const double y = i / 255.0;
        const int t = int(255 * (y <= k ? y : k + (top - k) * (1 - std::exp(-(y - k) / (top - k)))) + 0.5);
        ratio[i] = i > 0 && t < i ? ((t << 16) + i - 1) / i : 1 << 16;
    }
    const int sat = saturate ? 358 : 256;      // 140 %, como la lente (en los niveles que no la llevan)
    for (int y = 0; y < img.height(); ++y) {
        QRgb *row = reinterpret_cast<QRgb *>(img.scanLine(y));
        for (int x = 0; x < img.width(); ++x) {
            const QRgb o = row[x];
            if (qAlpha(o) != 255) continue;           // el fondo desenfocado es opaco
            int r = qRed(o), g = qGreen(o), b = qBlue(o);
            const int l = (54 * r + 183 * g + 19 * b) >> 8;
            r = qBound(0, l + (r - l) * sat / 256, 255); g = qBound(0, l + (g - l) * sat / 256, 255); b = qBound(0, l + (b - l) * sat / 256, 255);
            const int f = ratio[dark ? l : 255 - l];
            if (dark) { r = r * f >> 16; g = g * f >> 16; b = b * f >> 16; }
            else { r = 255 - ((255 - r) * f >> 16); g = 255 - ((255 - g) * f >> 16); b = 255 - ((255 - b) * f >> 16); }
            row[x] = qRgb(r, g, b);
        }
    }
}

void GlassProvider::rimLight(QImage &img, int radius, const QColor &rim, const QColor &low, int width, bool leftOnly, int u) {
    // «u»: píxeles reales por punto (2 en Retina). La luz llega de arriba a la izquierda: el filo brilla ahí y, por reflexión, en la esquina opuesta; a los lados, casi nada
    const int h = img.height(), w = img.width() + (leftOnly ? radius : 0);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing);
    p.setBrush(Qt::NoBrush);
    auto ring = [&](const QColor &c, double in, double wd, double hi, double mid, double back) {
        if (c.alpha() == 0) return;
        auto a = [&](double f) { QColor q = c; q.setAlphaF(qMin(1.0, c.alphaF() * f)); return q; };
        // A 45° de verdad también en formas alargadas (Dock): el degradado recorre el lado corto y se estira por las puntas
        const double e = qMin(w, h) * 0.9;
        QBrush b = a(mid);
        if (hi != mid) {
            QLinearGradient g(QPointF(0, 0), QPointF(w, h));
            const double f = qBound(0.04, e / std::hypot(w, h) * 0.75, 0.48);
            g.setColorAt(0, a(hi)); g.setColorAt(f, a(mid)); g.setColorAt(1 - f, a(mid)); g.setColorAt(1, a(back));
            b = g;
        }
        const double k = in + wd / 2, rr = qMax(0.0, qMin<double>(radius, qMin(w, h) / 2.0) - k);
        p.setPen(QPen(b, wd));
        p.drawRoundedRect(QRectF(k, k, w - 2 * k, h - 2 * k), rr, rr);
    };
    const bool plain = width > 1;                       // «Aumentar contraste»: borde uniforme
    ring(rim, 0, width * u, plain ? 1 : 3.4, 1, plain ? 1 : 2.4);
    ring(low, u, u, plain ? 1 : 2.4, 1, plain ? 1 : 1.6);
}

// Liquid Glass: cerca del borde el cristal actúa como una lente (curva el fondo hacia dentro, con una leve
// separación de colores) y la luz cae desde arriba a la izquierda (borde brillante en esa cara, más oscuro en la
// opuesta). Solo se recalcula una franja junto al borde, así que es barato también sin GPU.
void GlassProvider::refract(QImage &img, int radius, bool leftOnly) {
    // Liquid Glass portado de liquid-glass-react (rdev, MIT), modo «shader», a C++ sin GPU:
    //  1) mapa de desplazamiento: SDF de rectángulo redondeado en coordenadas normalizadas → el fondo se curva hacia el
    //     centro cerca de los bordes (lente);
    //  2) aberración cromática: el desplazamiento se aplica con escala distinta a R, G y B (70, 63, 56 px);
    //  3) saturación del fondo al 140 %;
    //  4) brillo especular en el filo: anillo de 1,5 px con degradado a 135° (pantalla + superposición).
    const int w = img.width(), h = img.height();
    if (w < 8 || h < 8) return;
    const QImage src = img.copy();
    const int rw = leftOnly ? w + qMax(radius, 1) : w;   // barras laterales: el borde derecho no es filo
    auto smoothStep = [](qreal a, qreal b, qreal t) { t = qBound<qreal>(0, (t - a) / (b - a), 1); return t * t * (3 - 2 * t); };
    auto rrSdf = [](qreal x, qreal y, qreal ww, qreal hh, qreal r) {
        const qreal qx = qAbs(x) - ww + r, qy = qAbs(y) - hh + r;
        return qMin<qreal>(qMax(qx, qy), 0) + std::hypot(qMax<qreal>(qx, 0), qMax<qreal>(qy, 0)) - r;
    };
    // Lente SOLO en el filo, como Liquid Glass de macOS: el interior del cristal coincide exactamente con lo que hay
    // detrás (antes todo el interior se desplazaba y el fondo no casaba con el de fuera). En una franja junto al borde
    // (proporcional al radio) el fondo se curva hacia dentro, más cuanto más cerca del filo.
    const qreal rr0 = qMin<qreal>(radius, qMin(rw, h) / 2.0);
    const qreal band = qBound<qreal>(4, rr0 * 0.5, 12);
    auto sdf = [&](qreal x, qreal y) { return rrSdf(x - rw / 2.0, y - h / 2.0, rw / 2.0, h / 2.0, rr0); };
    QVector<float> mx(w * h, 0.f), my(w * h, 0.f);
    for (int y = 0; y < h; ++y) for (int x = 0; x < w; ++x) {
        const qreal cx = x + 0.5, cy = y + 0.5;
        const qreal d = -sdf(cx, cy);                    // distancia al filo hacia dentro
        if (d <= 0 || d >= band) continue;
        qreal nx = sdf(cx + 1, cy) - sdf(cx - 1, cy), ny = sdf(cx, cy + 1) - sdf(cx, cy - 1);
        const qreal nl = std::hypot(nx, ny); if (nl < 1e-6) continue;
        nx /= nl; ny /= nl;                                 // normal hacia fuera
        const qreal t = 1 - d / band;
        const qreal m = band * 0.5 * t * t;               // se toma el fondo de más adentro: el filo «aumenta»
        mx[y * w + x] = float(-nx * m); my[y * w + x] = float(-ny * m);
    }
    const qreal kR = 1.0, kG = 0.92, kB = 0.84;            // leve separación de colores en el filo
    auto px = [&](qreal x, qreal y) -> QRgb {
        const int ix = qBound(0, int(x), w - 1), iy = qBound(0, int(y), h - 1);
        return reinterpret_cast<const QRgb *>(src.constScanLine(iy))[ix];
    };
    for (int y = 0; y < h; ++y) {
        QRgb *row = reinterpret_cast<QRgb *>(img.scanLine(y));
        for (int x = 0; x < w; ++x) {
            const QRgb o = row[x];
            const int a = qAlpha(o);
            if (a == 0) continue;
            const qreal ddx = mx[y * w + x], ddy = my[y * w + x];
            int r = qRed(px(x + ddx * kR, y + ddy * kR)), g = qGreen(px(x + ddx * kG, y + ddy * kG)), b = qBlue(px(x + ddx * kB, y + ddy * kB));
            // Saturación 140 % (matriz de luminancia de feColorMatrix «saturate»)
            const qreal l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
            r = qBound(0, int(l + (r - l) * 1.4), 255); g = qBound(0, int(l + (g - l) * 1.4), 255); b = qBound(0, int(l + (b - l) * 1.4), 255);
            row[x] = qRgba(r * a / 255, g * a / 255, b * a / 255, a);
        }
    }
    // Brillo especular del filo (anillo de 1,5 px, degradado a 135°): transparente → 0,32 al 33 % → 0,6 al 66 % → transparente
    QPainter pa(&img);
    pa.setRenderHint(QPainter::Antialiasing);
    const qreal rr = qMin<qreal>(radius, qMin(rw, h) / 2.0);
    QPainterPath ring;
    ring.addRoundedRect(QRectF(0.75, 0.75, rw - 1.5, h - 1.5), qMax<qreal>(0, rr - 0.75), qMax<qreal>(0, rr - 0.75));
    QLinearGradient gr(QPointF(0, 0), QPointF(rw, h));   // 135°: de arriba a la izquierda a abajo a la derecha
    gr.setColorAt(0.0, QColor(255, 255, 255, 0));
    gr.setColorAt(0.33, QColor(255, 255, 255, int(255 * 0.12)));
    gr.setColorAt(0.66, QColor(255, 255, 255, int(255 * 0.22)));
    gr.setColorAt(1.0, QColor(255, 255, 255, 0));
    pa.setCompositionMode(QPainter::CompositionMode_Screen);
    pa.setPen(QPen(QBrush(gr), 1.5));
    pa.setBrush(Qt::NoBrush);
    if (leftOnly) pa.setClipRect(0, 0, w, h);
    pa.drawPath(ring);
    // Brillo interior suave arriba (inset 0 1px 3px blanco 0,25)
    QLinearGradient top(QPointF(0, 0), QPointF(0, qMin<qreal>(8, h / 3.0)));
    top.setColorAt(0, QColor(255, 255, 255, 22)); top.setColorAt(1, QColor(255, 255, 255, 0));
    pa.setPen(Qt::NoPen);
    pa.setBrush(top);
    QPainterPath inner; inner.addRoundedRect(QRectF(0, 0, rw, h), rr, rr);
    pa.drawPath(inner);
}

// «radio@ancho»: radio para ese ancho de diseño, llevado al tamaño pedido (Qt ya multiplica sourceSize por la escala de la pantalla)
static double scaledRadius(const QString &t, int width) {
    const int at = t.indexOf('@');
    if (at < 0) return t.toDouble();
    const double design = t.mid(at + 1).toDouble();
    return design > 0 ? t.left(at).toDouble() * width / design : t.left(at).toDouble();
}
QImage RoundProvider::requestImage(const QString &id, QSize *size, const QSize &requested) {
    if (id.startsWith("degradado/")) {   // degradado/<radio>/<color>/<color>/<v|h>
        const QStringList a = id.split('/');
        const QSize want = requested.width() > 0 && requested.height() > 0 ? requested : QSize(64, 64);
        if (a.size() < 5 || want.width() > 4096 || want.height() > 4096) return {};
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QLinearGradient g(0, 0, a[4] == "h" ? want.width() : 0, a[4] == "h" ? 0 : want.height());
        g.setColorAt(0, QColor('#' + a[2])); g.setColorAt(1, QColor('#' + a[3]));
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(g);
        const double r = qMin(scaledRadius(a[1], want.width()), qMin(want.width(), want.height()) / 2.0);
        p.drawRoundedRect(QRectF(QPointF(0, 0), want), r, r);
        p.end();
        if (size) *size = want;
        return out;
    }
    if (id.startsWith("halo/")) {          // resplandor del Asistente: colores que recorren el borde y se apagan hacia dentro
        const QStringList a = id.split('/'), wh = a.value(3).split('x');
        const int W = wh.value(0).toInt(), H = wh.value(1).toInt(), T = a.value(4).toInt();     // en puntos lógicos: «requested» viene multiplicado por la escala y las esquinas no casaban
        if (a.size() < 5 || W < 64 || H < 64 || W > 16384 || H > 16384 || T < 4 || T > 256) return {};
        const bool vert = a[1] == "l" || a[1] == "r"; const QSize want(vert ? T : W, vert ? H - 2 * T : T);
        const int ox = a[1] == "r" ? W - T : 0, oy = a[1] == "b" ? H - T : vert ? T : 0; const double phase = a[2].toInt() / 3.0;
        static const QColor pal[] = {"#0A84FF", "#64D2FF", "#7A5CFF", "#FF4FA3", "#FF9F45", "#BF5AF2"}; constexpr int NP = 6;
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        for (int y = 0; y < want.height(); ++y) {
            auto *l = reinterpret_cast<QRgb *>(out.scanLine(y)); const double py = y + oy + 0.5;
            for (int x = 0; x < want.width(); ++x) {
                const double px = x + ox + 0.5, dx = qMin(px, W - px), dy = qMin(py, H - py), r = T * 0.62;
                // Distancia al borde con las esquinas redondeadas
                double d = qMin(dx, dy); if (dx < r && dy < r) d = r - std::hypot(r - dx, r - dy);
                const double k = qBound(0.0, 1.0 - d / T, 1.0), al = d < 0 ? 0.95 : 0.95 * k * k * k;
                const double u = std::fmod((std::atan2((py - H / 2.0) / H, (px - W / 2.0) / W) / 6.283185307 + 1.0 + phase) * NP, NP); const int i = int(u); const double f = u - i, g = f * f * (3 - 2 * f);
                const QColor &c = pal[i % NP], &e = pal[(i + 1) % NP];
                l[x] = qPremultiply(qRgba(int(c.red() + (e.red() - c.red()) * g), int(c.green() + (e.green() - c.green()) * g), int(c.blue() + (e.blue() - c.blue()) * g), int(al * 255)));
            }
        }
        if (size) *size = want;
        return out;
    }
    if (id == QLatin1String("brillo")) {   // halo del cursor de Spotlight y Aplicaciones: azul arriba, ámbar abajo
        const QSize want = requested.width() > 0 && requested.height() > 0 ? requested : QSize(24, 48);
        if (want.width() > 512 || want.height() > 512) return {};
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setPen(Qt::NoPen);
        const double w = want.width(), h = want.height();
        auto halo = [&](double cy, const QColor &c) {
            p.save();
            p.translate(w / 2, cy); p.scale(1, h * 0.36 / (w / 2));
            QRadialGradient g(0, 0, w / 2);
            for (int i = 0; i <= 8; ++i) { const double t = i / 8.0; QColor k = c; k.setAlphaF(c.alphaF() * std::pow(1 - t, 2.2)); g.setColorAt(t, k); }
            p.setBrush(g); p.drawEllipse(QPointF(0, 0), w / 2, w / 2);
            p.restore();
        };
        halo(h * 0.36, QColor(92, 158, 255, 210)); halo(h * 0.64, QColor(255, 158, 74, 200));
        p.end();
        if (size) *size = want;
        return out;
    }
    if (id.startsWith("trozo/")) {        // una ventana recortada de la captura de la pantalla, con sus esquinas redondas
        const QStringList g = id.section('/', 2, 2).split('_');
        const QImage src(id.section('/', 3));
        if (src.isNull() || g.size() != 4) return {};
        const QRect r(g[0].toInt(), g[1].toInt(), qBound(1, g[2].toInt(), 16384), qBound(1, g[3].toInt(), 16384)), in = r & src.rect();
        QImage out(r.size(), QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);        // lo que la ventana tiene fuera de la pantalla no está en la captura
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        QPainterPath borde; const double k = qBound(0, id.section('/', 1, 1).toInt(), 200);
        borde.addRoundedRect(QRectF(QPointF(0, 0), r.size()), k, k);
        QBrush b(src); b.setTransform(QTransform::fromTranslate(-r.x(), -r.y()));
        p.setClipRect(in.translated(-r.topLeft()));
        p.fillPath(borde, b);
        p.end();
        // La miniatura de un escritorio la pide pequeña: reducida aquí, con suavizado
        if (requested.width() > 0 && requested.height() > 0 && requested.width() < out.width()) out = out.scaled(requested, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        if (size) *size = r.size();
        return out;
    }
    if (id.startsWith("encaja/")) {       // imagen entera, sin recortar, con las esquinas redondas
        QImage src(id.section('/', 2));
        if (src.isNull()) return {};
        const QSize box = requested.width() > 0 && requested.height() > 0 ? requested : src.size();
        const QSize want = src.size().scaled(box, Qt::KeepAspectRatio).expandedTo(QSize(1, 1));
        src = src.scaled(want, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QBrush(src));
        const double r = qMax(want.width(), want.height()) * qBound(0, id.section('/', 1, 1).toInt(), 50) / 100.0;
        p.drawRoundedRect(QRectF(QPointF(0, 0), want), r, r);
        p.end();
        if (size) *size = want;
        return out;
    }
    const int align = qBound(0, id.section('/', 1, 1).toInt(), 100);
    QImageReader rd(id.section('/', 2));
    rd.setAutoTransform(true);
    const QSize full = rd.size();
    const QSize want = requested.width() > 0 && requested.height() > 0 ? requested : full;
    // <radio>~<color>~<color>~<opacidad>~<ampliación en %>: la foto va mezclada con un degradado horizontal, en una sola imagen
    const QStringList mix = id.section('/', 0, 0).split('~');
    const int radius = qRound(scaledRadius(mix[0], want.width()));
    if (!want.isValid() || want.isEmpty()) return {};
    const QSize area = want * (mix.size() == 5 ? qBound(100, mix[4].toInt(), 300) / 100.0 : 1.0);
    if (full.isValid() && !full.isEmpty()) rd.setScaledSize(full.scaled(area, Qt::KeepAspectRatioByExpanding));
    QImage src = rd.read();
    if (src.isNull()) return {};
    if (src.width() < want.width() || src.height() < want.height()) src = src.scaled(want, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    QImage out(want, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    QPainter p(&out);
    p.setRenderHint(QPainter::Antialiasing);
    p.setPen(Qt::NoPen);
    QBrush b(src);
    b.setTransform(QTransform::fromTranslate(-(src.width() - want.width()) / 2, -(src.height() - want.height()) * align / 100));
    p.setBrush(b);
    if (mix.size() == 5) {
        QLinearGradient g(0, 0, want.width(), 0);
        g.setColorAt(0, QColor('#' + mix[1])); g.setColorAt(1, QColor('#' + mix[2]));
        QImage base(want, QImage::Format_ARGB32_Premultiplied);
        QPainter q(&base);
        q.fillRect(base.rect(), g); q.setOpacity(qBound(0, mix[3].toInt(), 100) / 100.0); q.fillRect(base.rect(), b); q.end();
        p.setBrush(QBrush(base));
    }
    p.drawRoundedRect(QRectF(QPointF(0, 0), want), radius, radius);
    p.end();
    if (size) *size = want;
    return out;
}
