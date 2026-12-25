#include "camera.h"
#include "camfx.h"
#include "photoedit.h"
#include <QBuffer>
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileSystemWatcher>
#include <QImageReader>
#include <QLocale>
#include <QPainter>
#include <QProcess>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QSGImageNode>
#include <QSettings>
#include <QStandardPaths>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>
#include <cerrno>
#include <csignal>
#include <cstring>
#include <dlfcn.h>
#include <fcntl.h>
#include <linux/videodev2.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

// ---- El núcleo ------------------------------------------------------------------------------------------------------
QStringList V4l::nodes() {
    QStringList l = QDir("/dev").entryList({"video*"}, QDir::System);
    std::sort(l.begin(), l.end(), [](const QString &a, const QString &b) { return a.mid(5).toInt() < b.mid(5).toInt(); });
    for (QString &n : l) n.prepend("/dev/");
    return l;
}
int V4l::open(const QByteArray &path) { return ::open(path.constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC); }
void V4l::close(int fd) { ::close(fd); }
int V4l::ctl(int fd, unsigned long req, void *arg) { int r; do r = ::ioctl(fd, req, arg); while (r < 0 && errno == EINTR); return r; }
void *V4l::map(size_t len, int fd, qint64 off) { void *p = ::mmap(nullptr, len, PROT_READ | PROT_WRITE, MAP_SHARED, fd, off); return p == MAP_FAILED ? nullptr : p; }
void V4l::unmap(void *p, size_t len) { ::munmap(p, len); }
int V4l::wait(int fd, int ms) { pollfd p{fd, POLLIN, 0}; const int r = ::poll(&p, 1, ms); return r > 0 && (p.revents & (POLLERR | POLLHUP | POLLNVAL)) && !(p.revents & POLLIN) ? -1 : r; }
V4l *V4l::use(V4l *other) { static V4l real; static V4l *now = &real; if (other) now = other; return now; }

// ---- Formatos ---------------------------------------------------------------------------------------------------------
static bool knows(quint32 f) { return f == V4L2_PIX_FMT_MJPEG || f == V4L2_PIX_FMT_JPEG || f == V4L2_PIX_FMT_YUYV || f == V4L2_PIX_FMT_UYVY || f == V4L2_PIX_FMT_NV12 || f == V4L2_PIX_FMT_GREY; }
static bool packed(quint32 f) { return f == V4L2_PIX_FMT_MJPEG || f == V4L2_PIX_FMT_JPEG; }

QList<CamDevice> Cam::list(V4l *v) {
    QList<CamDevice> out;
    for (const QString &path : v->nodes()) {
        const int fd = v->open(QFile::encodeName(path)); if (fd < 0) { if (errno == EACCES) out << CamDevice{path, {}, {}}; continue; }
        v4l2_capability cap{}; CamDevice d; d.path = path;
        const bool ok = v->ctl(fd, VIDIOC_QUERYCAP, &cap) == 0; const quint32 caps = cap.capabilities & V4L2_CAP_DEVICE_CAPS ? cap.device_caps : cap.capabilities;
        if (ok && caps & V4L2_CAP_VIDEO_CAPTURE && caps & V4L2_CAP_STREAMING) {
            d.name = QString::fromUtf8(reinterpret_cast<const char *>(cap.card), int(strnlen(reinterpret_cast<const char *>(cap.card), sizeof cap.card))).section(':', 0, 0).trimmed();
            for (v4l2_fmtdesc f{}; f.type = V4L2_BUF_TYPE_VIDEO_CAPTURE, v->ctl(fd, VIDIOC_ENUM_FMT, &f) == 0; ++f.index) {
                if (!knows(f.pixelformat)) continue;
                const auto fps = [&](int w, int h) {
                    double best = 0; v4l2_frmivalenum i{}; i.pixel_format = f.pixelformat; i.width = w; i.height = h;
                    for (; v->ctl(fd, VIDIOC_ENUM_FRAMEINTERVALS, &i) == 0; ++i.index) { const v4l2_fract &t = i.type == V4L2_FRMIVAL_TYPE_DISCRETE ? i.discrete : i.stepwise.min; if (t.numerator) best = std::max(best, double(t.denominator) / t.numerator); if (i.type != V4L2_FRMIVAL_TYPE_DISCRETE) break; }
                    return best > 0 ? best : 30;
                };
                v4l2_frmsizeenum s{}; s.pixel_format = f.pixelformat; bool any = false;
                for (; v->ctl(fd, VIDIOC_ENUM_FRAMESIZES, &s) == 0; ++s.index) {
                    any = true;
                    if (s.type == V4L2_FRMSIZE_TYPE_DISCRETE) { d.formats << CamFormat{f.pixelformat, int(s.discrete.width), int(s.discrete.height), fps(int(s.discrete.width), int(s.discrete.height))}; continue; }
                    for (const QSize &z : {QSize(1920, 1080), QSize(1280, 720), QSize(640, 480)}) if (quint32(z.width()) <= s.stepwise.max_width && quint32(z.height()) <= s.stepwise.max_height && quint32(z.width()) >= s.stepwise.min_width) d.formats << CamFormat{f.pixelformat, z.width(), z.height(), fps(z.width(), z.height())};
                    break;
                }
                if (!any) d.formats << CamFormat{f.pixelformat, 640, 480, 30};
            }
        }
        v->close(fd);
        if (!d.formats.isEmpty()) out << d;
    }
    // Las de infrarrojos (solo grises) al final; y dos iguales, numeradas
    const auto grey = [](const CamDevice &d) { return !d.formats.isEmpty() && std::all_of(d.formats.begin(), d.formats.end(), [](const CamFormat &f) { return f.fourcc == V4L2_PIX_FMT_GREY; }); };
    std::stable_sort(out.begin(), out.end(), [&](const CamDevice &a, const CamDevice &b) { return int(grey(a)) + 2 * a.formats.isEmpty() < int(grey(b)) + 2 * b.formats.isEmpty(); });
    QHash<QString, int> seen; for (CamDevice &d : out) if (const int n = ++seen[d.name]; n > 1) d.name += QStringLiteral(" %1").arg(n);
    return out;
}

// La más grande hasta 1080p que vaya fluida; a igualdad, la que no hay que descomprimir
CamFormat Cam::best(const QList<CamFormat> &all, const QSize &want) {
    CamFormat out; double top = -1;
    for (const CamFormat &f : all) {
        if (want.isValid() && QSize(f.w, f.h) != want) continue;
        const double area = double(f.w) * f.h; if (!want.isValid() && area > 1920.0 * 1088) continue;
        double s = area * std::pow(std::min(f.fps, 30.0) / 30, 1.5); if (f.fourcc == V4L2_PIX_FMT_GREY) s *= .01; else if (!packed(f.fourcc)) s *= 1.02;
        if (s > top) { top = s; out = f; }
    }
    return out.w ? out : want.isValid() ? best(all, {}) : all.value(0);
}

namespace {
inline quint32 rgb(int y, int u, int v) {                 // BT.601 de vídeo, en enteros
    const int c = 298 * (y - 16) + 128, d = u - 128, e = v - 128;
    const auto k = [](int x) { return quint32(qBound(0, x >> 8, 255)); };
    return 0xff000000u | k(c + 409 * e) << 16 | k(c - 100 * d - 208 * e) << 8 | k(c + 516 * d);
}
}
QImage Cam::decode(const uchar *data, size_t len, const CamFormat &f, int stride, const QSize &fit) {
    // Se reduce ya al leer (a la mitad o a la cuarta parte) mientras siga sobrando para la ventana
    int cut = 1; if (!fit.isEmpty()) while (cut < 4 && f.w / (cut * 2) >= fit.width() && f.h / (cut * 2) >= fit.height()) cut *= 2;
    if (packed(f.fourcc)) {
        QByteArray raw = QByteArray::fromRawData(reinterpret_cast<const char *>(data), qsizetype(len)); QBuffer b(&raw); b.open(QIODevice::ReadOnly);
        QImageReader r(&b, "jpeg"); if (cut > 1) { const QSize s = r.size(); if (s.isValid()) r.setScaledSize({(s.width() + cut - 1) / cut, (s.height() + cut - 1) / cut}); r.setQuality(40); }
        const QImage im = r.read(); return im.isNull() || im.format() == QImage::Format_RGB32 ? im : im.convertToFormat(QImage::Format_RGB32);
    }
    const bool nv = f.fourcc == V4L2_PIX_FMT_NV12, grey = f.fourcc == V4L2_PIX_FMT_GREY; if (!stride) stride = nv || grey ? f.w : f.w * 2;
    if (len < size_t(stride) * f.h * (nv ? 3 : 2) / 2 || (!nv && !grey && len < size_t(stride) * f.h)) return {};
    const int w = f.w / cut & ~1, h = f.h / cut; QImage out(w, h, QImage::Format_RGB32); auto *bits = out.bits(); const int bpl = out.bytesPerLine();
    const int y0 = f.fourcc == V4L2_PIX_FMT_UYVY ? 1 : 0, u0 = y0 ? 0 : 1, v0 = u0 + 2;
    CamFx::rows(h, [&](int from, int to) {
        for (int y = from; y < to; ++y) {
            const uchar *s = data + size_t(y) * cut * stride; auto *o = reinterpret_cast<quint32 *>(bits + size_t(y) * bpl);
            if (grey) { for (int x = 0; x < w; ++x) { const quint32 g = s[x * cut]; o[x] = 0xff000000u | g * 0x010101u; } }
            else if (nv) { const uchar *c = data + size_t(stride) * f.h + size_t(y * cut / 2) * stride; for (int x = 0; x < w; ++x) { const int X = x * cut, k = X & ~1; o[x] = rgb(s[X], c[k], c[k + 1]); } }
            else for (int x = 0; x < w; ++x) { const int X = x * cut, k = (X & ~1) * 2; o[x] = rgb(s[X * 2 + y0], s[k + u0], s[k + v0]); }
        }
    });
    return out;
}

QStringList Cam::encoder(const CamFormat &in, bool raw, bool flip, const QString &mic, const QString &out, int cores) {
    QStringList a{"-hide_banner", "-loglevel", "error", "-nostats", "-nostdin", "-y", "-thread_queue_size", "64", "-analyzeduration", "0", "-probesize", "4M", "-f", "matroska", "-i", "pipe:0"};
    Q_UNUSED(in) Q_UNUSED(raw)
    if (!mic.isEmpty()) a << "-isync" << "0" << "-thread_queue_size" << "1024" << "-f" << "pulse" << "-i" << mic << "-map" << "0:v" << "-map" << "1:a" << "-c:a" << "aac" << "-b:a" << "160k" << "-af" << "aresample=async=1000";
    a << "-vf" << QString(flip ? "hflip," : "") + "scale=trunc(iw/2)*2:trunc(ih/2)*2:out_range=tv,format=yuv420p" << "-fps_mode" << "vfr" << "-enc_time_base" << "1:90000"
      << "-c:v" << "libx264" << "-preset" << (cores <= 2 ? "ultrafast" : cores <= 4 ? "superfast" : "veryfast") << "-crf" << "20" << "-g" << "60" << "-movflags" << "+faststart" << "-f" << "mp4" << out;
    return a;
}

static QByteArray element(quint32 id, const QByteArray &body, bool open = false) {
    QByteArray o; for (int s = 24; s >= 0; s -= 8) if (id >> s) o += char(id >> s & 255);
    if (open) return o + QByteArray("\x01\xff\xff\xff\xff\xff\xff\xff", 8) + body;
    const quint64 n = quint64(body.size()); o += '\x01'; for (int s = 48; s >= 0; s -= 8) o += char(n >> s & 255); return o + body;
}
static QByteArray number(quint32 id, quint64 v) { QByteArray b; int s = 56; while (s > 0 && !(v >> s)) s -= 8; for (; s >= 0; s -= 8) b += char(v >> s & 255); return element(id, b); }
QByteArray Cam::wrapStart(const CamFormat &f, bool raw) {
    const bool jpeg = !raw && packed(f.fourcc); QByteArray video = number(0xb0, quint64(f.w)) + number(0xba, quint64(f.h));
    if (!jpeg) video += element(0x2eb524, raw ? QByteArray("BGR\0", 4) : f.fourcc == V4L2_PIX_FMT_NV12 ? "NV12" : f.fourcc == V4L2_PIX_FMT_UYVY ? "UYVY" : f.fourcc == V4L2_PIX_FMT_GREY ? "Y800" : "YUY2");
    const QByteArray track = number(0xd7, 1) + number(0x73c5, 1) + number(0x83, 1) + number(0x9c, 0) + element(0x86, jpeg ? "V_MJPEG" : "V_UNCOMPRESSED") + element(0xe0, video);
    return element(0x1a45dfa3, number(0x4286, 1) + number(0x42f7, 1) + number(0x42f2, 4) + number(0x42f3, 8) + element(0x4282, "matroska") + number(0x4287, 2) + number(0x4285, 2))
         + element(0x18538067, element(0x1549a966, number(0x2ad7b1, 1000000) + element(0x4d80, "BC OS") + element(0x5741, "BC OS")) + element(0x1654ae6b, element(0xae, track)), true);
}
QByteArray Cam::wrap(const QByteArray &frame, qint64 ms) { return element(0x1f43b675, number(0xe7, quint64(ms)) + element(0xa3, QByteArray("\x81\0\0\x80", 4) + frame)); }

QByteArray Cam::exif(const QDateTime &when, const QString &model) {
    // TIFF mínimo: marca, modelo, orientación y fecha con su diferencia horaria
    const QByteArray date = when.toString("yyyy:MM:dd HH:mm:ss").toLatin1() + '\0', make("BC OS\0", 6), mod = model.toLatin1().left(60) + '\0';
    const int off = when.offsetFromUtc() / 60; const QByteArray zone = QStringLiteral("%1%2:%3").arg(off < 0 ? '-' : '+').arg(std::abs(off) / 60, 2, 10, QChar('0')).arg(std::abs(off) % 60, 2, 10, QChar('0')).toLatin1() + '\0';
    QByteArray t("II*\0\x08\0\0\0", 8), tail;
    const auto u16 = [](QByteArray &b, int v) { b += char(v & 255); b += char(v >> 8 & 255); }; const auto u32 = [&](QByteArray &b, quint32 v) { u16(b, int(v & 0xffff)); u16(b, int(v >> 16)); };
    struct Tag { int id, type; QByteArray text; quint32 value; };
    const auto dir = [&](const QList<Tag> &tags, int at) {     // a partir de `at`: el directorio y, detrás, los textos
        const int end = at + 2 + int(tags.size()) * 12 + 4; QByteArray d, x; u16(d, int(tags.size()));
        for (const Tag &g : tags) { u16(d, g.id); u16(d, g.type); u32(d, g.type == 2 ? quint32(g.text.size()) : 1); if (g.type == 2 && g.text.size() > 4) { u32(d, quint32(end + x.size())); x += g.text; if (x.size() & 1) x += '\0'; } else if (g.type == 2) d += g.text.leftJustified(4, '\0'); else u32(d, g.value); }
        u32(d, 0); return d + x;
    };
    const auto first = [&](quint32 sub) { return dir({{0x10f, 2, make, 0}, {0x110, 2, mod, 0}, {0x112, 3, {}, 1}, {0x132, 2, date, 0}, {0x8769, 4, {}, sub}}, 8); };
    const QByteArray a = first(quint32(8 + first(0).size())); t += a; t += dir({{0x9003, 2, date, 0}, {0x9004, 2, date, 0}, {0x9011, 2, zone, 0}}, int(t.size()));
    QByteArray out("\xff\xe1", 2); const int n = int(t.size()) + 8; out += char(n >> 8); out += char(n & 255); out += QByteArray("Exif\0\0", 6); return out + t;
}

QVariantMap Cam::meaning(const QString &code) {
    const QString c = code.trimmed(), low = c.toLower();
    static const QRegularExpression bare("^(www\\.|[a-z0-9-]+\\.)+[a-z]{2,}(/\\S*)?$");
    if (low.startsWith("http://") || low.startsWith("https://") || bare.match(low).hasMatch()) { const QUrl u(low.startsWith("http") ? c : "https://" + c); if (u.isValid() && !u.host().isEmpty()) return {{"kind", "web"}, {"url", QString::fromUtf8(u.toEncoded())}, {"text", u.host()}}; }
    if (low.startsWith("wifi:")) {
        QHash<QChar, QString> v; QChar key; QString cur; bool named = false;
        for (int i = 5; i < c.size(); ++i) { const QChar x = c[i]; if (x == '\\' && i + 1 < c.size()) { cur += c[++i]; continue; } if (x == ':' && !named) { key = cur.isEmpty() ? QChar() : cur[0].toUpper(); cur.clear(); named = true; continue; } if (x == ';') { if (named) v.insert(key, cur); cur.clear(); named = false; continue; } cur += x; }
        if (!v.value('S').isEmpty()) return {{"kind", "wifi"}, {"ssid", v['S']}, {"password", v.value('P')}, {"text", v['S']}};
    }
    if (low.startsWith("otpauth:")) return {{"kind", "codigo"}, {"url", c}, {"text", QUrl(c).path().mid(1)}};
    if (low.startsWith("mailto:")) return {{"kind", "correo"}, {"url", c}, {"text", QUrl(c).path()}};
    if (low.startsWith("tel:")) return {{"kind", "telefono"}, {"url", c}, {"text", c.mid(4)}};
    return {{"kind", "texto"}, {"text", c}};
}

// ---- Códigos QR (zbar, si está) ----------------------------------------------------------------------------------------
static QString readCode(const QImage &im) {
    static void *lib = [] { void *p = dlopen("libzbar.so.0", RTLD_NOW); return p ? p : dlopen("libzbar.so", RTLD_NOW); }();
    if (!lib || im.isNull()) return {};
    const auto fn = [](const char *n) { return dlsym(lib, n); };
    static const auto scannerNew = reinterpret_cast<void *(*)()>(fn("zbar_image_scanner_create")); static const auto config = reinterpret_cast<int (*)(void *, int, int, int)>(fn("zbar_image_scanner_set_config"));
    static const auto imageNew = reinterpret_cast<void *(*)()>(fn("zbar_image_create")); static const auto format = reinterpret_cast<void (*)(void *, unsigned long)>(fn("zbar_image_set_format")); static const auto size = reinterpret_cast<void (*)(void *, unsigned, unsigned)>(fn("zbar_image_set_size"));
    static const auto put = reinterpret_cast<void (*)(void *, const void *, unsigned long, void *)>(fn("zbar_image_set_data")); static const auto scan = reinterpret_cast<int (*)(void *, void *)>(fn("zbar_scan_image")); static const auto first = reinterpret_cast<const void *(*)(const void *)>(fn("zbar_image_first_symbol"));
    static const auto text = reinterpret_cast<const char *(*)(const void *)>(fn("zbar_symbol_get_data")); static const auto length = reinterpret_cast<unsigned (*)(const void *)>(fn("zbar_symbol_get_data_length")); static const auto drop = reinterpret_cast<void (*)(void *)>(fn("zbar_image_destroy"));
    if (!scannerNew || !config || !imageNew || !format || !size || !put || !scan || !first || !text || !length || !drop) return {};
    static void *scanner = [] { void *s = scannerNew(); config(s, 0, 0, 0); config(s, 64, 0, 1); return s; }();      // solo QR
    const QImage g = im.convertToFormat(QImage::Format_Grayscale8); QByteArray d; d.reserve(qsizetype(g.width()) * g.height()); for (int y = 0; y < g.height(); ++y) d.append(reinterpret_cast<const char *>(g.constScanLine(y)), g.width());
    void *z = imageNew(); format(z, 0x30303859 /* Y800 */); size(z, unsigned(g.width()), unsigned(g.height())); put(z, d.constData(), ulong(d.size()), nullptr);
    QString out; if (scan(scanner, z) > 0) if (const void *s = first(z)) out = QString::fromUtf8(text(s), int(length(s)));
    drop(z); return out;
}

// ---- Grabar --------------------------------------------------------------------------------------------------------------
class CamRecorder : public QThread {
public:
    CamRecorder(CamFeed *feed, const CamFormat &f, bool raw, bool flip, const QString &mic, const QString &file) : m_feed(feed), m_format(f), m_raw(raw), m_flip(flip), m_mic(mic), m_file(file) {}
    ~CamRecorder() override { end(); QThread::wait(); }
    bool raw() const { return m_raw; }
    QSize size() const { return {m_format.w, m_format.h}; }
    void push(const QByteArray &frame, qint64 ms) { const QByteArray d = Cam::wrap(frame, ms); QMutexLocker l(&m_lock); if (m_end) return; if (m_queue.size() > 24) m_queue.removeFirst(); m_queue << d; m_wake.wakeOne(); }
    void end() { QMutexLocker l(&m_lock); m_end = true; m_wake.wakeOne(); }
protected:
    void run() override {
        const QString exe = QStandardPaths::findExecutable("ffmpeg"), part = m_file + ".part"; bool ok = false;
        for (const QString &mic : m_mic.isEmpty() ? QStringList{""} : QStringList{m_mic, ""}) {        // si falla el micrófono, sin sonido
            if (exe.isEmpty()) break;
            QProcess p; p.setStandardOutputFile(QProcess::nullDevice()); p.start(exe, Cam::encoder(m_format, m_raw, m_flip, mic, part, idealThreadCount())); if (!p.waitForStarted(4000)) break;
            p.write(Cam::wrapStart(m_format, m_raw));
            QElapsedTimer t; t.start(); bool broken = false;
            for (;;) {
                QByteArray d;
                { QMutexLocker l(&m_lock); while (m_queue.isEmpty() && !m_end) m_wake.wait(&m_lock); if (m_queue.isEmpty()) break; d = m_queue.takeFirst(); }
                p.write(d); while (p.bytesToWrite() > 0) if (!p.waitForBytesWritten(3000)) { broken = true; break; }
                if (broken || p.state() != QProcess::Running) { broken = true; break; }
            }
            p.closeWriteChannel(); if (!broken) { p.waitForFinished(120); if (p.state() == QProcess::Running) ::kill(pid_t(p.processId()), SIGINT); }
            if (!p.waitForFinished(20000)) { p.kill(); p.waitForFinished(); }
            const QByteArray err = p.readAllStandardError().trimmed(); ok = !broken && QFileInfo(part).size() > 1000; if (ok) break;
            qWarning().noquote() << "[camara] ffmpeg:" << err.right(400); QFile::remove(part); if (t.elapsed() > 5000 && !mic.isEmpty()) break;
        }
        if (ok) ok = QFile::rename(part, m_file); else QFile::remove(part);
        emit m_feed->recorded(m_file, ok);
    }
private:
    CamFeed *m_feed; CamFormat m_format; bool m_raw, m_flip, m_end = false; QString m_mic, m_file;
    QMutex m_lock; QWaitCondition m_wake; QList<QByteArray> m_queue;
};

// ---- El hilo de la cámara -------------------------------------------------------------------------------------------------
CamFeed::~CamFeed() { halt(); wait(); m_rec.reset(); m_past.reset(); }
void CamFeed::want(const Want &w) { QMutexLocker l(&m_lock); m_want = w; m_wake.wakeAll(); }
void CamFeed::halt() { QMutexLocker l(&m_lock); m_stop = true; m_wake.wakeAll(); }
QImage CamFeed::take() { QMutexLocker l(&m_lock); if (!m_fresh) return {}; m_fresh = false; return m_frame; }
void CamFeed::record(const QString &file, const QString &mic) { QMutexLocker l(&m_lock); m_recFile = file; m_recMic = mic; m_recAsk = true; }
void CamFeed::finish() { QMutexLocker l(&m_lock); m_recAsk = false; m_recFile.clear(); }
bool CamFeed::pause(int ms) { QMutexLocker l(&m_lock); if (!m_stop) m_wake.wait(&m_lock, ms); return !m_stop; }

QImage CamFeed::dress(const QImage &im, const Want &w, const QString &effect, bool flip) const {
    QImage o = im;
    if (w.zoom > 1.001) { const QSize s(int(im.width() / w.zoom) & ~1, int(im.height() / w.zoom) & ~1); o = im.copy(QRect(QPoint((im.width() - s.width()) / 2, (im.height() - s.height()) / 2), s)); }
    if (flip) o = std::move(o).mirrored(true, false);
    return CamFx::apply(o, effect);
}

void CamFeed::picture(const uchar *data, size_t len, const CamFormat &f, int stride) {
    const Want w = now(); const qint64 t = QDateTime::currentMSecsSinceEpoch(); QImage full;
    const auto whole = [&]() -> const QImage & { if (full.isNull()) full = Cam::decode(data, len, f, stride, {}); return full; };
    bool need; { QMutexLocker l(&m_lock); need = !m_fresh || t - m_given > 250; }
    // Vista previa: solo si ya se pintó la anterior, así nunca se acumula retraso
    if (need) {
        const QImage base = Cam::decode(data, len, f, stride, (w.fit.isEmpty() ? QSize(1280, 720) : w.fit) * w.zoom); if (base.isNull()) return;      // fotograma dañado
        if (w.effect != m_effect) { m_from = m_effect; m_effect = w.effect; m_faded = t; }
        QImage im = dress(base, w, m_effect, w.mirror); if (t - m_faded < 240) im = CamFx::mix(dress(base, w, m_from, w.mirror), im, int((t - m_faded) * 256 / 240));
        QImage small; if (m_sampling) small = dress(base, w, {}, w.mirror).scaled(208, 208, Qt::KeepAspectRatioByExpanding, Qt::FastTransformation);
        if (m_scan && t - m_scanned > 260) { m_scanned = t; const QString c = readCode(base.width() >= 640 ? base : whole()); if (!c.isEmpty()) emit code(c); }
        { QMutexLocker l(&m_lock); m_frame = im; m_fresh = true; m_given = t; if (!small.isNull()) m_small = small; }
        emit frame();
    }
    if (m_still.exchange(false)) { const QImage &im = whole(); if (im.isNull()) m_still = true; else emit shot(dress(im, w, w.effect, w.mirror)); }
    // Vídeo: tal como llega de la cámara; solo si hay efecto o ampliación pasa por aquí
    QString file, mic; bool ask; { QMutexLocker l(&m_lock); file = m_recFile; mic = m_recMic; ask = m_recAsk; m_recAsk = false; }
    if (ask && !m_rec) {
        const bool raw = !w.effect.isEmpty() || w.zoom > 1.001; CamFormat g = f;
        if (raw) { const QImage im = dress(Cam::decode(data, len, f, stride, QSize(1280, 720) * w.zoom), w, {}, false); if (im.isNull()) { QMutexLocker l(&m_lock); m_recAsk = true; return; } g.w = im.width() & ~1; g.h = im.height() & ~1; }
        if (!raw && !packed(f.fourcc)) { const int tight = f.fourcc == V4L2_PIX_FMT_NV12 || f.fourcc == V4L2_PIX_FMT_GREY ? f.w : f.w * 2; if (stride && stride != tight) g.w = f.w; }
        m_rec = std::make_shared<CamRecorder>(this, g, raw, !raw && w.mirror, mic, file); m_rec->start();
    }
    if (m_rec && file.isEmpty()) { m_rec->end(); m_past = std::move(m_rec); }        // acaba a su aire: la imagen no se para
    if (m_rec) {
        if (m_rec->raw()) {
            QImage im = dress(Cam::decode(data, len, f, stride, QSize(1280, 720) * w.zoom), w, w.effect, w.mirror); if (im.isNull()) return; if (im.size() != m_rec->size()) im = im.scaled(m_rec->size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            QByteArray d(qsizetype(im.width()) * im.height() * 4, Qt::Uninitialized); for (int y = 0; y < im.height(); ++y) memcpy(d.data() + qsizetype(y) * im.width() * 4, im.constScanLine(y), size_t(im.width()) * 4); m_rec->push(d, t);
        } else {
            const int tight = f.fourcc == V4L2_PIX_FMT_NV12 || f.fourcc == V4L2_PIX_FMT_GREY ? f.w : f.w * 2;
            if (packed(f.fourcc) || !stride || stride == tight) m_rec->push(QByteArray(reinterpret_cast<const char *>(data), qsizetype(len)), t);
            else { const int rows = f.fourcc == V4L2_PIX_FMT_NV12 ? f.h * 3 / 2 : f.h; QByteArray d; d.reserve(qsizetype(tight) * rows); for (int y = 0; y < rows; ++y) d.append(reinterpret_cast<const char *>(data) + qsizetype(y) * stride, tight); m_rec->push(d, t); }
        }
    }
}

bool CamFeed::stream(const Want &w) {
    V4l *v = V4l::use(); const QList<CamDevice> all = Cam::list(v); CamDevice dev; for (const CamDevice &d : all) if (d.path == w.path) dev = d;
    if (dev.path.isEmpty()) dev = all.value(0);
    if (dev.path.isEmpty()) { emit lost("sin-camara"); return false; }
    if (dev.formats.isEmpty()) { emit lost("sin-permiso"); return false; }
    CamFormat f = Cam::best(dev.formats, w.size); const int fd = v->open(QFile::encodeName(dev.path)); if (fd < 0) { emit lost(errno == EBUSY ? "ocupada" : errno == EACCES ? "sin-permiso" : "perdida"); return false; }
    struct Buffer { void *p; size_t n; }; QList<Buffer> bufs; const quint32 type = V4L2_BUF_TYPE_VIDEO_CAPTURE; bool on = false; QString error;
    const auto shut = [&] { quint32 t = type; if (on) v->ctl(fd, VIDIOC_STREAMOFF, &t); for (const Buffer &b : std::as_const(bufs)) v->unmap(b.p, b.n); v->close(fd); };
    v4l2_format q{}; q.type = type; q.fmt.pix.width = quint32(f.w); q.fmt.pix.height = quint32(f.h); q.fmt.pix.pixelformat = f.fourcc; q.fmt.pix.field = V4L2_FIELD_ANY;
    if (v->ctl(fd, VIDIOC_S_FMT, &q) < 0) error = errno == EBUSY ? "ocupada" : "sin-formato"; else if (!knows(q.fmt.pix.pixelformat)) error = "sin-formato";
    if (error.isEmpty()) {
        f.fourcc = q.fmt.pix.pixelformat; f.w = int(q.fmt.pix.width); f.h = int(q.fmt.pix.height);
        v4l2_streamparm s{}; s.type = type; s.parm.capture.timeperframe = {1000, quint32(std::min(f.fps > 0 ? f.fps : 30.0, 30.0) * 1000)}; v->ctl(fd, VIDIOC_S_PARM, &s);
        // Sin parpadeo con la luz de casa: 50 Hz en Europa, 60 en América y parte de Asia
        static const QList<QLocale::Territory> sixty{QLocale::UnitedStates, QLocale::Canada, QLocale::Mexico, QLocale::Brazil, QLocale::Colombia, QLocale::Venezuela, QLocale::Peru, QLocale::Ecuador, QLocale::SouthKorea, QLocale::Taiwan, QLocale::Philippines, QLocale::SaudiArabia, QLocale::CostaRica, QLocale::Panama, QLocale::Guatemala, QLocale::DominicanRepublic, QLocale::PuertoRico, QLocale::Cuba};
        v4l2_control c{V4L2_CID_POWER_LINE_FREQUENCY, sixty.contains(QLocale::system().territory()) ? V4L2_CID_POWER_LINE_FREQUENCY_60HZ : V4L2_CID_POWER_LINE_FREQUENCY_50HZ}; v->ctl(fd, VIDIOC_S_CTRL, &c);
        v4l2_requestbuffers r{}; r.count = 4; r.type = type; r.memory = V4L2_MEMORY_MMAP; if (v->ctl(fd, VIDIOC_REQBUFS, &r) < 0 || r.count < 2) error = errno == EBUSY ? "ocupada" : "perdida";
        for (quint32 i = 0; error.isEmpty() && i < r.count; ++i) {
            v4l2_buffer b{}; b.type = type; b.memory = V4L2_MEMORY_MMAP; b.index = i; if (v->ctl(fd, VIDIOC_QUERYBUF, &b) < 0) { error = "perdida"; break; }
            void *p = v->map(b.length, fd, b.m.offset); if (!p) { error = "perdida"; break; }
            bufs << Buffer{p, b.length}; if (v->ctl(fd, VIDIOC_QBUF, &b) < 0) error = "perdida";
        }
        quint32 t = type; if (error.isEmpty() && v->ctl(fd, VIDIOC_STREAMON, &t) < 0) error = errno == EBUSY || errno == ENOSPC ? "ocupada" : "perdida"; else on = error.isEmpty();
    }
    if (!error.isEmpty()) { shut(); emit lost(error); return false; }
    emit live(dev.path, f); int quiet = 0;
    while (!m_stop) {
        const Want n = now(); if (n.path != w.path || n.size != w.size) break;
        const int r = v->wait(fd, 500); if (r < 0) { error = "perdida"; break; }
        if (r == 0) { if (++quiet > 12) { error = "perdida"; break; } continue; }
        v4l2_buffer b{}; b.type = type; b.memory = V4L2_MEMORY_MMAP; if (v->ctl(fd, VIDIOC_DQBUF, &b) < 0) { if (errno == EAGAIN) continue; if (errno == EIO && ++quiet < 12) continue; error = "perdida"; break; }
        quiet = 0; if (!(b.flags & V4L2_BUF_FLAG_ERROR) && b.bytesused > 0 && int(b.index) < bufs.size()) picture(static_cast<const uchar *>(bufs[int(b.index)].p), b.bytesused, f, packed(f.fourcc) ? 0 : int(q.fmt.pix.bytesperline));
        if (v->ctl(fd, VIDIOC_QBUF, &b) < 0) { error = "perdida"; break; }
    }
    shut(); if (!error.isEmpty()) emit lost(error);
    return error.isEmpty();
}

// Capturas y pruebas: BC_CAMARA_DEMO=<imagen> hace de cámara (se mueve un poco, como en la mano)
void CamFeed::demo() {
    const QImage src = QImage(qEnvironmentVariable("BC_CAMARA_DEMO")).convertToFormat(QImage::Format_RGB32); if (src.isNull()) { emit lost("sin-camara"); return; }
    CamFormat f{V4L2_PIX_FMT_MJPEG, 1280, 720, 30}; const QImage big = src.scaled(1328, 748, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation); emit live("demo", f); int n = 0; const bool still = qEnvironmentVariableIsSet("BC_CAMARA_QUIETA");
    while (pause(33)) {
        const double t = still ? 0 : n++ / 30.0; const QPoint at(24 + int(18 * std::sin(t * .7)), 14 + int(10 * std::sin(t * 1.1))); const QImage im = big.copy(QRect(at, QSize(1280, 720)));
        QByteArray d; QBuffer b(&d); b.open(QIODevice::WriteOnly); im.save(&b, "jpeg", 90); picture(reinterpret_cast<const uchar *>(d.constData()), size_t(d.size()), f, 0);
    }
}

void CamFeed::run() {
    m_stop = false; { QMutexLocker l(&m_lock); m_fresh = false; m_frame = {}; }
    if (qEnvironmentVariableIsSet("BC_CAMARA_DEMO")) demo();
    else while (!m_stop) if (!stream(now())) { if (m_rec) { m_rec->end(); m_rec->wait(); m_rec.reset(); QMutexLocker l(&m_lock); m_recFile.clear(); } pause(1500); }
    if (m_rec) { m_rec->end(); m_rec->wait(); m_rec.reset(); }
    m_past.reset();
}

// ---- Para la ventana --------------------------------------------------------------------------------------------------------
static QSettings *prefs() { static QSettings s("BC-OS", "camara"); return &s; }
Camera::Camera(QObject *parent) : QObject(parent) {
    qRegisterMetaType<CamFormat>("CamFormat"); m_want.mirror = prefs()->value("espejo", true).toBool(); m_mic = prefs()->value("microfono", true).toBool(); m_chosen = prefs()->value("camara").toString(); m_want.path = m_chosen;
    if (const QStringList s = prefs()->value("tamano").toString().split('x'); s.size() == 2) m_size = m_want.size = {s[0].toInt(), s[1].toInt()};
    connect(&m_feed, &CamFeed::live, this, [this](const QString &path, const CamFormat &f) { m_device = path; m_live = {f.w, f.h}; m_state = "viva"; refresh(); emit stateChanged(); });
    connect(&m_feed, &CamFeed::lost, this, [this](const QString &why) { if (!m_running) return; if (recording()) finish(); setState(why); });
    connect(&m_feed, &CamFeed::frame, this, &Camera::frame);
    connect(&m_feed, &CamFeed::shot, this, &Camera::keep);
    connect(&m_feed, &CamFeed::code, this, &Camera::scanned);
    connect(&m_feed, &CamFeed::recorded, this, [this](const QString &file, bool ok) { m_file.clear(); emit recordingChanged(); if (ok) emit taken(file, true); else emit failed("video"); });
    auto *see = new QTimer(this); connect(see, &QTimer::timeout, this, &Camera::watch); see->start(700);
    auto *w = new QFileSystemWatcher({"/dev"}, this); auto *t = new QTimer(this); t->setSingleShot(true); t->setInterval(500);      // enchufar o quitar una cámara
    connect(w, &QFileSystemWatcher::directoryChanged, t, qOverload<>(&QTimer::start)); connect(t, &QTimer::timeout, this, [this] { const auto had = m_devices.size(); refresh(); if (m_devices.size() != had && m_on && m_state != "viva") look(); });
}
Camera::~Camera() { stop(); }
QStringList Camera::effects() { return CamFx::all(); }
void Camera::look() { m_feed.want(m_want); emit lookChanged(); }
void Camera::refresh() {
    QThreadPool::globalInstance()->start([self = QPointer<Camera>(this)] {
        if (qEnvironmentVariableIsSet("BC_CAMARA_DEMO")) { QMetaObject::invokeMethod(qApp, [self] { if (self && self->m_devices.isEmpty()) { self->m_devices = {{"demo", "FaceCam HD", {{V4L2_PIX_FMT_MJPEG, 1920, 1080, 30}, {V4L2_PIX_FMT_MJPEG, 1280, 720, 30}, {V4L2_PIX_FMT_YUYV, 640, 480, 30}}}}; emit self->devicesChanged(); emit self->stateChanged(); } }); return; }
        const QList<CamDevice> l = Cam::list(V4l::use());
        QMetaObject::invokeMethod(qApp, [self, l] { if (!self) return; self->m_devices = l; emit self->devicesChanged(); emit self->stateChanged(); });
    });
}
QVariantList Camera::devices() const { QVariantList l; for (const CamDevice &d : m_devices) if (!d.formats.isEmpty()) l << QVariantMap{{"k", d.path}, {"t", d.name.isEmpty() ? tr("Cámara") : d.name}}; return l; }
QVariantList Camera::sizes() const {
    QList<CamFormat> all; for (const CamDevice &d : m_devices) if (d.path == m_device) all = d.formats;
    QMap<int, CamFormat> by; for (const CamFormat &f : std::as_const(all)) if (f.h >= 360 && f.fps >= 9) { CamFormat &c = by[-f.w * f.h]; if (f.fps > c.fps) c = f; }
    QVariantList l; for (const CamFormat &f : std::as_const(by)) l << QVariantMap{{"k", QStringLiteral("%1x%2").arg(f.w).arg(f.h)}, {"t", QStringLiteral("%1 × %2").arg(f.w).arg(f.h) + (f.fps < 24 ? tr(" · %1 fps").arg(qRound(f.fps)) : QString())}};
    return l;
}
void Camera::setDevice(const QString &p) { if (p == m_device || recording()) return; m_chosen = m_want.path = p; m_size = m_want.size = {}; prefs()->setValue("camara", p); prefs()->remove("tamano"); setState("abriendo"); look(); }
void Camera::setSize(const QString &s) { if (s == size() || recording()) return; const QStringList l = s.split('x'); m_size = m_want.size = l.size() == 2 ? QSize(l[0].toInt(), l[1].toInt()) : QSize(); prefs()->setValue("tamano", s); setState("abriendo"); look(); }
void Camera::setEffect(const QString &e) { if (e == m_want.effect || !CamFx::all().contains(e)) return; m_want.effect = e; look(); }
void Camera::setMirror(bool on) { if (on == m_want.mirror) return; m_want.mirror = on; prefs()->setValue("espejo", on); look(); }
void Camera::setZoom(qreal z) { z = qBound(1.0, z, 4.0); if (qFuzzyCompare(z, m_want.zoom)) return; m_want.zoom = z; look(); }
void Camera::setMic(bool on) { if (on == m_mic) return; m_mic = on; prefs()->setValue("microfono", on); emit lookChanged(); }
void Camera::fit(const QSize &s, QQuickWindow *w) { m_window = w; if (s == m_want.fit) return; m_want.fit = s; m_feed.want(m_want); }
void Camera::start() { if (m_on) return; m_on = true; m_away = 0; run(true); }
void Camera::stop() { if (!m_on) return; m_on = false; if (recording()) m_feed.finish(); run(false); }
void Camera::run(bool on) { if (on == m_running) return; m_running = on; if (on) { setState("abriendo"); m_feed.wait(); m_feed.want(m_want); m_feed.start(); } else { m_queue.clear(); m_strip.clear(); m_feed.halt(); m_feed.wait(); setState("apagada"); } }
void Camera::watch() {
    if (!m_on || recording()) { m_away = 0; return; }
    const QString d = qEnvironmentVariable("XDG_RUNTIME_DIR"); const bool gone = (m_window && !m_window->isExposed()) || (!d.isEmpty() && QFile::exists(d + "/bc-bloqueado"));
    if (!gone) { m_away = 0; run(true); } else if (++m_away == 3) run(false);
}

QString Camera::folder(bool video) { const QString d = QStandardPaths::writableLocation(video ? QStandardPaths::MoviesLocation : QStandardPaths::PicturesLocation) + '/' + tr("Cámara"); QDir().mkpath(d); return d; }
QString Camera::fresh(bool video) {
    const QString base = folder(video) + '/' + (video ? tr("Vídeo") : tr("Foto")) + QDateTime::currentDateTime().toString(" yyyy-MM-dd HH.mm.ss"), ext = video ? ".mp4" : ".jpg";
    QString p = base + ext; for (int i = 2; QFile::exists(p) || QFile::exists(p + ".part"); ++i) p = QStringLiteral("%1 (%2)%3").arg(base).arg(i).arg(ext);
    return p;
}
void Camera::shoot(int of) { if (m_state != "viva") return; m_queue << of; m_feed.still(); }
void Camera::keep(const QImage &im) {
    const int of = m_queue.isEmpty() ? 1 : m_queue.takeFirst(); if (!m_queue.isEmpty()) m_feed.still();
    QList<QImage> parts{im}; if (of > 1) { m_strip << im; emit counted(int(m_strip.size())); if (m_strip.size() < of) return; parts = m_strip; m_strip.clear(); }
    const QString path = fresh(false); QString name; for (const CamDevice &d : std::as_const(m_devices)) if (d.path == m_device) name = d.name;
    QThreadPool::globalInstance()->start([self = QPointer<Camera>(this), parts, path, name] {
        QImage out = parts.first();
        if (parts.size() > 1) {                            // cuatro en una, con un filete blanco
            const QSize s = out.size(); const int g = s.width() / 60; out = QImage(s.width() * 2 + g * 3, s.height() * 2 + g * 3, QImage::Format_RGB32); out.fill(Qt::white); QPainter p(&out);
            for (int i = 0; i < parts.size() && i < 4; ++i) p.drawImage(g + (i % 2) * (s.width() + g), g + (i / 2) * (s.height() + g), parts[i]);
        }
        const bool ok = PhotoEdit::writeImage(out, path, Cam::exif(QDateTime::currentDateTime(), name));
        QMetaObject::invokeMethod(qApp, [self, path, ok] { if (!self) return; if (ok) emit self->taken(path, false); else emit self->failed("foto"); });
    });
}
void Camera::record() {
    if (m_state != "viva" || recording()) return;
    m_file = fresh(true); emit recordingChanged(); const QString file = m_file;
    // Sin micrófono, «el de serie» es lo que suena por los altavoces: eso no se graba
    const QString exe = m_mic ? QStandardPaths::findExecutable("pactl") : QString(); if (exe.isEmpty()) { m_feed.record(file, {}); return; }
    auto *p = new QProcess(this); auto told = std::make_shared<bool>(false);
    const auto go = [this, p, file, told] { if (*told) return; *told = true; const QString s = QString::fromUtf8(p->readAllStandardOutput()).trimmed(); p->deleteLater(); if (m_file == file) m_feed.record(file, s.startsWith('@') || s.endsWith(".monitor") || s.contains("auto_null") ? QString() : s); };
    connect(p, &QProcess::finished, this, go); connect(p, &QProcess::errorOccurred, this, go); QTimer::singleShot(1500, p, go); p->start(exe, {"get-default-source"});
}
void Camera::finish() { if (recording()) m_feed.finish(); }
void Camera::discard(const QString &path) { if (path.startsWith(folder(false)) || path.startsWith(folder(true))) QFile::moveToTrash(path); }

// ---- Pintar -------------------------------------------------------------------------------------------------------------------
CameraView::CameraView(QQuickItem *parent) : QQuickItem(parent) { setFlag(ItemHasContents); }
void CameraView::setSource(QObject *s) {
    if (s == m_source) return;
    if (m_source) m_source->disconnect(this);
    m_source = s; auto *c = qobject_cast<Camera *>(s);
    if (c) connect(c, &Camera::frame, this, [this, c] { if (m_frozen || !isVisible()) { if (!m_sample) c->take(); return; } if (m_sample) { const QImage im = c->sample(); if (!im.isNull()) show(CamFx::apply(im, m_effect)); } else { const QImage im = c->take(); if (!im.isNull()) show(im); } });
    ask(); emit sourceChanged();
}
void CameraView::show(const QImage &im) { const bool had = ready(); m_image = im; m_dirty = true; if (!had) emit readyChanged(); update(); emit shown(); }
void CameraView::ask() { if (auto *c = qobject_cast<Camera *>(m_source.data()); c && !m_sample && width() > 0) c->fit((size() * (window() ? window()->effectiveDevicePixelRatio() : 1)).toSize(), window()); }
// Esquinas de la ventana: se quitan de la propia imagen, con el filo suave (`at`: dónde queda pintada, en puntos)
static QImage rounded(QImage im, const QSizeF &item, const QRectF &at, double r) {
    const double k = im.width() / at.width(); im.reinterpretAsFormat(QImage::Format_ARGB32_Premultiplied); const int w = im.width(), h = im.height();
    for (int y = 0; y < h; ++y) {
        const double Y = at.y() + (y + .5) / k, d = Y < r ? r - Y : Y > item.height() - r ? Y - (item.height() - r) : 0; if (d <= 0) { y = std::max(y, int((item.height() - r - at.y()) * k) - 2); continue; }
        const double in = (r - std::sqrt(std::max(0.0, r * r - d * d)) - at.x()) * k + (k < 1 ? 1.6 * (1 - k) + .2 : 0); if (in <= 0) continue;      // ampliada: un pelo por dentro, que no asome
        auto *l = reinterpret_cast<quint32 *>(im.scanLine(y)); const int n = std::min(int(in), w / 2); const auto soft = [&](int x) { const quint32 a = quint32((1 - (in - n)) * 256), c = l[x]; l[x] = ((c >> 24) * a >> 8) << 24 | ((c >> 16 & 255) * a >> 8) << 16 | ((c >> 8 & 255) * a >> 8) << 8 | ((c & 255) * a >> 8); };
        for (int x = 0; x < n; ++x) l[x] = l[w - 1 - x] = 0;
        soft(n); soft(w - 1 - n);
    }
    return im;
}
void CameraView::geometryChange(const QRectF &n, const QRectF &o) { QQuickItem::geometryChange(n, o); if (n.size() != o.size()) { ask(); m_dirty = true; update(); } }
QSGNode *CameraView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *n = static_cast<QSGImageNode *>(old); if (m_image.isNull() || width() <= 0 || height() <= 0) { delete n; return nullptr; }
    if (!n) { n = window()->createImageNode(); n->setOwnsTexture(true); n->setFiltering(QSGTexture::Linear); m_dirty = true; }
    // Entera y centrada; en las muestras, llenando y recortada
    const QSizeF s = QSizeF(m_image.size()).scaled(size(), m_sample ? Qt::KeepAspectRatioByExpanding : Qt::KeepAspectRatio); const QRectF at(QPointF((width() - s.width()) / 2, (height() - s.height()) / 2), s);
    if (m_radius != m_cut) { m_cut = m_radius; m_dirty = true; }
    if (m_dirty) { const bool cut = m_radius > 0; n->setTexture(window()->createTextureFromImage(cut ? rounded(m_image, size(), at, m_radius) : m_image, cut ? QQuickWindow::TextureHasAlphaChannel : QQuickWindow::TextureIsOpaque)); m_dirty = false; }
    if (m_sample) { const QSizeF part(m_image.width() * width() / s.width(), m_image.height() * height() / s.height()); n->setSourceRect(QRectF(QPointF((m_image.width() - part.width()) / 2, (m_image.height() - part.height()) / 2), part)); n->setRect(boundingRect()); }
    else { n->setSourceRect(QRectF(QPointF(0, 0), QSizeF(m_image.size()))); n->setRect(at); }
    return n;
}
