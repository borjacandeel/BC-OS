#include "../src/camera.h"
#include "../src/camfx.h"
#include "../src/imagelab.h"
#include "../src/photoedit.h"
#include <QPainter>
#include <QtTest>
#include <cerrno>
#include <linux/videodev2.h>

// Una cámara USB como las de verdad, vista desde V4L2: dos nodos (el segundo, de datos), MJPEG y YUYV, cuatro búferes
class FakeCam : public V4l {
public:
    bool plugged = true, busy = false, denied = false, unplug = false; int streams = 0, light = -1; std::atomic_int served{0};
    v4l2_format fmt{}; QList<QByteArray> mem{4, QByteArray(1280 * 720 * 2 + 4096, 0)}; QList<int> queue; bool on = false; QElapsedTimer t;
    std::atomic_bool flash{false};
    int padded = 0;                                      // filas con relleno, como en muchas placas ARM
    QStringList nodes() override { return plugged ? QStringList{"/dev/video0", "/dev/video1"} : QStringList(); }
    int open(const QByteArray &p) override { if (denied) { errno = EACCES; return -1; } return p.endsWith('1') ? 101 : 100; }
    void close(int) override {}
    void *map(size_t, int, qint64 off) override { return mem[int(off / 4096)].data(); }
    void unmap(void *, size_t) override {}
    int wait(int, int ms) override { if (unplug) return -1; if (!on || queue.isEmpty()) { QThread::msleep(ulong(std::min(ms, 5))); return 0; } QThread::msleep(15); return 1; }
    static QImage white(int w, int h) { QImage i(w, h, QImage::Format_RGB32); i.fill(Qt::white); return i; }
    static QImage scene(int w, int h) { QImage i(w, h, QImage::Format_RGB32); i.fill(QColor(40, 120, 200)); QPainter p(&i); p.fillRect(0, 0, w / 4, h, QColor(220, 40, 40)); return i; }
    int ctl(int fd, unsigned long req, void *arg) override {
        switch (req) {
        case VIDIOC_QUERYCAP: { auto *c = static_cast<v4l2_capability *>(arg); qstrncpy(reinterpret_cast<char *>(c->card), "Cam de prueba: Cam", 32); c->capabilities = V4L2_CAP_DEVICE_CAPS; c->device_caps = V4L2_CAP_STREAMING | (fd == 101 ? V4L2_CAP_META_CAPTURE : V4L2_CAP_VIDEO_CAPTURE); return 0; }
        case VIDIOC_ENUM_FMT: { auto *f = static_cast<v4l2_fmtdesc *>(arg); static const quint32 k[]{V4L2_PIX_FMT_H264, V4L2_PIX_FMT_MJPEG, V4L2_PIX_FMT_YUYV}; if (f->index > 2) break; f->pixelformat = k[f->index]; return 0; }
        case VIDIOC_ENUM_FRAMESIZES: { auto *s = static_cast<v4l2_frmsizeenum *>(arg); if (s->index > 1) break; s->type = V4L2_FRMSIZE_TYPE_DISCRETE; s->discrete.width = s->index ? 640 : 1280; s->discrete.height = s->index ? 480 : 720; return 0; }
        case VIDIOC_ENUM_FRAMEINTERVALS: { auto *i = static_cast<v4l2_frmivalenum *>(arg); if (i->index) break; i->type = V4L2_FRMIVAL_TYPE_DISCRETE; i->discrete = {1, i->pixel_format == V4L2_PIX_FMT_YUYV && i->width == 1280 ? 10u : 30u}; return 0; }
        case VIDIOC_S_FMT: { if (busy) { errno = EBUSY; return -1; } auto *f = static_cast<v4l2_format *>(arg); f->fmt.pix.bytesperline = f->fmt.pix.pixelformat == V4L2_PIX_FMT_YUYV ? f->fmt.pix.width * 2 + quint32(padded) : 0; fmt = *f; return 0; }
        case VIDIOC_S_PARM: return 0;
        case VIDIOC_S_CTRL: light = static_cast<v4l2_control *>(arg)->value; return 0;
        case VIDIOC_REQBUFS: queue.clear(); return 0;
        case VIDIOC_QUERYBUF: { auto *b = static_cast<v4l2_buffer *>(arg); b->length = quint32(mem[int(b->index)].size()); b->m.offset = b->index * 4096; return 0; }
        case VIDIOC_QBUF: queue << int(static_cast<v4l2_buffer *>(arg)->index); return 0;
        case VIDIOC_STREAMON: on = true; ++streams; return 0;
        case VIDIOC_STREAMOFF: on = false; return 0;
        case VIDIOC_DQBUF: {
            auto *b = static_cast<v4l2_buffer *>(arg); if (queue.isEmpty()) { errno = EAGAIN; return -1; }
            b->index = quint32(queue.takeFirst()); const int n = served++; const int w = int(fmt.fmt.pix.width), h = int(fmt.fmt.pix.height); QByteArray d;
            if (n % 20 == 3) { b->flags = V4L2_BUF_FLAG_ERROR; b->bytesused = 10; return 0; }       // de vez en cuando, uno dañado
            if (fmt.fmt.pix.pixelformat == V4L2_PIX_FMT_MJPEG) { QBuffer o(&d); o.open(QIODevice::WriteOnly); (flash ? white(w, h) : scene(w, h)).save(&o, "jpeg", 90); if (n % 20 == 7) d.truncate(200); }
            else for (int y = 0; y < h; ++y) { for (int x = 0; x < w; x += 2) d += x < w / 4 ? QByteArray("\x51\x5a\x51\xf0", 4) : QByteArray("\x6b\xae\x6b\x5a", 4); d += QByteArray(padded, '\0'); }
            memcpy(mem[int(b->index)].data(), d.constData(), size_t(d.size())); b->bytesused = quint32(d.size()); return 0; }
        }
        errno = EINVAL; return -1;
    }
};

class TstCamara : public QObject {
    Q_OBJECT
    QTemporaryDir home;
private slots:
    void initTestCase() { qputenv("HOME", home.path().toUtf8()); qputenv("XDG_CONFIG_HOME", (home.path() + "/c").toUtf8()); qputenv("PATH", (home.path() + "/bin:" + qEnvironmentVariable("PATH")).toUtf8()); QStandardPaths::setTestModeEnabled(false); }

    void elegirFormato() {
        FakeCam c; const auto l = Cam::list(&c); QCOMPARE(l.size(), 1); QCOMPARE(l[0].name, QString("Cam de prueba")); QCOMPARE(l[0].formats.size(), 4);
        const CamFormat f = Cam::best(l[0].formats, {}); QCOMPARE(QSize(f.w, f.h), QSize(1280, 720)); QCOMPARE(f.fourcc, quint32(V4L2_PIX_FMT_MJPEG));      // YUYV a 720p va a 10 por segundo
        const CamFormat g = Cam::best(l[0].formats, {640, 480}); QCOMPARE(g.fourcc, quint32(V4L2_PIX_FMT_YUYV));
        c.denied = true; QVERIFY(Cam::list(&c).value(0).formats.isEmpty());
    }

    void colores() {
        QByteArray d; for (int i = 0; i < 64 * 48 / 2; ++i) d += QByteArray("\x51\x5a\x51\xf0", 4);       // rojo de BT.601
        const QImage im = Cam::decode(reinterpret_cast<const uchar *>(d.constData()), size_t(d.size()), {V4L2_PIX_FMT_YUYV, 64, 48, 30}, 128, {}); QCOMPARE(im.size(), QSize(64, 48));
        const QColor c = im.pixelColor(10, 10); QVERIFY2(c.red() > 245 && c.green() < 12 && c.blue() < 12, qPrintable(c.name()));
        QCOMPARE(Cam::decode(reinterpret_cast<const uchar *>(d.constData()), size_t(d.size()), {V4L2_PIX_FMT_YUYV, 64, 48, 30}, 128, {30, 20}).size(), QSize(32, 24));
        QByteArray n(64 * 48, char(0x51)); for (int i = 0; i < 64 * 24 / 2; ++i) n += QByteArray("\x5a\xf0", 2);
        QVERIFY(Cam::decode(reinterpret_cast<const uchar *>(n.constData()), size_t(n.size()), {V4L2_PIX_FMT_NV12, 64, 48, 30}, 64, {}).pixelColor(40, 40).red() > 245);
        QVERIFY(Cam::decode(reinterpret_cast<const uchar *>(n.constData()), 100, {V4L2_PIX_FMT_NV12, 64, 48, 30}, 64, {}).isNull());      // corto: nada, y sin leer de más
    }

    void efectos() {
        const QImage a = FakeCam::scene(320, 180);
        for (const QString &e : CamFx::all()) { const QImage b = CamFx::apply(a, e); QCOMPARE(b.size(), a.size()); if (e.isEmpty()) QCOMPARE(b, a); else QVERIFY2(b != a, qPrintable(e)); }
        const QImage m = CamFx::apply(a, "mono"); const QColor c = m.pixelColor(200, 90); QVERIFY(std::abs(c.red() - c.green()) < 6 && std::abs(c.green() - c.blue()) < 6);
        const QImage e = CamFx::apply(a, "espejo"); QVERIFY(qAbs(qRed(e.pixel(10, 90)) - qRed(e.pixel(309, 90))) < 3);
        // «Mono» tiene que ser el mismo de Fotos
        const QImage f = PhotoEdit::develop(a, {{"filtro", "mono"}, {"fuerza", 1.0}}, false); QVERIFY(std::abs(qRed(f.pixel(200, 90)) - c.red()) <= 4);
        // Velocidad: 720p tiene que sobrar para 30 por segundo
        const QImage big = FakeCam::scene(1280, 720); for (const QString &x : {QString("noir"), QString("remolino")}) { CamFx::apply(big, x); QElapsedTimer t; t.start(); for (int i = 0; i < 10; ++i) CamFx::apply(big, x); qInfo() << x << t.elapsed() / 10.0 << "ms a 720p"; }
    }

    void codigos() {
        QCOMPARE(Cam::meaning("https://ejemplo.es/a?b=1").value("kind").toString(), QString("web")); QCOMPARE(Cam::meaning("ejemplo.es").value("url").toString(), QString("https://ejemplo.es"));
        const auto w = Cam::meaning("WIFI:T:WPA;S:Mi\\;casa;P:cla\\:ve;;"); QCOMPARE(w.value("ssid").toString(), QString("Mi;casa")); QCOMPARE(w.value("password").toString(), QString("cla:ve"));
        QCOMPARE(Cam::meaning("otpauth://totp/A:b?secret=JBSWY3DPEHPK3PXP").value("kind").toString(), QString("codigo")); QCOMPARE(Cam::meaning("hola que tal").value("kind").toString(), QString("texto"));
    }

    void fotoYDatos() {
        FakeCam fake; V4l::use(&fake); Camera c; QSignalSpy taken(&c, &Camera::taken), counted(&c, &Camera::counted), frames(&c, &Camera::frame); c.start();
        QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 5000); QCOMPARE(c.live(), QSize(1280, 720)); QCOMPARE(fake.light == 1 || fake.light == 2, true);
        QTRY_VERIFY_WITH_TIMEOUT(frames.size() > 0, 3000); QVERIFY(!c.take().isNull()); c.shoot(); QTRY_COMPARE_WITH_TIMEOUT(taken.size(), 1, 6000); const QString p = taken[0][0].toString(); QVERIFY(p.contains("/Cámara/")); const QImage im(p); QCOMPARE(im.size(), QSize(1280, 720));
        QVERIFY(qRed(im.pixel(1240, 300)) > 180 && qRed(im.pixel(20, 300)) < 80);            // como en un espejo
        QVERIFY2(std::abs(ImageLab::takenAt(p).secsTo(QDateTime::currentDateTime())) < 60, qPrintable(ImageLab::takenAt(p).toString()));
        for (int i = 0; i < 4; ++i) c.shoot(4);
        QTRY_COMPARE_WITH_TIMEOUT(taken.size(), 2, 9000); QCOMPARE(counted.size(), 4); QVERIFY(QImage(taken[1][0].toString()).width() > 2560);
        c.stop(); QCOMPARE(c.state(), QString("apagada")); V4l::use(new V4l);
    }

    void vueltaTrasDesenchufar() {
        FakeCam fake; V4l::use(&fake); Camera c; c.start(); QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 5000);
        fake.unplug = true; fake.plugged = false; QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("sin-camara"), 6000);
        fake.unplug = false; fake.plugged = true; QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 6000);
        c.stop(); fake.busy = true; c.start(); QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("ocupada"), 5000); c.stop(); V4l::use(new V4l);
    }

    void filasConRelleno() {
        FakeCam fake; fake.padded = 64; V4l::use(&fake); Camera c; c.setSize("640x480"); c.start(); QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 5000);
        QSignalSpy frames(&c, &Camera::frame); QTRY_VERIFY_WITH_TIMEOUT(frames.size() > 0, 5000); const QImage im = c.take(); QCOMPARE(im.size(), QSize(640, 480)); for (int y : {5, 240, 470}) QVERIFY(qRed(im.pixel(620, y)) > 200 && qRed(im.pixel(200, y)) < 100);
        c.setSize(""); c.stop(); V4l::use(new V4l);
    }

    void video_data() { QTest::addColumn<QString>("efecto"); QTest::addColumn<QString>("tamano"); QTest::newRow("directo") << "" << ""; QTest::newRow("con efecto") << "noir" << ""; QTest::newRow("sin comprimir") << "" << "640x480"; }
    void video() {
        if (QStandardPaths::findExecutable("ffmpeg").isEmpty() || QStandardPaths::findExecutable("ffprobe").isEmpty()) QSKIP("falta ffmpeg");
        QFETCH(QString, efecto); QFETCH(QString, tamano);
        FakeCam fake; if (!tamano.isEmpty()) fake.padded = 32; V4l::use(&fake); Camera c; c.setMic(false); c.setEffect(efecto); c.setSize(tamano); QSignalSpy taken(&c, &Camera::taken), failed(&c, &Camera::failed); c.start(); QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 5000);
        c.record(); QVERIFY(c.recording()); QTest::qWait(2200); c.finish(); QTRY_VERIFY_WITH_TIMEOUT(taken.size() + failed.size() == 1, 20000); QCOMPARE(failed.size(), 0); QVERIFY(!c.recording());
        const QString p = taken[0][0].toString(); QProcess f; f.start("ffprobe", {"-v", "error", "-show_entries", "stream=codec_name,width,height,pix_fmt,nb_frames:format=duration", "-of", "json", p}); f.waitForFinished();
        const QJsonObject o = QJsonDocument::fromJson(f.readAllStandardOutput()).object(), s = o["streams"].toArray().at(0).toObject(); const double secs = o["format"].toObject()["duration"].toString().toDouble();
        QCOMPARE(s["codec_name"].toString(), QString("h264")); QCOMPARE(s["pix_fmt"].toString(), QString("yuv420p")); QCOMPARE(s["width"].toInt(), tamano.isEmpty() ? 1280 : 640); QVERIFY2(secs > 1.4 && secs < 3.2, qPrintable(QString::number(secs))); QVERIFY2(s["nb_frames"].toString().toInt() > 20, qPrintable(s["nb_frames"].toString()));
        QProcess g; g.start("ffmpeg", {"-v", "error", "-y", "-i", p, "-frames:v", "1", home.path() + "/v.png"}); g.waitForFinished(); const QImage im(home.path() + "/v.png"); const QRgb r = im.pixel(im.width() - 20, 100), l = im.pixel(100, 100); if (efecto.isEmpty()) QVERIFY2(qRed(r) > qRed(l) + 100, qPrintable(QColor(r).name() + " " + QColor(l).name())); else QVERIFY(std::abs(qRed(r) - qBlue(r)) < 8 && std::abs(qRed(l) - qBlue(l)) < 8);
        c.setSize(""); c.setEffect(""); c.stop(); V4l::use(new V4l);
    }

    // Imagen y sonido a la vez (BC_SONIDO=1, con un servidor de sonido cuyo micrófono oiga lo que suena): un destello y un pitido
    void sincronia() {
        if (qEnvironmentVariableIsEmpty("BC_SONIDO")) QSKIP("solo con BC_SONIDO");
        FakeCam fake; V4l::use(&fake); Camera c; c.setMic(true); QSignalSpy taken(&c, &Camera::taken); c.start(); QTRY_COMPARE_WITH_TIMEOUT(c.state(), QString("viva"), 5000);
        const QString wav = home.path() + "/p.wav"; QProcess::execute("ffmpeg", {"-v", "error", "-y", "-f", "lavfi", "-i", "sine=f=1000:d=0.4", "-ar", "48000", wav});
        c.record(); QTest::qWait(2500); QProcess p; p.start("paplay", {"--latency-msec=20", wav}); fake.flash = true; QTest::qWait(400); fake.flash = false; QTest::qWait(1500); c.finish(); QTRY_COMPARE_WITH_TIMEOUT(taken.size(), 1, 20000); c.stop(); V4l::use(new V4l);
        QProcess f; f.start("ffmpeg", {"-hide_banner", "-i", taken[0][0].toString(), "-vf", "negate,blackdetect=d=0.1:pix_th=0.15", "-af", "silencedetect=n=-30dB:d=0.3", "-f", "null", "-"}); f.waitForFinished(); const QString out = QString::fromUtf8(f.readAllStandardError());
        const double v = QRegularExpression("black_start:([\\d.]+)").match(out).captured(1).toDouble(), a = QRegularExpression("silence_end: ([\\d.]+)").match(out).captured(1).toDouble(); qInfo() << "destello" << v << "pitido" << a << "diferencia" << (a - v) * 1000 << "ms";
        QVERIFY2(v > 1 && a > 1 && std::abs(a - v) < .12, qPrintable(out));
    }
};
QTEST_GUILESS_MAIN(TstCamara)
#include "tst_camara.moc"
