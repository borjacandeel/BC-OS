#include "miniprovider.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QImageWriter>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

MiniProvider::MiniProvider(const QString &root)
    : QQuickImageProvider(QQuickImageProvider::Image), m_root(root.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) : root) {}

static bool savePng(const QImage &im, const QString &file) {
    QDir().mkpath(QFileInfo(file).absolutePath());
    QSaveFile f(file);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    QImageWriter w(&f, "png");
    w.setCompression(20);                                         // poco comprimido: se lee más rápido y ocupa casi igual
    return w.write(im) && f.commit();
}

QImage MiniProvider::thumbnail(const QString &path, const QSize &want, const QString &root) {
    const QFileInfo fi(path);
    const int need = want.isEmpty() ? 256 : qMax(want.width(), want.height());
    QImageReader r(path);
    r.setAutoTransform(true);
    QSize full = r.size();
    if (r.transformation() & QImageIOHandler::TransformationRotate90) full.transpose();
    const QSize cover = want.isEmpty() || !full.isValid() ? full : full.scaled(want, Qt::KeepAspectRatioByExpanding).boundedTo(full);
    const int side = need <= 128 ? 128 : need <= 256 ? 256 : 512;
    auto fit = [&](const QImage &im) { return cover.isValid() && im.width() > cover.width() * 5 / 4 ? im.scaled(cover, Qt::KeepAspectRatio, Qt::SmoothTransformation) : im; };
    // Pequeñas (o más grandes de lo que se guarda): directamente del archivo
    if (need > 512 || (full.isValid() && qMax(full.width(), full.height()) <= 2 * side)) return fit(r.read());
    const QByteArray uri = QUrl::fromLocalFile(fi.absoluteFilePath()).toEncoded();
    const QString mtime = QString::number(fi.lastModified().toSecsSinceEpoch());
    const QString file = root + (side == 128 ? "/thumbnails/normal/" : side == 256 ? "/thumbnails/large/" : "/thumbnails/x-large/")
                         + QString::fromLatin1(QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex()) + ".png";
    { QImage im; if (im.load(file, "png") && im.text("Thumb::MTime") == mtime) return fit(im); }
    if (full.isValid()) { QSize s = r.size(); s.scale(2 * side, 2 * side, Qt::KeepAspectRatio); r.setScaledSize(s); }   // JPEG: se decodifica ya reducida
    QImage im = r.read();
    if (im.isNull()) return im;
    im = im.scaled(side, side, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    im.setText("Thumb::URI", QString::fromLatin1(uri));
    im.setText("Thumb::MTime", mtime);
    im.setText("Software", "BC OS");
    savePng(im, file);
    return fit(im);
}

QImage MiniProvider::icon(const QString &path, const QSize &want, const QString &root) {
    const QFileInfo fi(path);
    const QSize sz = want.isEmpty() ? QSize(128, 128) : want;
    const QString file = root + "/bc/iconos/" + QString::fromLatin1(QCryptographicHash::hash(
        QStringLiteral("%1|%2|%3x%4|1").arg(path.startsWith(':') ? path + QCoreApplication::applicationFilePath() : fi.canonicalFilePath()).arg((path.startsWith(':') ? QFileInfo(QCoreApplication::applicationFilePath()) : fi).lastModified().toMSecsSinceEpoch()).arg(sz.width()).arg(sz.height()).toUtf8(), QCryptographicHash::Sha1).toHex()) + ".png";
    QImage im;
    if (im.load(file, "png")) return im;
    QImageReader r(path);
    QSize s = r.size();
    if (s.isValid()) { s.scale(sz, Qt::KeepAspectRatio); r.setScaledSize(s); }
    im = r.read();
    if (!im.isNull()) savePng(im, file);
    return im;
}

QImage MiniProvider::requestImage(const QString &id, QSize *size, const QSize &requested) {
    const QString path = QString::fromUtf8(QByteArray::fromBase64(id.section('/', 1, 1).toLatin1(), QByteArray::Base64UrlEncoding));
    if (path.isEmpty() || requested.width() > 4096 || requested.height() > 4096) return {};
    const QSize want = requested.width() > 0 && requested.height() > 0 ? requested : QSize();
    const QImage im = path.endsWith(".svg", Qt::CaseInsensitive) || path.endsWith(".svgz", Qt::CaseInsensitive) ? icon(path, want, m_root) : thumbnail(path, want, m_root);
    if (size) *size = im.size();
    return im;
}

void MiniProvider::prune(const QString &root) {
    const QDateTime limit = QDateTime::currentDateTime().addDays(-60);
    QDir d(root + "/bc/iconos");
    for (const QFileInfo &f : d.entryInfoList({"*.png"}, QDir::Files)) if (f.lastModified() < limit) QFile::remove(f.filePath());
}
