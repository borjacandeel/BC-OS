#include "plain.h"
#include "photoedit.h"
#include <QBuffer>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QImageWriter>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPointer>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThreadPool>
#include <QUuid>
#include <cmath>
#include <sys/xattr.h>

static const char kLink[] = "user.bc.original";
static constexpr int kPreview = 1500, kMax = 12000;

// ------------------------------------------------------------------------------------------ Imágenes servidas a QML
static QMutex gLock; static QHash<int, QImage> gShown; static QImage gBefore; static QHash<QString, QImage> gThumb;
QImage PhotoEdit::served(const QString &id) {
    if (id.startsWith("0-")) { QMutexLocker l(&gLock); return gBefore; }
    if (id.startsWith("f-")) {
        QImage src; { QMutexLocker l(&gLock); src = gThumb.value(id.section('-', 1, 1)); }
        return src.isNull() ? src : develop(src, {{"filtro", id.section('-', 2)}, {"fuerza", 1.0}});
    }
    QMutexLocker l(&gLock); return gShown.value(id.toInt());
}

// ------------------------------------------------------------------------------------------ Revelado
QStringList PhotoEdit::filters() { return {"", "intenso", "intenso-calido", "intenso-frio", "dramatico", "dramatico-calido", "dramatico-frio", "mono", "plata", "noir"}; }
static QHash<QString, double> filterSet(const QString &f) {
    if (f == "intenso") return {{"contraste", .16}, {"intensidad", .45}, {"saturacion", .08}, {"brillantez", .12}};
    if (f == "intenso-calido") return {{"contraste", .14}, {"intensidad", .4}, {"saturacion", .08}, {"calidez", .32}, {"brillantez", .1}};
    if (f == "intenso-frio") return {{"contraste", .16}, {"intensidad", .4}, {"calidez", -.32}, {"brillantez", .1}};
    if (f == "dramatico") return {{"contraste", .34}, {"altas", -.35}, {"sombras", .12}, {"saturacion", -.32}, {"negro", .22}, {"vineta", .18}};
    if (f == "dramatico-calido") return {{"contraste", .32}, {"altas", -.3}, {"saturacion", -.22}, {"calidez", .34}, {"negro", .2}, {"vineta", .18}};
    if (f == "dramatico-frio") return {{"contraste", .32}, {"altas", -.3}, {"saturacion", -.3}, {"calidez", -.34}, {"negro", .2}, {"vineta", .18}};
    if (f == "mono") return {{"saturacion", -1}, {"contraste", .06}};
    if (f == "plata") return {{"saturacion", -1}, {"contraste", -.1}, {"brillo", .14}, {"sombras", .3}, {"calidez", .05}};
    if (f == "noir") return {{"saturacion", -1}, {"contraste", .5}, {"negro", .3}, {"vineta", .3}};
    return {};
}
static QRectF cropOf(const QVariantMap &p) {
    const QVariantMap c = p.value("recorte").toMap(); if (c.isEmpty()) return QRectF(0, 0, 1, 1);
    const QRectF r(c["x"].toDouble(), c["y"].toDouble(), c["w"].toDouble(), c["h"].toDouble());
    const QRectF in = r.intersected(QRectF(0, 0, 1, 1)); return in.width() < 0.02 || in.height() < 0.02 ? QRectF(0, 0, 1, 1) : in;
}
static QImage geometry(QImage im, const QVariantMap &p, bool crop) {
    if (p.value("espejo").toBool()) im = im.mirrored(true, false);
    if (const int g = p.value("giro").toInt() & 3) im = im.transformed(QTransform().rotate(-90 * g));
    if (const double a = p.value("nivel").toDouble(); std::fabs(a) > 0.02) {
        // Nivelar: se gira y se amplía lo justo para que no queden esquinas vacías
        const double r = std::fabs(a) * M_PI / 180, w = im.width(), h = im.height(), k = std::cos(r) + std::sin(r) * std::max(w / h, h / w);
        QImage out(im.size(), QImage::Format_RGB32); QPainter q(&out); q.setRenderHint(QPainter::SmoothPixmapTransform);
        q.translate(w / 2, h / 2); q.rotate(a); q.scale(k, k); q.translate(-w / 2, -h / 2); q.drawImage(0, 0, im); q.end(); im = out;
    }
    if (crop) if (const QRectF c = cropOf(p); c != QRectF(0, 0, 1, 1))
        im = im.copy(QRect(qRound(c.x() * im.width()), qRound(c.y() * im.height()), qMax(1, qRound(c.width() * im.width())), qMax(1, qRound(c.height() * im.height()))));
    return im;
}
QImage PhotoEdit::develop(const QImage &src, const QVariantMap &p, bool crop, qreal scale) {
    QImage im = geometry(src.convertToFormat(src.hasAlphaChannel() ? QImage::Format_ARGB32 : QImage::Format_RGB32), p, crop);
    const QHash<QString, double> fs = filterSet(p.value("filtro").toString()); const double force = p.value("fuerza", 1.0).toDouble();
    auto v = [&](const char *k) { return p.value(k).toDouble() + fs.value(k) * force; };
    const double ex = v("exposicion"), bl = v("brillantez"), hi = v("altas") - bl * .35, sh = v("sombras") + bl * .45, co = v("contraste") + bl * .06,
                 br = v("brillo"), bk = v("negro"), sa = v("saturacion"), vi = v("intensidad"), wa = v("calidez"), ti = v("tinte"), ni = v("nitidez"), vg = v("vineta");
    const bool tone = ex || hi || sh || co || br || bk || wa || ti, color = sa || vi;
    if (tone || color || vg > 0) {
        // Curva de tono: una tabla por canal, así cada píxel cuesta tres lecturas
        int lut[3][256];
        const double gain[3] = {1 + wa * .22 + ti * .07, 1 + wa * .03 - ti * .14, 1 - wa * .26 + ti * .07};
        for (int c = 0; c < 3; ++c) for (int i = 0; i < 256; ++i) {
            double x = std::pow(i / 255.0, 2.2) * std::pow(2.0, ex * 1.6) * gain[c];
            x = x < .8 ? x : 1 - .2 * std::exp(-(x - .8) / .2);                       // las luces se comprimen en vez de cortarse
            x = std::pow(std::max(0.0, x), 1 / 2.2);
            x = std::pow(x, std::pow(2.0, -br * .9));
            x += sh * .9 * x * (1 - x) * (1 - x) * (1 - x) * 1.9 + hi * .9 * x * x * x * (1 - x) * 1.9 + (hi > 0 ? 0 : hi * .16 * x * x * x * x);
            x -= bk * .16 * std::pow(1 - x, 3);
            const double s = x < .5 ? 2 * x * x : 1 - 2 * (1 - x) * (1 - x);
            x += co * (co > 0 ? (s - x) * 1.15 : (x - s) * -.75);
            lut[c][i] = int(std::lround(std::clamp(x, 0.0, 1.0) * 255));
        }
        const int S = int(256 * (1 + sa * (sa > 0 ? .9 : 1.0))), VI = int(vi * 256);
        const int W = im.width(), H = im.height(); const double cx = W / 2.0, cy = H / 2.0, rr = 1 / (cx * cx + cy * cy);
        for (int y = 0; y < H; ++y) {
            QRgb *l = reinterpret_cast<QRgb *>(im.scanLine(y));
            for (int x = 0; x < W; ++x) {
                const QRgb q = l[x]; int r = lut[0][qRed(q)], g = lut[1][qGreen(q)], b = lut[2][qBlue(q)];
                if (color) {
                    const int Y = (r * 77 + g * 151 + b * 28) >> 8; int k = S;
                    if (VI) { const int mx = std::max(r, std::max(g, b)), mn = std::min(r, std::min(g, b)); k += (VI * (255 - (mx - mn))) >> 8; }   // «intensidad»: más a lo apagado
                    r = Y + (((r - Y) * k) >> 8); g = Y + (((g - Y) * k) >> 8); b = Y + (((b - Y) * k) >> 8);
                }
                if (vg > 0) { const double d = ((x - cx) * (x - cx) + (y - cy) * (y - cy)) * rr; const int m = int(256 * (1 - vg * .85 * d * d)); r = (r * m) >> 8; g = (g * m) >> 8; b = (b * m) >> 8; }
                l[x] = qRgba(std::clamp(r, 0, 255), std::clamp(g, 0, 255), std::clamp(b, 0, 255), qAlpha(q));
            }
        }
    }
    if (ni > 0.01) {
        // Nitidez: máscara de enfoque sobre un desenfoque de caja (radio según el tamaño, para que se vea igual en la muestra)
        const int R = std::max(1, int(std::lround(2.2 * scale))), W = im.width(), H = im.height(); const QImage src2 = im.copy(); std::vector<int> col(size_t(W) * 3);
        if (W > 2 * R + 2 && H > 2 * R + 2) {
            const int n = (2 * R + 1) * (2 * R + 1), k = int(ni * 1.4 * 256);
            auto row = [&](int y) { return reinterpret_cast<const QRgb *>(src2.constScanLine(std::clamp(y, 0, H - 1))); };
            for (int y = -R; y <= R; ++y) { const QRgb *l = row(y); for (int x = 0; x < W; ++x) { col[x * 3] += qRed(l[x]); col[x * 3 + 1] += qGreen(l[x]); col[x * 3 + 2] += qBlue(l[x]); } }
            for (int y = 0; y < H; ++y) {
                QRgb *o = reinterpret_cast<QRgb *>(im.scanLine(y)); const QRgb *c = row(y); int s[3] = {0, 0, 0};
                for (int x = -R; x <= R; ++x) for (int j = 0; j < 3; ++j) s[j] += col[std::clamp(x, 0, W - 1) * 3 + j];
                for (int x = 0; x < W; ++x) {
                    const int r = qRed(c[x]), g = qGreen(c[x]), b = qBlue(c[x]);
                    o[x] = qRgba(std::clamp(r + (((r - s[0] / n) * k) >> 8), 0, 255), std::clamp(g + (((g - s[1] / n) * k) >> 8), 0, 255), std::clamp(b + (((b - s[2] / n) * k) >> 8), 0, 255), qAlpha(c[x]));
                    const int out = std::max(0, x - R), in = std::min(W - 1, x + R + 1); for (int j = 0; j < 3; ++j) s[j] += col[in * 3 + j] - col[out * 3 + j];
                }
                const QRgb *a = row(y - R), *b = row(y + R + 1);
                for (int x = 0; x < W; ++x) { col[x * 3] += qRed(b[x]) - qRed(a[x]); col[x * 3 + 1] += qGreen(b[x]) - qGreen(a[x]); col[x * 3 + 2] += qBlue(b[x]) - qBlue(a[x]); }
            }
        }
    }
    return im;
}
QVariantMap PhotoEdit::autoParams(const QImage &src) {
    const QImage im = src.scaled(200, 200, Qt::KeepAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    int h[256] = {}; double R = 0, G = 0, B = 0, sat = 0; const int n = im.width() * im.height(); if (!n) return {};
    for (int y = 0; y < im.height(); ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(im.constScanLine(y));
        for (int x = 0; x < im.width(); ++x) { const int r = qRed(l[x]), g = qGreen(l[x]), b = qBlue(l[x]); ++h[(r * 77 + g * 151 + b * 28) >> 8]; R += r; G += g; B += b; const int mx = std::max(r, std::max(g, b)); sat += mx ? double(mx - std::min(r, std::min(g, b))) / mx : 0; } }
    auto pct = [&](double p) { int s = 0; for (int i = 0; i < 256; ++i) { s += h[i]; if (s >= p * n) return i / 255.0; } return 1.0; };
    double mean = 0; for (int i = 0; i < 256; ++i) mean += i * double(h[i]); mean /= 255.0 * n;
    const double lo = pct(.02), hi = pct(.98), dark = pct(.25), bright = pct(.8); QVariantMap p;
    auto put = [&](const char *k, double v) { v = std::round(v * 100) / 100; if (std::fabs(v) >= .02) p[k] = v; };
    put("exposicion", std::clamp((.47 - mean) * 2.0, -.35, .8));
    put("sombras", std::clamp((.24 - dark) * 1.6, 0.0, .5));
    put("altas", -std::clamp((bright - .78) * 1.8, 0.0, .5));
    put("contraste", std::clamp((.86 - (hi - lo)) * .7, .03, .4) * std::clamp(mean * 3, .15, 1.0));
    put("negro", std::clamp((lo - .03) * 1.6, 0.0, .5));
    put("intensidad", std::clamp((.42 - sat / n) * .9, .04, .35));
    if (sat / n > .04) put("calidez", std::clamp(((B - R) / std::max(1.0, R + G + B)) * .8, -.15, .15) * std::clamp(1.3 - 2.2 * sat / n, 0.0, 1.0));     // en blanco y negro no se toca el color; si un color lo llena todo, es de la foto
    return p;
}
QVariantMap PhotoEdit::constrain(const QVariantMap &crop, qreal photo, qreal want) {
    QRectF c = cropOf({{"recorte", crop}}); if (want <= 0) return crop;
    const double k = want / photo; double w = c.width(), h = w / k; if (h > c.height()) { h = c.height(); w = h * k; }
    // Que quepa todo lo grande posible alrededor del centro del recorte
    const QPointF m = c.center();
    return {{"x", std::clamp(m.x() - w / 2, 0.0, 1 - w)}, {"y", std::clamp(m.y() - h / 2, 0.0, 1 - h)}, {"w", w}, {"h", h}};
}

// ------------------------------------------------------------------------------------------ Archivos
QString PhotoEdit::store() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/fotos/originales"; }
QString PhotoEdit::linkOf(const QString &path) {
    char b[64]; const ssize_t n = ::getxattr(QFile::encodeName(path).constData(), kLink, b, sizeof b);
    QString id = n > 0 ? QString::fromLatin1(b, n) : QString();
    if (id.isEmpty()) {                                         // discos sin atributos extendidos (FAT): lista aparte
        QFile f(store() + "/enlaces.json"); if (f.open(QIODevice::ReadOnly)) id = QJsonDocument::fromJson(f.readAll()).object()[path].toString();
    }
    static const QRegularExpression ok("^[0-9a-f]{8,40}$");
    return ok.match(id).hasMatch() && QFileInfo::exists(store() + '/' + id + ".json") ? id : QString();
}
bool PhotoEdit::link(const QString &path, const QString &id) {
    const QByteArray p = QFile::encodeName(path), v = id.toLatin1();
    if (id.isEmpty()) ::removexattr(p.constData(), kLink);
    const bool ok = !id.isEmpty() && ::setxattr(p.constData(), kLink, v.constData(), v.size(), 0) == 0;
    QFile f(store() + "/enlaces.json"); QJsonObject o; if (f.open(QIODevice::ReadOnly)) { o = QJsonDocument::fromJson(f.readAll()).object(); f.close(); }
    if (ok || id.isEmpty()) { if (!o.contains(path)) return true; o.remove(path); } else o[path] = id;
    QSaveFile s(f.fileName()); return s.open(QIODevice::WriteOnly) && s.write(QJsonDocument(o).toJson()) >= 0 && s.commit();
}
bool PhotoEdit::hasOriginal(const QString &path) { return !linkOf(path).isEmpty(); }

QByteArray PhotoEdit::exifOf(const QByteArray &d) {
    if (d.size() < 4 || uchar(d[0]) != 0xFF || uchar(d[1]) != 0xD8) return {};
    for (int p = 2; p + 4 <= d.size() && uchar(d[p]) == 0xFF;) {
        const uchar m = uchar(d[p + 1]); const int len = (uchar(d[p + 2]) << 8) | uchar(d[p + 3]);
        if (m == 0xDA || m == 0xD9 || len < 2 || p + 2 + len > d.size()) return {};
        if (m == 0xE1 && d.mid(p + 4, 6) == QByteArray("Exif\0\0", 6)) {
            QByteArray s = d.mid(p, len + 2); const int t = 10; if (s.size() < t + 8) return {};
            const bool le = s.mid(t, 2) == "II";
            auto u16 = [&](int o) -> int { if (o < 0 || o + 2 > s.size()) return 0; const uchar a = uchar(s[o]), b = uchar(s[o + 1]); return le ? a | b << 8 : a << 8 | b; };
            auto u32 = [&](int o) -> quint32 { return le ? quint32(u16(o)) | quint32(u16(o + 2)) << 16 : quint32(u16(o)) << 16 | quint32(u16(o + 2)); };
            const quint32 off = u32(t + 4); if (off > quint32(s.size())) return s;
            const int ifd = t + int(off), n = u16(ifd);
            for (int i = 0; i < n && ifd + 2 + i * 12 + 12 <= s.size(); ++i) { const int e = ifd + 2 + i * 12; if (u16(e) == 0x0112) { s[e + 8] = le ? 1 : 0; s[e + 9] = le ? 0 : 1; } }   // ya va girada
            return s;
        }
        p += 2 + len;
    }
    return {};
}
bool PhotoEdit::writeImage(const QImage &im, const QString &path, const QByteArray &exif) {
    const QString ext = QFileInfo(path).suffix().toLower(); const bool jpeg = ext == "jpg" || ext == "jpeg";
    QByteArray data; QBuffer b(&data); b.open(QIODevice::WriteOnly);
    QImageWriter w(&b, jpeg ? "jpeg" : ext.toLatin1()); w.setQuality(jpeg || ext == "webp" ? 93 : -1); if (jpeg) w.setOptimizedWrite(true);
    if (!w.write(jpeg ? im.convertToFormat(QImage::Format_RGB32) : im)) return false;
    if (jpeg && !exif.isEmpty()) data.insert(2, exif);
    const QFileInfo fi(path); const QFile::Permissions mode = fi.exists() ? fi.permissions() : QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther;
    QSaveFile f(path); if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(mode); return f.write(data) == data.size() && f.commit();
}
QVariantMap PhotoEdit::clean(QVariantMap p) {
    for (auto it = p.begin(); it != p.end();) {
        const QString &k = it.key(); bool none = false;
        if (k == "recorte") none = cropOf(p) == QRectF(0, 0, 1, 1); else if (k == "filtro") none = it->toString().isEmpty(); else if (k == "espejo") none = !it->toBool();
        else if (k == "fuerza") none = p.value("filtro").toString().isEmpty(); else if (k == "giro") none = (it->toInt() & 3) == 0; else none = std::fabs(it->toDouble()) < .004;
        if (none) it = p.erase(it); else ++it;
    }
    return p;
}
static QImage readFull(const QString &path, int max) {
    QImageReader r(path); r.setAutoTransform(true); const QSize s = r.size();
    if (s.isValid() && std::max(s.width(), s.height()) > max) r.setScaledSize(s.scaled(max, max, Qt::KeepAspectRatio));
    return r.read();
}
QString PhotoEdit::writeEdited(const QString &path, const QVariantMap &params, QString *to) {
    *to = path; QDir().mkpath(store()); QFile::setPermissions(store(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    QString id = linkOf(path); QString orig;
    if (!id.isEmpty()) { QFile f(store() + '/' + id + ".json"); if (f.open(QIODevice::ReadOnly)) orig = store() + '/' + QJsonDocument::fromJson(f.readAll()).object()["archivo"].toString(); }
    const bool fresh = orig.isEmpty() || !QFileInfo(orig).isFile();
    if (fresh) {
        id = QUuid::createUuid().toString(QUuid::Id128); orig = store() + '/' + id + '.' + QFileInfo(path).suffix().toLower();
        if (!QFile::copy(path, orig)) return tr("No hay sitio para guardar el original");
        QFile t(orig); if (t.open(QIODevice::ReadWrite)) t.setFileTime(QFileInfo(path).lastModified(), QFileDevice::FileModificationTime);
    }
    QByteArray head; { QFile f(orig); if (f.open(QIODevice::ReadOnly)) head = f.read(512 * 1024); }
    const QImage full = readFull(orig, kMax); if (full.isNull()) { if (fresh) QFile::remove(orig); return tr("No se pudo leer la foto"); }
    const QImage out = develop(full, params, true, std::max(full.width(), full.height()) / double(kPreview));
    // Lo que Qt no sabe escribir (HEIC, AVIF…) queda en JPEG con el mismo nombre
    const QString ext = QFileInfo(path).suffix().toLower(); static const QStringList own{"jpg", "jpeg", "png", "webp", "bmp", "tif", "tiff"};
    if (!own.contains(ext)) { const QFileInfo fi(path); *to = fi.path() + '/' + fi.completeBaseName() + ".jpg"; for (int n = 2; QFileInfo::exists(*to); ++n) *to = fi.path() + '/' + fi.completeBaseName() + QString(" %1.jpg").arg(n); }
    const QDateTime when = std::max(QFileInfo(orig).lastModified(), QFileInfo(path).lastModified()).addSecs(fresh ? 1 : 2);
    if (!writeImage(out, *to, exifOf(head))) { if (fresh) QFile::remove(orig); return tr("No se pudo guardar la foto"); }
    QSaveFile j(store() + '/' + id + ".json");
    if (j.open(QIODevice::WriteOnly)) { j.write(QJsonDocument(QJsonObject{{"archivo", QFileInfo(orig).fileName()}, {"nombre", QFileInfo(path).fileName()}, {"ajustes", QJsonObject::fromVariantMap(params)}}).toJson()); j.commit(); }
    link(*to, id);
    // La fecha del archivo solo avanza un segundo (para rehacer la miniatura): en las fotos sin EXIF es la que las coloca
    { QFile t(*to); if (t.open(QIODevice::ReadWrite)) t.setFileTime(when, QFileDevice::FileModificationTime); }
    if (*to != path) QFile::remove(path);
    return {};
}

// ------------------------------------------------------------------------------------------ Sesión de edición
PhotoEdit::PhotoEdit(QObject *parent) : QObject(parent) {}
void PhotoEdit::open(const QString &path) {
    m_path = path; m_small = QImage(); m_undo.clear(); m_redo.clear(); m_params.clear(); m_saved.clear(); m_last.clear(); m_cropping = false; m_shown = 0; ++m_serial; m_edited = false; m_enhance = false;
    emit opened(); emit paramsChanged(); emit previewChanged();
    if (path.isEmpty()) { QMutexLocker l(&gLock); gShown.clear(); gBefore = QImage(); gThumb.clear(); return; }
    QPointer<PhotoEdit> self(this); const int serial = m_serial;
    QThreadPool::globalInstance()->start([self, path, serial] {
        const QString id = linkOf(path); QString src = path; QVariantMap p;
        if (!id.isEmpty()) { QFile f(store() + '/' + id + ".json"); if (f.open(QIODevice::ReadOnly)) { const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); const QString a = store() + '/' + QFileInfo(o["archivo"].toString()).fileName(); if (QFileInfo(a).isFile()) { src = a; p = o["ajustes"].toObject().toVariantMap(); } } }
        QImageReader r(src); const QSize s = r.size(); const QImage im = readFull(src, kPreview); const bool edited = src != path;
        const QImage th = im.isNull() ? im : im.scaled(168, 168, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation).copy(0, 0, 168, 168);
        const qreal k = s.isValid() && !im.isNull() ? std::max(im.width(), im.height()) / double(std::max(s.width(), s.height())) : 1;
        QMetaObject::invokeMethod(qApp, [=] {
            if (!self || self->m_serial != serial) return;
            if (im.isNull()) { emit self->failed(tr("No se pudo leer la foto")); return; }
            { QMutexLocker l(&gLock); gBefore = im; gThumb.clear(); gThumb[QString::number(serial)] = th; gShown.clear(); }
            self->m_small = im; self->m_scale = k; self->m_params = self->m_saved = self->m_last = p; self->m_edited = edited; self->m_source = src;
            emit self->opened(); emit self->paramsChanged(); self->render();
            if (self->m_enhance) { self->m_enhance = false; self->enhance(); }
        });
    });
}
void PhotoEdit::show(const QImage &im) {
    static int n = 0; ++n;
    { QMutexLocker l(&gLock); gShown.remove(n - 3); gShown[n] = im; }
    int h[64] = {}; int top = 1; const int step = std::max(1, im.width() * im.height() / 60000);
    for (int i = 0, W = im.width(), N = W * im.height(); i < N; i += step) { const QRgb q = reinterpret_cast<const QRgb *>(im.constScanLine(i / W))[i % W]; ++h[((qRed(q) * 77 + qGreen(q) * 151 + qBlue(q) * 28) >> 8) / 4]; }
    for (int i = 1; i < 63; ++i) top = std::max(top, h[i]);
    m_hist.clear(); for (int x : h) m_hist << std::min(1.0, double(x) / top);
    m_shown = n; m_ratio = im.height() ? qreal(im.width()) / im.height() : 1; emit previewChanged();
}
void PhotoEdit::render() {
    if (m_small.isNull()) return;
    if (m_busy) { m_again = true; return; }                      // mientras se arrastra, solo cuenta el último valor
    m_busy = true; m_again = false;
    QPointer<PhotoEdit> self(this); const QImage src = m_small; const QVariantMap p = m_params; const bool crop = !m_cropping; const int serial = m_serial;
    QThreadPool::globalInstance()->start([=] {
        const QImage im = develop(src, p, crop, 1);
        QMetaObject::invokeMethod(qApp, [=] { if (!self) return; self->m_busy = false; if (self->m_serial == serial) self->show(im); if (self->m_again) self->render(); });
    });
}
void PhotoEdit::set(const QString &k, const QVariant &from) { const QVariant v = plain(from); if (m_params.value(k) == v) return; m_params[k] = v; m_params = clean(m_params); emit paramsChanged(); if (k != "recorte" || !m_cropping) render(); }
void PhotoEdit::commit() { if (m_params == m_last) return; m_undo << m_last; if (m_undo.size() > 60) m_undo.removeFirst(); m_redo.clear(); m_last = m_params; emit paramsChanged(); }
void PhotoEdit::undo() { if (m_undo.isEmpty()) return; m_redo << m_params; m_params = m_last = m_undo.takeLast(); emit paramsChanged(); render(); }
void PhotoEdit::redo() { if (m_redo.isEmpty()) return; m_undo << m_params; m_params = m_last = m_redo.takeLast(); emit paramsChanged(); render(); }
void PhotoEdit::reset(const QStringList &keys) { if (keys.isEmpty()) m_params.clear(); else for (const QString &k : keys) m_params.remove(k); m_params = clean(m_params); commit(); emit paramsChanged(); render(); }
void PhotoEdit::rotate() {
    // El recorte gira con la foto
    if (const QRectF c = cropOf(m_params); c != QRectF(0, 0, 1, 1)) m_params["recorte"] = QVariantMap{{"x", c.y()}, {"y", 1 - c.x() - c.width()}, {"w", c.height()}, {"h", c.width()}};
    m_params["giro"] = (m_params.value("giro").toInt() + 1) & 3; m_params = clean(m_params); commit(); emit paramsChanged(); render();
}
void PhotoEdit::flip() {
    if (const QRectF c = cropOf(m_params); c != QRectF(0, 0, 1, 1)) m_params["recorte"] = QVariantMap{{"x", 1 - c.x() - c.width()}, {"y", c.y()}, {"w", c.width()}, {"h", c.height()}};
    // El espejo va antes que el giro: con la foto de lado hay que girar dos veces más para que se vea como un espejo horizontal
    const int g = m_params.value("giro").toInt(); if (g & 1) m_params["giro"] = (g + 2) & 3;
    m_params["espejo"] = !m_params.value("espejo").toBool(); m_params["nivel"] = -m_params.value("nivel").toDouble(); m_params = clean(m_params); commit(); emit paramsChanged(); render();
}
void PhotoEdit::enhance() {
    if (m_small.isNull()) { m_enhance = !m_path.isEmpty(); return; }      // aún se está leyendo: se mejora en cuanto llegue
    static const QStringList keys{"exposicion", "brillantez", "altas", "sombras", "contraste", "brillo", "negro", "intensidad", "saturacion", "calidez", "tinte"};
    const QVariantMap a = autoParams(m_small); bool same = true; for (const QString &k : keys) same &= m_params.value(k) == a.value(k);
    for (const QString &k : keys) m_params.remove(k);
    if (!same) for (auto it = a.begin(); it != a.end(); ++it) m_params[it.key()] = it.value();      // otra pulsación, lo quita
    commit(); emit paramsChanged(); render();
}
void PhotoEdit::save() {
    if (m_saving || m_path.isEmpty()) return;
    if (m_params.isEmpty()) { if (m_edited) revert(); else emit saved(m_path, m_path); return; }
    if (!dirty()) { emit saved(m_path, m_path); return; }
    m_saving = true; emit savingChanged();
    QPointer<PhotoEdit> self(this); const QString path = m_path; const QVariantMap p = m_params;
    QThreadPool::globalInstance()->start([=] {
        QString to; const QString err = writeEdited(path, p, &to);
        QMetaObject::invokeMethod(qApp, [=] { if (!self) return; self->m_saving = false; emit self->savingChanged(); if (!err.isEmpty()) { emit self->failed(err); return; } self->m_saved = p; self->m_edited = true; emit self->opened(); emit self->paramsChanged(); emit self->saved(path, to); });
    });
}
void PhotoEdit::revert() {
    const QString path = m_path, id = linkOf(path); if (id.isEmpty()) return;
    QFile f(store() + '/' + id + ".json"); if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); f.close(); const QString orig = store() + '/' + QFileInfo(o["archivo"].toString()).fileName();
    QString to = path; if (QFileInfo(orig).suffix().toLower() != QFileInfo(path).suffix().toLower()) to = QFileInfo(path).path() + '/' + QFileInfo(path).completeBaseName() + '.' + QFileInfo(orig).suffix();
    const QString part = to + ".original"; QFile::remove(part);
    const QDateTime when = QFileInfo(orig).lastModified();
    if (!QFile::copy(orig, part)) { emit failed(tr("No se pudo recuperar el original")); return; }
    { QFile t(part); if (t.open(QIODevice::ReadWrite)) t.setFileTime(when, QFileDevice::FileModificationTime); }
    if (::rename(QFile::encodeName(part).constData(), QFile::encodeName(to).constData()) != 0) { QFile::remove(part); emit failed(tr("No se pudo recuperar el original")); return; }
    if (to != path) QFile::remove(path);
    link(path, {}); QFile::remove(orig); QFile::remove(f.fileName());
    m_edited = false; emit opened(); emit saved(path, to);
}
void PhotoEdit::rotateFile(const QString &path) {
    QPointer<PhotoEdit> self(this);
    QThreadPool::globalInstance()->start([=] {
        QVariantMap p; if (const QString id = linkOf(path); !id.isEmpty()) { QFile f(store() + '/' + id + ".json"); if (f.open(QIODevice::ReadOnly)) p = QJsonDocument::fromJson(f.readAll()).object()["ajustes"].toObject().toVariantMap(); }
        if (const QRectF c = cropOf(p); c != QRectF(0, 0, 1, 1)) p["recorte"] = QVariantMap{{"x", c.y()}, {"y", 1 - c.x() - c.width()}, {"w", c.height()}, {"h", c.width()}};
        p["giro"] = (p.value("giro").toInt() + 1) & 3; QString to; const QString err = writeEdited(path, clean(p), &to);
        QMetaObject::invokeMethod(qApp, [=] { if (!self) return; if (err.isEmpty()) emit self->saved(path, to); else emit self->failed(err); });
    });
}
