#include "telon.h"
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QProcess>
#include <QScreen>
#include <QtMath>

QString Telon::tool() { return qEnvironmentVariable("BC_TELON_TOOL", "/usr/lib/bc/bc-telon"); }

// Decodifica el fondo YA al tamaño de la pantalla (QImageReader escala al decodificar: un JPEG de 6K no se carga
// entero) y lo recorta como sway «fill».
QImage Telon::cover(const QString &path, int sw, int sh) {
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

bool Telon::write(const QString &path, const QString &wallpaper) {
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) return false;
    const QList<QScreen *> screens = QGuiApplication::screens();
    const auto u32 = [&f](quint32 v) { return f.write(reinterpret_cast<const char *>(&v), 4) == 4; };
    bool ok = f.write("BCTELON1", 8) == 8 && u32(quint32(screens.size()));
    for (QScreen *s : screens) {
        const QSize px(qRound(s->geometry().width() * s->devicePixelRatio()), qRound(s->geometry().height() * s->devicePixelRatio()));
        QImage img = cover(wallpaper, px.width(), px.height()).convertToFormat(QImage::Format_RGB32);
        if (img.isNull()) { ok = false; break; }
        ok = ok && f.write(s->name().toUtf8().left(31).leftJustified(32, '\0')) == 32 && u32(quint32(img.width())) && u32(quint32(img.height()));
        for (int y = 0; ok && y < img.height(); ++y) ok = f.write(reinterpret_cast<const char *>(img.constScanLine(y)), img.width() * 4) == img.width() * 4;
    }
    f.close();
    if (!ok) QFile::remove(path);
    return ok;
}

QString Telon::prepare(const QString &wallpaper) {
    const QString img = QDir(qEnvironmentVariable("XDG_RUNTIME_DIR", QDir::tempPath())).filePath("bc-telon.img");
    return !wallpaper.isEmpty() && write(img, wallpaper) ? img : QString();
}

bool Telon::hold(const QString &wallpaper) {
    const QString img = prepare(wallpaper);
    QProcess p;
    p.start(tool(), {"sujeta", img});
    const bool ok = p.waitForFinished(4000) && p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0;
    if (!img.isEmpty()) QFile::remove(img);
    return ok;
}
