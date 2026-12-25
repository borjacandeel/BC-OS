#include "peek.h"
#include "filebrowser.h"
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QImageReader>
#include <QLocale>
#include <QMimeDatabase>
#include <QPainter>
#include <QPointer>
#include <QStandardPaths>
#include <QThreadPool>

// Salida de un programa auxiliar, con tope de tiempo. Sin intérprete de órdenes: la ruta va como argumento
static QByteArray run(const QString &exe, const QStringList &args, int ms = 8000) {
    const QString p = QStandardPaths::findExecutable(exe);
    if (p.isEmpty()) return {};
    QProcess pr;
    pr.setStandardErrorFile(QProcess::nullDevice());
    pr.start(p, args, QIODevice::ReadOnly);
    if (!pr.waitForFinished(ms)) { pr.kill(); pr.waitForFinished(500); return {}; }
    return pr.exitCode() == 0 ? pr.readAllStandardOutput() : QByteArray();
}

QVariantMap Peek::read(const QString &path) {
    const QFileInfo fi(path);
    if (!fi.exists()) return {{"path", path}, {"kind", ""}};
    const QMimeType mt = QMimeDatabase().mimeTypeForFile(fi);
    const QString mime = mt.name();
    QString kind = FileBrowser::kindFor(fi);
    if (kind == "archivo" && mt.inherits("text/plain")) kind = "texto";        // sin extensión: README, .conf…
    if (mime.startsWith("video/")) kind = "video";
    else if (mime.startsWith("audio/")) kind = "audio";
    const QLocale l;
    QVariantMap r{{"path", fi.absoluteFilePath()}, {"name", fi.fileName()}, {"kind", kind}, {"w", 0}, {"h", 0}, {"pages", 0},
                  {"modified", QString("%1, %2").arg(l.toString(fi.lastModified().date(), QLocale::LongFormat), l.toString(fi.lastModified().time(), QLocale::ShortFormat))}};
    qint64 bytes = fi.size();
    if (kind == "carpeta") {
        r["items"] = int(QDir(path).entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size());
        bytes = 0;
        QElapsedTimer t; t.start();                                            // carpetas enormes: lo que dé tiempo a sumar
        QDirIterator it(path, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (it.hasNext() && t.elapsed() < 1500) { it.next(); bytes += it.fileInfo().size(); }
        r["partial"] = it.hasNext();
    } else if (kind == "imagen") {
        QImageReader im(path);
        QSize s = im.size();
        if (im.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
        r["w"] = s.width(); r["h"] = s.height();
        if (!im.canRead()) r["kind"] = "archivo";
    } else if (kind == "pdf") {
        for (const QByteArray &ln : run("pdfinfo", {fi.absoluteFilePath()}).split('\n')) {
            if (ln.startsWith("Pages:")) r["pages"] = ln.mid(6).trimmed().toInt();
            if (ln.startsWith("Page size:")) { const auto p = ln.mid(10).simplified().split(' '); r["w"] = int(p.value(0).toDouble()); r["h"] = int(p.value(2).toDouble()); }
        }
        if (r["pages"].toInt() == 0) r["kind"] = "archivo";                    // dañado, con contraseña o sin poppler
    } else if (kind == "video") {
        const auto p = run("ffprobe", {"-v", "error", "-protocol_whitelist", "file", "-select_streams", "v:0", "-show_entries", "stream=width,height:format=duration",
                                       "-of", "csv=p=0", "file:" + fi.absoluteFilePath()}).simplified().replace(' ', ',').split(',');
        r["w"] = p.value(0).toInt(); r["h"] = p.value(1).toInt();
        r["duration"] = p.value(2).toDouble();
        if (r["w"].toInt() == 0) r["kind"] = "archivo";
    } else if (kind == "texto" || kind == "codigo") {
        QFile f(path);
        if (f.open(QIODevice::ReadOnly)) {
            QByteArray d = f.read(200000);
            if (!f.atEnd()) d.truncate(d.lastIndexOf('\n') + 1 ? d.lastIndexOf('\n') : d.size());
            if (d.contains('\0')) r["kind"] = "archivo"; else r["text"] = QString::fromUtf8(d);
        }
    }
    r["size"] = l.formattedDataSize(bytes, 1, QLocale::DataSizeSIFormat);
    r["mime"] = FileBrowser::classText(fi);
    return r;
}
void Peek::load(const QString &path) {
    QPointer<Peek> me(this);
    QThreadPool::globalInstance()->start([me, path] {
        const QVariantMap r = read(path);
        QMetaObject::invokeMethod(qApp, [me, r] { if (me) emit me->loaded(r); }, Qt::QueuedConnection);
    });
}
static QString b64(const QString &p) { return QString::fromLatin1(p.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)); }
QString Peek::page(const QString &path, int n) { return QStringLiteral("image://vista/pdf/%1/%2").arg(n).arg(b64(path)); }
QString Peek::image(const QString &path, qreal r, qint64 stamp) { return QStringLiteral("image://vista/imagen/%1/%2").arg(int(r * 100000)).arg(b64(path)) + (stamp ? QStringLiteral("/%1").arg(stamp) : QString()); }
QString Peek::frame(const QString &path) { return QStringLiteral("image://vista/video/0/%1").arg(b64(path)); }

void Peek::play(const QString &path) {
    stop();
    const QString mpv = QStandardPaths::findExecutable("mpv");
    if (mpv.isEmpty()) return;
    m_player = new QProcess(this);
    connect(m_player, qOverload<int, QProcess::ExitStatus>(&QProcess::finished), this, [this, p = m_player] { p->deleteLater(); if (p == m_player) { m_player = nullptr; m_playing.clear(); emit playingChanged(); } });
    m_player->start(mpv, {"--no-video", "--no-config", "--really-quiet", "--no-terminal", "--", path});
    m_playing = path; emit playingChanged();
}
void Peek::stop() {
    if (!m_player) return;
    QProcess *p = m_player;
    m_player = nullptr; m_playing.clear();
    p->terminate();
    emit playingChanged();
}

QImage PeekProvider::requestImage(const QString &id, QSize *size, const QSize &req) {
    const QString kind = id.section('/', 0, 0), path = QString::fromUtf8(QByteArray::fromBase64(id.section('/', 2, 2).toLatin1(), QByteArray::Base64UrlEncoding));
    const int n = id.section('/', 1, 1).toInt(), w = qBound(64, req.width() > 0 ? req.width() : 1200, 2400);
    QImage im;
    if (path.startsWith('/')) {
        if (kind == "imagen") {
            QImageReader r(path);
            r.setAutoTransform(true);
            const QSize full = r.size(), box(w, qBound(64, req.height() > 0 ? req.height() : 1200, 2400));
            const bool turned = r.transformation() & QImageIOHandler::TransformationRotate90;
            const QSize s = full.scaled(turned ? box.transposed() : box, Qt::KeepAspectRatio);
            if (full.isValid() && (s.width() < full.width() || path.endsWith(".svg", Qt::CaseInsensitive))) r.setScaledSize(s);
            im = r.read();
            if (n > 0 && !im.isNull()) {               // esquinas redondeadas ya en la imagen: sin máscaras al dibujar
                QImage out(im.size(), QImage::Format_ARGB32_Premultiplied);
                out.fill(Qt::transparent);
                QPainter p(&out);
                p.setRenderHint(QPainter::Antialiasing);
                p.setPen(Qt::NoPen);
                p.setBrush(QBrush(im));
                const double rr = n / 100000.0 * im.width();
                p.drawRoundedRect(QRectF(QPointF(0, 0), QSizeF(im.size())), rr, rr);
                p.end();
                im = out;
            }
        } else if (kind == "pdf" && n > 0)
            im.loadFromData(run("pdftoppm", {"-f", QString::number(n), "-l", QString::number(n), "-scale-to-x", QString::number(w), "-scale-to-y", "-1", "-singlefile", path}, 12000));
        else if (kind == "video")
            for (const char *at : {"3", "0"}) {      // a los 3 s suele haber imagen; si dura menos, el primero
                im.loadFromData(run("ffmpeg", {"-v", "error", "-protocol_whitelist", "file,pipe", "-ss", at, "-i", "file:" + path, "-frames:v", "1", "-vf", QString("scale='min(%1,iw)':-2").arg(w),
                                               "-f", "image2pipe", "-c:v", "bmp", "-"}, 12000));
                if (!im.isNull()) break;
            }
    }
    if (size) *size = im.size();
    return im;
}
