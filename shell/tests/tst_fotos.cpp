// Fotos: índice con caché, favoritos, álbumes, importar, y revelado sin perder el original
#include "../src/imagelab.h"
#include "../src/miniprovider.h"
#include "../src/photoedit.h"
#include "../src/photos.h"
#include "../src/plain.h"
#include <QBuffer>
#include <QElapsedTimer>
#include <QImageReader>
#include <QJSEngine>
#include <QPainter>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QtTest>

// JPEG con EXIF: fecha y orientación
static QByteArray jpegWith(const QImage &im, const QByteArray &date, int orient, bool le = true) {
    QByteArray d; QBuffer b(&d); b.open(QIODevice::WriteOnly); im.save(&b, "jpg", 95);
    QByteArray t = le ? QByteArray("II\x2a\0\x08\0\0\0", 8) : QByteArray("MM\0\x2a\0\0\0\x08", 8);
    auto n16 = [&](int v) { t.append(char(le ? v & 255 : v >> 8)); t.append(char(le ? v >> 8 : v & 255)); };
    auto n32 = [&](int v) { if (le) { n16(v & 65535); n16(v >> 16); } else { n16(v >> 16); n16(v & 65535); } };
    n16(2); n16(0x0112); n16(3); n32(1); n16(orient); n16(0); n16(0x0132); n16(2); n32(20); n32(8 + 2 + 24 + 4); n32(0); t += date + '\0';
    const int len = 2 + 6 + t.size(); QByteArray app("\xFF\xE1", 2); app.append(char(len >> 8)); app.append(char(len & 255)); app += QByteArray("Exif\0\0", 6) + t;
    return d.insert(2, app);
}
static void put(const QString &f, const QByteArray &d) { QDir().mkpath(QFileInfo(f).path()); QFile q(f); QVERIFY(q.open(QIODevice::WriteOnly)); q.write(d); }

class TestFotos : public QObject {
    Q_OBJECT
    QTemporaryDir T; QString P;
    QImage scene(int w = 640, int h = 400) {
        QImage im(w, h, QImage::Format_RGB32); QPainter p(&im); QLinearGradient g(0, 0, w, h); g.setColorAt(0, QColor("#0b2a6b")); g.setColorAt(1, QColor("#e0b070")); p.fillRect(im.rect(), g);
        p.fillRect(0, 0, w / 4, h / 4, Qt::red); p.end(); return im;
    }
private slots:
    void initTestCase() {
        for (const char *k : {"HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"}) qputenv(k, (T.path() + '/' + k).toUtf8());
        QDir().mkpath(T.path() + "/XDG_CONFIG_HOME"); put(T.path() + "/XDG_CONFIG_HOME/user-dirs.dirs", "XDG_PICTURES_DIR=\"$HOME/Imágenes\"\nXDG_VIDEOS_DIR=\"$HOME/Vídeos\"\n");
        P = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation); QVERIFY(P.endsWith("Imágenes"));
        put(P + "/a.jpg", jpegWith(scene(), "2024:03:05 10:20:30", 1)); put(P + "/Viaje/b.jpg", jpegWith(scene(), "2024:03:18 09:00:00", 6)); put(P + "/Viaje/c.jpg", jpegWith(scene(), "2025:12:24 21:00:00", 1, false));
        put(P + "/.oculta/x.jpg", jpegWith(scene(), "2020:01:01 00:00:00", 1)); put(P + "/nota.txt", "no");
    }
    void indice() {
        Photos f; QSignalSpy s(&f, &Photos::loadingChanged); QCOMPARE(f.total(), 0); f.scan(); QTRY_COMPARE(f.total(), 3); QTRY_VERIFY(!f.loading());
        QCOMPARE(f.at(0)["name"].toString(), "a.jpg"); QCOMPARE(f.at(1)["w"].toInt(), 400); QCOMPARE(f.at(1)["h"].toInt(), 640);     // girada por EXIF
        QCOMPARE(f.range(0, 1), "5 – 18 mar 2024"); QCOMPARE(f.range(0, 2), "5 mar 2024 – 24 dic 2025"); QCOMPARE(f.range(2, 2), "24 dic 2025");
        const QVariantList m = f.groups("mes"), y = f.groups("anio"); QCOMPARE(m.size(), 2); QCOMPARE(m[0].toMap()["title"].toString(), "Marzo"); QCOMPARE(m[0].toMap()["count"].toInt(), 2); QCOMPARE(m[1].toMap()["row"].toInt(), 2);
        QCOMPARE(m[0].toMap()["cover"].toString(), P + "/a.jpg"); QCOMPARE(y.size(), 2);
        f.setQuery("marzo viaje"); QCOMPARE(f.count(), 1); f.setQuery("");
        f.setFavorite({P + "/a.jpg"}, true); f.setSection("favoritas"); QCOMPARE(f.count(), 1); f.setSection("todas");
        const QString al = f.newAlbum("Playa", {P + "/a.jpg", P + "/Viaje/c.jpg"}); f.setSection("album:" + al); QCOMPARE(f.count(), 2); f.removeFrom(al, {P + "/a.jpg"}); QCOMPARE(f.count(), 1);
        Photos g; QCOMPARE(g.total(), 3); QCOMPARE(g.albums().size(), 1); QCOMPARE(g.albums()[0].toMap()["name"].toString(), "Playa"); QVERIFY(g.isFavorite(P + "/a.jpg"));      // al reabrir, al momento
        put(P + "/nueva.jpg", jpegWith(scene(), "2026:01:02 03:04:05", 1)); g.scan(); QTRY_COMPARE(g.total(), 4); QCOMPARE(g.rowOf(P + "/nueva.jpg"), 3);
        QFile::remove(P + "/nueva.jpg"); QTRY_COMPARE_WITH_TIMEOUT(g.total(), 3, 4000);         // la vigilancia de carpetas se entera sola
    }
    // Foto del iPhone: la fecha está en un bloque EXIF suelto, lejos del principio del archivo
    void fechaHeic() {
        QByteArray t("MM\0*", 4); t += QByteArray("\0\0\0\x08\0\x01\x01\x32\0\x02\0\0\0\x14\0\0\0\x1a\0\0\0\0", 22); t += QByteArray("2025:07:14 21:03:55", 20);
        const QString p = T.filePath("IMG_1.HEIC"); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(QByteArray(200000, 'x') + "Exif" + QByteArray(2, '\0') + "no" + QByteArray(300, 'y') + QByteArray("Exif\0\0", 6) + t + QByteArray(50000, 'z')); f.close();
        QCOMPARE(ImageLab::takenAt(p), QDateTime(QDate(2025, 7, 14), QTime(21, 3, 55)));
        QFile::remove(p);
    }
    void borrarEsAlMomento() {      // aunque se estén leyendo las carpetas: la foto borrada seguía en la cuadrícula hasta la siguiente lectura
        const QString x = P + "/fuera.jpg"; QFile::copy(P + "/a.jpg", x); Photos f; f.scan(); QTRY_VERIFY(!f.loading()); QTRY_VERIFY(f.rowOf(x) >= 0); const int n = f.total();
        QSignalSpy in(&f, &QAbstractItemModel::rowsInserted); f.scan(); QVERIFY(f.loading()); QFile::remove(x); f.forget({x}); QCOMPARE(f.total(), n - 1); QCOMPARE(f.rowOf(x), -1);
        QTRY_VERIFY_WITH_TIMEOUT(!f.loading(), 4000); QTest::qWait(1200); QTRY_VERIFY(!f.loading()); QCOMPARE(f.rowOf(x), -1); QCOMPARE(in.count(), 0);
        Photos g; QCOMPARE(g.rowOf(x), -1);      // tampoco en la lista guardada
    }
    void importar() {
        const QString dcim = T.path() + "/tarjeta/DCIM/100"; put(dcim + "/IMG_1.jpg", jpegWith(scene(), "2025:07:01 12:00:00", 1)); QFile::copy(P + "/a.jpg", dcim + "/a.jpg");
        Photos f; f.scan(); QTRY_VERIFY(!f.loading()); QSignalSpy s(&f, &Photos::imported); f.importFiles({T.path() + "/tarjeta/DCIM"}); QTRY_COMPARE(s.count(), 1);
        QCOMPARE(s[0][0].toInt(), 1); QCOMPARE(s[0][1].toInt(), 1); QVERIFY(QFileInfo::exists(P + "/2025-07/IMG_1.jpg")); QTRY_COMPARE(f.total(), 4); QDir(P + "/2025-07").removeRecursively();
    }
    void recorteDeQml() {      // lo que manda la pantalla lleva objetos de JavaScript: en otro hilo, leerlos cerraba Fotos
        QJSEngine js; PhotoEdit e; const QVariant c = QVariant::fromValue(js.evaluate("({x:.1,y:.2,w:.5,h:.6})"));
        QVERIFY(c.metaType() == QMetaType::fromType<QJSValue>()); e.set("recorte", c); const QVariant r = e.params().value("recorte");
        QVERIFY(r.metaType() == QMetaType::fromType<QVariantMap>()); QCOMPARE(r.toMap().value("w").toDouble(), .5);
        const QVariantMap m = plain(QVariantMap{{"l", QVariantList{c, 3}}}).toMap(); QVERIFY(m["l"].toList()[0].metaType() == QMetaType::fromType<QVariantMap>());
    }
    void revelado() {
        const QImage a = scene(); QCOMPARE(PhotoEdit::develop(a, {}).convertToFormat(QImage::Format_RGB32), a);
        auto mean = [](const QImage &i) { double s = 0; for (int y = 0; y < i.height(); y += 4) for (int x = 0; x < i.width(); x += 4) s += qGray(i.pixel(x, y)); return s / ((i.width() / 4.0) * (i.height() / 4.0)); };
        QVERIFY(mean(PhotoEdit::develop(a, {{"exposicion", .5}})) > mean(a) + 15); QVERIFY(mean(PhotoEdit::develop(a, {{"exposicion", -.5}})) < mean(a) - 15);
        QVERIFY(mean(PhotoEdit::develop(a, {{"sombras", .8}})) > mean(a) + 3); QVERIFY(mean(PhotoEdit::develop(a, {{"altas", -.8}})) < mean(a) - 3);
        const QImage mono = PhotoEdit::develop(a, {{"filtro", "mono"}}); const QRgb q = mono.pixel(600, 380); QVERIFY(qAbs(qRed(q) - qBlue(q)) < 4);
        const QImage warm = PhotoEdit::develop(a, {{"calidez", .8}}); QVERIFY(qRed(warm.pixel(320, 200)) > qRed(a.pixel(320, 200))); QVERIFY(qBlue(warm.pixel(320, 200)) < qBlue(a.pixel(320, 200)));
        const QImage r = PhotoEdit::develop(a, {{"giro", 1}}); QCOMPARE(r.size(), QSize(400, 640)); QVERIFY(qRed(r.pixel(10, 630)) > 200);          // la esquina roja baja a la izquierda
        const QImage m = PhotoEdit::develop(a, {{"espejo", true}}); QVERIFY(qRed(m.pixel(630, 10)) > 200);
        QCOMPARE(PhotoEdit::develop(a, {{"recorte", QVariantMap{{"x", .5}, {"y", .5}, {"w", .5}, {"h", .25}}}}).size(), QSize(320, 100));
        const QImage lev = PhotoEdit::develop(a, {{"nivel", 10}}); QCOMPARE(lev.size(), a.size()); QVERIFY(lev.pixel(0, 0) != qRgb(0, 0, 0));
        const QVariantMap c = PhotoEdit::constrain({}, 1.6, 1); QVERIFY(qAbs(c["w"].toDouble() * 1.6 - c["h"].toDouble()) < .001); QCOMPARE(c["h"].toDouble(), 1.0);
        QImage dark(300, 200, QImage::Format_RGB32); { QPainter p(&dark); QLinearGradient g(0, 0, 300, 0); g.setColorAt(0, QColor(6, 6, 8)); g.setColorAt(1, QColor(90, 84, 80)); p.fillRect(dark.rect(), g); }
        QVERIFY(PhotoEdit::autoParams(dark)["exposicion"].toDouble() > .2); QVERIFY(mean(PhotoEdit::develop(dark, PhotoEdit::autoParams(dark))) > mean(dark) * 1.4);
        const QImage big = scene(1500, 1000); QElapsedTimer t; t.start(); PhotoEdit::develop(big, {{"exposicion", .2}, {"contraste", .2}, {"intensidad", .3}, {"calidez", .1}}); qInfo("muestra de 1500 px: %lld ms", t.elapsed());
        t.restart(); PhotoEdit::develop(big, {{"exposicion", .2}, {"nitidez", .5}, {"vineta", .4}}); qInfo("con nitidez y viñeta: %lld ms", t.elapsed());
    }
    void guardar() {
        const QString f = P + "/Viaje/b.jpg"; QByteArray orig; { QFile q(f); QVERIFY(q.open(QIODevice::ReadOnly)); orig = q.readAll(); } const QDateTime when = QFileInfo(f).lastModified();
        PhotoEdit e; QSignalSpy o(&e, &PhotoEdit::previewChanged), s(&e, &PhotoEdit::saved), bad(&e, &PhotoEdit::failed); e.open(f); QTRY_VERIFY(e.ready()); QTRY_VERIFY(!e.preview().isEmpty()); QVERIFY(!e.edited());
        QCOMPARE(PhotoEdit::served(e.preview().section('/', 3)).size(), QSize(400, 640));                        // ya girada
        e.set("exposicion", .3); e.commit(); e.set("filtro", "noir"); e.commit(); QVERIFY(e.canUndo()); e.undo(); QVERIFY(!e.params().contains("filtro")); e.redo(); QCOMPARE(e.params()["filtro"].toString(), "noir"); e.undo(); e.rotate(); QVERIFY(e.dirty());
        e.save(); QTRY_COMPARE_WITH_TIMEOUT(s.count(), 1, 8000); QCOMPARE(bad.count(), 0); QVERIFY(!e.dirty()); QVERIFY(PhotoEdit::hasOriginal(f));
        { QImageReader r(f); r.setAutoTransform(true); QCOMPARE(int(r.transformation()), 0); QCOMPARE(r.read().size(), QSize(640, 400)); } QCOMPARE(Photos::read(f).taken, QDateTime(QDate(2024, 3, 18), QTime(9, 0)).toSecsSinceEpoch());   // conserva la fecha
        QVERIFY(qAbs(when.secsTo(QFileInfo(f).lastModified())) <= 2);
        PhotoEdit e2; QSignalSpy s2(&e2, &PhotoEdit::saved); e2.open(f); QTRY_VERIFY(e2.ready()); QVERIFY(e2.edited()); QCOMPARE(e2.params()["exposicion"].toDouble(), .3); QCOMPARE(e2.params()["giro"].toInt(), 1);
        e2.set("contraste", .4); e2.commit(); e2.save(); QTRY_COMPARE_WITH_TIMEOUT(s2.count(), 1, 8000);          // segunda edición: parte del original
        e2.revert(); QTRY_COMPARE(s2.count(), 2); { QFile q(f); QVERIFY(q.open(QIODevice::ReadOnly)); QCOMPARE(q.readAll(), orig); } QVERIFY(!PhotoEdit::hasOriginal(f)); QCOMPARE(QFileInfo(f).lastModified(), when);
        QCOMPARE(QDir(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/fotos/originales").entryList({"*.jpg"}).size(), 0);
        // «Mejorar» pulsado antes de que la foto llegue: se aplica al llegar, no se pierde
        const QString d = P + "/oscura.png"; { QImage im(300, 200, QImage::Format_RGB32); QPainter p(&im); QLinearGradient g(0, 0, 300, 0); g.setColorAt(0, QColor(6, 6, 8)); g.setColorAt(1, QColor(90, 84, 80)); p.fillRect(im.rect(), g); p.end(); QVERIFY(im.save(d)); }
        PhotoEdit e3; e3.open(d); e3.enhance(); QVERIFY(!e3.ready()); QTRY_VERIFY(e3.ready()); QVERIFY(e3.params()["exposicion"].toDouble() > .2); QVERIFY(e3.canUndo()); QFile::remove(d);
        // Cortar el guardado no puede dejar el original perdido: sin permiso de escritura, avisa y todo sigue igual
    }
    void video() {
        if (QStandardPaths::findExecutable("ffmpeg").isEmpty()) QSKIP("sin ffmpeg");
        const QString v = QStandardPaths::writableLocation(QStandardPaths::MoviesLocation) + "/v.mp4"; QDir().mkpath(QFileInfo(v).path());
        QCOMPARE(QProcess::execute("ffmpeg", {"-v", "error", "-f", "lavfi", "-i", "testsrc=s=320x180:d=3", "-metadata", "creation_time=2023-05-06T07:08:09Z", "-y", v}), 0);
        const Photo p = Photos::read(v); QVERIFY(p.video); QCOMPARE(p.secs, 3); QCOMPARE(p.w, 320); QCOMPARE(QDateTime::fromSecsSinceEpoch(p.taken).toUTC().date(), QDate(2023, 5, 6));
        MiniProvider m; QSize z; const QString id = "x/" + QString::fromLatin1(v.toUtf8().toBase64(QByteArray::Base64UrlEncoding)) + "/recorta"; QCOMPARE(m.requestImage(id, &z, QSize(100, 100)).size(), QSize(100, 100));
    }
};
QTEST_GUILESS_MAIN(TestFotos)
#include "tst_fotos.moc"
