#include "coverprovider.h"
#include "audiotags.h"
#include <QBuffer>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QPainter>
#include <QPainterPath>
#include <QScreen>
#include <QUrl>

static QImage readCover(const QString &path, int limit = 1200) {
    if (path.isEmpty()) return {};
    static const QStringList images{"jpg", "jpeg", "png", "webp", "gif", "bmp"};
    if (images.contains(QFileInfo(path).suffix().toLower())) {
        QImageReader r(path);
        r.setAutoTransform(true);
        const QSize s = r.size();
        if (s.isValid()) {
            if (qint64(s.width()) * s.height() > 200000000) return {};
            r.setScaledSize(s.scaled(limit, limit, Qt::KeepAspectRatioByExpanding).boundedTo(s));
        }
        return r.read();
    }
    QByteArray data = AudioTags::cover(path);
    if (data.isEmpty()) {
        const QDir dir = QFileInfo(path).dir();
        for (const QString &n : dir.entryList({"cover.*", "folder.*", "front.*", "album.*", "portada.*", "caratula.*"}, QDir::Files)) {
            const QString e = QFileInfo(n).suffix().toLower();
            if (e != "jpg" && e != "jpeg" && e != "png" && e != "webp") continue;
            QFile f(dir.filePath(n));
            if (f.size() < (24 << 20) && f.open(QIODevice::ReadOnly)) { data = f.readAll(); break; }
        }
    }
    if (data.isEmpty()) return {};
    QBuffer b(&data);
    b.open(QIODevice::ReadOnly);
    QImageReader r(&b);
    r.setAutoTransform(true);
    const QSize s = r.size();
    if (s.isValid()) {
        if (qint64(s.width()) * s.height() > 64000000) return {};
        r.setScaledSize(s.scaled(1200, 1200, Qt::KeepAspectRatio).boundedTo(s));
    }
    return r.read();
}

QImage CoverProvider::requestImage(const QString &id, QSize *size, const QSize &requested) {
    QImage none(1, 1, QImage::Format_ARGB32_Premultiplied);
    none.fill(Qt::transparent);
    if (size) *size = none.size();
    const int cut = id.indexOf('/');
    const QStringList geo = id.left(cut).split('@');
    const QImage src = cut > 0 ? readCover(QUrl::fromPercentEncoding(id.mid(cut + 1).toUtf8())) : QImage();
    if (geo.value(0).startsWith('c')) {      // c<radio>@<ancho>x<alto>@<color>@<color>@<fuerza>: cabecera de una ficha, con su foto hecha manchas (o el degradado) que se apaga hacia abajo
        const QStringList wh = geo.value(1).split('x');
        const double dpr = qBound(1.0, QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->devicePixelRatio() : 1.0, 3.0);
        const QSize want = (QSizeF(wh.value(0).toDouble(), wh.value(1).toDouble()) * dpr).toSize().boundedTo(QSize(5120, 2048));
        if (want.width() < 2 || want.height() < 2) return none;
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QBrush br;
        if (src.isNull()) { QLinearGradient g(0, 0, 0, want.height()); g.setColorAt(0, QColor('#' + geo.value(2))); g.setColorAt(1, QColor('#' + geo.value(3))); br = g; }
        else {
            QImage b = src.scaled(6, 6, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            for (int n = 12; n <= 384; n *= 2) b = b.scaled(n, n, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            br = QBrush(b.convertToFormat(QImage::Format_RGB32)); br.setTransform(QTransform::fromScale(want.width() / 384.0, want.height() / 384.0));
        }
        QPainter p(&out);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        const double r = geo.value(0).mid(1).toDouble() * dpr, W = want.width(), H = want.height();
        QPainterPath path; path.moveTo(0, 0); path.lineTo(W - r, 0); path.arcTo(W - 2 * r, 0, 2 * r, 2 * r, 90, -90); path.lineTo(W, H); path.lineTo(0, H); path.closeSubpath();
        p.fillPath(path, br);
        QLinearGradient fade(0, 0, 0, H); const double k = qBound(0.0, geo.value(4).toDouble(), 1.0);
        for (int i = 0; i <= 8; ++i) { const double t = i / 8.0; fade.setColorAt(t, QColor(0, 0, 0, qRound(255 * k * (1 - t * t * (3 - 2 * t))))); }
        p.setCompositionMode(QPainter::CompositionMode_DestinationIn); p.fillRect(out.rect(), fade); p.end();
        if (size) *size = out.size();
        return out;
    }
    if (src.isNull()) return none;
    const int w = qBound(16, qMax(requested.width(), requested.height()), 1600), side = qMin(src.width(), src.height());
    if (geo.value(0).startsWith('r')) {      // r<radio>@<ancho>x<alto>: la foto llenando el hueco, con las esquinas redondas
        const QStringList wh = geo.value(1).split('x');
        const double dpr = qBound(1.0, QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->devicePixelRatio() : 1.0, 3.0);
        const QSize want = (QSizeF(wh.value(0).toDouble(), wh.value(1).toDouble()) * dpr).toSize().boundedTo(QSize(2048, 2048));
        if (want.width() < 2 || want.height() < 2) return none;
        const QImage fit = src.scaled(want, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
        QImage out(want, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        QBrush br(fit.copy((fit.width() - want.width()) / 2, (fit.height() - want.height()) / 2, want.width(), want.height()));
        p.setBrush(br);
        const double r = geo.value(0).mid(1).toDouble() * dpr;
        p.drawRoundedRect(QRectF(QPointF(), QSizeF(want)), r, r);
        p.end();
        if (size) *size = out.size();
        return out;
    }
    if (geo.value(0).startsWith('f')) {      // f<radio>@<ancho>x<alto>: la portada hecha manchas de color y oscurecida (reducir y ampliar por pasos: desenfoque barato)
        QImage b = src.scaled(8, 8, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        for (int n = 16; n <= 512; n *= 2) b = b.scaled(n, n, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        const QStringList wh = geo.value(1).split('x');
        const double dpr = requested.width() > 0 ? 1 : qBound(1.0, QGuiApplication::primaryScreen() ? QGuiApplication::primaryScreen()->devicePixelRatio() : 1.0, 3.0);
        const QSize want = (QSizeF(wh.value(0).toDouble(), wh.value(1).toDouble()) * dpr).toSize().boundedTo(QSize(5120, 3200));
        if (want.width() < 2 || want.height() < 2) return none;
        QImage bg(want, QImage::Format_ARGB32_Premultiplied);
        bg.fill(Qt::transparent);
        QPainter p(&bg);
        p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        QBrush br(b.convertToFormat(QImage::Format_RGB32));
        br.setTransform(QTransform::fromScale(want.width() / 512.0, want.height() / 512.0));
        p.setPen(Qt::NoPen);
        const double r = geo.value(0).mid(1).toDouble() * dpr;
        for (const QBrush &x : {br, QBrush(QColor(0, 0, 0, 128))}) { p.setBrush(x); p.drawRoundedRect(QRectF(QPointF(), QSizeF(want)), r, r); }
        p.end();
        if (size) *size = bg.size();
        return bg;
    }
    QImage out(w, w, QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    QPainter p(&out);
    p.setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
    const double base = geo.value(1).toDouble(), rad = geo.value(0).toDouble() * (base > 0 ? w / base : 1);
    // El pincel con la imagen deja el borde redondo suave (un recorte lo dejaría dentado)
    const QImage sq = src.copy((src.width() - side) / 2, (src.height() - side) / 2, side, side).scaled(w, w, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    p.setPen(Qt::NoPen);
    p.setBrush(QBrush(sq));
    p.drawRoundedRect(QRectF(0, 0, w, w), qMin(rad, w / 2.0), qMin(rad, w / 2.0));
    p.end();
    if (size) *size = out.size();
    return out;
}
