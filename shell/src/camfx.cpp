#include "camfx.h"
#include "photoedit.h"
#include <QHash>
#include <QMutex>
#include <QSemaphore>
#include <QThread>
#include <QThreadPool>
#include <cmath>
#include <memory>
#include <vector>

namespace {
using Table = std::vector<quint32>;                      // 64³ colores
constexpr int B = 6, N = 1 << B;
struct Map { QSize size; std::vector<quint32> at; };     // x (12.4 bits) | y (12.4 bits) << 16

quint32 px(double r, double g, double b) {
    const auto c = [](double v) { return quint32(qBound(0, int(std::lround(v)), 255)); };
    return 0xff000000u | c(r) << 16 | c(g) << 8 | c(b);
}
double soft(double e0, double e1, double x) { const double t = qBound(0.0, (x - e0) / (e1 - e0), 1.0); return t * t * (3 - 2 * t); }

quint32 tint(const QString &id, int r, int g, int b) {
    const double l = .299 * r + .587 * g + .114 * b;
    if (id == "sepia") { const double k = l / 255, m = std::pow(k, .92); return px(255 * std::min(1.0, m * 1.07 + .02), 255 * m * .87, 255 * m * .66); }
    if (id == "rayos-x") { const double k = 1 - l / 255, m = std::pow(k, 1.25); return px(255 * m * .80, 255 * m * .93, 255 * std::min(1.0, m + .06)); }
    if (id == "termica") {
        static const double s[7][4]{{0, 8, 0, 52}, {.18, 64, 0, 140}, {.36, 190, 0, 130}, {.54, 246, 62, 40}, {.72, 255, 158, 0}, {.88, 255, 232, 70}, {1, 255, 255, 240}};
        const double k = l / 255; int i = 0; while (i < 5 && k > s[i + 1][0]) ++i;
        const double t = (k - s[i][0]) / (s[i + 1][0] - s[i][0]);
        return px(s[i][1] + (s[i + 1][1] - s[i][1]) * t, s[i][2] + (s[i + 1][2] - s[i][2]) * t, s[i][3] + (s[i + 1][3] - s[i][3]) * t);
    }
    if (id == "pop") {                                    // cuatro tonos por canal, con el paso suave, y colores vivos
        const auto step = [](double v) { const double q = v / 255 * 3, f = std::floor(q); return (f + soft(.38, .62, q - f)) / 3 * 255; };
        const double k = 1.75; return px(step(l + (r - l) * k), step(l + (g - l) * k), step(l + (b - l) * k));
    }
    return px(r, g, b);
}
const QStringList kTint{"sepia", "termica", "rayos-x", "pop"}, kBend{"espejo", "abombar", "contraer", "remolino", "ojo-de-pez", "tunel"};

std::shared_ptr<const Table> table(const QString &id) {
    static QMutex m; static QHash<QString, std::shared_ptr<const Table>> cache;
    QMutexLocker lock(&m); if (const auto t = cache.value(id)) return t;
    QImage in(N * N, N, QImage::Format_RGB32);
    const auto v = [](int i) { return i * 255 / (N - 1); };
    for (int r = 0; r < N; ++r) { auto *l = reinterpret_cast<quint32 *>(in.scanLine(r)); for (int g = 0; g < N; ++g) for (int b = 0; b < N; ++b) l[g * N + b] = kTint.contains(id) ? tint(id, v(r), v(g), v(b)) : px(v(r), v(g), v(b)); }
    if (!kTint.contains(id)) in = PhotoEdit::develop(in, {{"filtro", id}, {"fuerza", 1.0}}, false).convertToFormat(QImage::Format_RGB32);
    auto t = std::make_shared<Table>(size_t(N) * N * N); if (in.width() != N * N || in.height() != N) return t;
    for (int r = 0; r < N; ++r) std::copy_n(reinterpret_cast<const quint32 *>(in.constScanLine(r)), N * N, t->begin() + r * N * N);
    cache.insert(id, t); return t;
}

std::shared_ptr<const Map> bend(const QString &id, QSize s) {
    static QMutex m; static QList<std::pair<QString, std::shared_ptr<const Map>>> cache;
    { QMutexLocker lock(&m); for (const auto &c : std::as_const(cache)) if (c.first == id && c.second->size == s) return c.second; }
    auto out = std::make_shared<Map>(); out->size = s; out->at.resize(size_t(s.width()) * s.height());
    const double w = s.width(), h = s.height(), cx = w / 2, cy = h / 2, R = std::min(w, h) / 2;
    CamFx::rows(s.height(), [&](int from, int to) {
        for (int y = from; y < to; ++y) for (int x = 0; x < s.width(); ++x) {
            double X = x, Y = y; const double dx = x + .5 - cx, dy = y + .5 - cy, d = std::sqrt(dx * dx + dy * dy);
            if (id == "espejo") X = x < cx ? x : w - 1 - x;
            else if (id == "abombar" || id == "contraer") {
                const double r = d / (R * 1.05);
                if (r < 1 && d > 0) { const double k = id == "abombar" ? 1 - .55 * std::pow(1 - r * r, 1.0) : 1 + .9 * std::pow(1 - r * r, 2.0); X = cx + dx * k - .5; Y = cy + dy * k - .5; }
            } else if (id == "remolino") {
                const double r = d / (R * 1.1); if (r < 1) { const double a = 2.4 * (1 - r) * (1 - r), c = std::cos(a), n = std::sin(a); X = cx + dx * c - dy * n - .5; Y = cy + dx * n + dy * c - .5; }
            } else if (id == "ojo-de-pez") {
                const double D = std::sqrt(cx * cx + cy * cy), r = d / D, k = d > 0 ? std::tan(r * 1.12) / std::tan(1.12) / r : 1; X = cx + dx * k - .5; Y = cy + dy * k - .5;
            } else if (id == "tunel") { const double r = R * .62; if (d > r) { X = cx + dx * r / d - .5; Y = cy + dy * r / d - .5; } }
            X = qBound(0.0, X, w - 1.001); Y = qBound(0.0, Y, h - 1.001);
            out->at[size_t(y) * s.width() + x] = quint32(X * 16) | quint32(Y * 16) << 16;
        }
    });
    QMutexLocker lock(&m); cache.prepend({id, out}); while (cache.size() > 12) cache.removeLast();
    return out;
}
inline quint32 blend(quint32 a, quint32 b, quint32 t) {   // t de 0 a 256
    const quint32 rb = ((a & 0xff00ff) * (256 - t) + (b & 0xff00ff) * t) >> 8 & 0xff00ff, g = ((a >> 8 & 0xff) * (256 - t) + (b >> 8 & 0xff) * t) & 0xff00;
    return 0xff000000u | rb | g;
}
}

QStringList CamFx::all() { return QStringList{"", "intenso", "intenso-calido", "intenso-frio", "dramatico", "mono", "noir"} + kTint + kBend; }
bool CamFx::bends(const QString &id) { return kBend.contains(id); }

void CamFx::rows(int height, const std::function<void(int, int)> &work) {
    static QThreadPool pool; static const int cores = [] { const int n = qBound(1, QThread::idealThreadCount(), 4); pool.setMaxThreadCount(n); return n; }();
    const int parts = height < 120 ? 1 : cores; if (parts == 1) { work(0, height); return; }
    QSemaphore done;
    for (int i = 1; i < parts; ++i) pool.start([&, i] { work(height * i / parts, height * (i + 1) / parts); done.release(); });
    work(0, height / parts); done.acquire(parts - 1);
}

QImage CamFx::apply(const QImage &src, const QString &id) {
    if (id.isEmpty() || src.isNull() || !all().contains(id)) return src;
    const QImage in = src.format() == QImage::Format_RGB32 ? src : src.convertToFormat(QImage::Format_RGB32);
    QImage out(in.size(), QImage::Format_RGB32); const int w = in.width(), sp = in.bytesPerLine() / 4, dp = out.bytesPerLine() / 4;
    const auto *s = reinterpret_cast<const quint32 *>(in.constBits()); auto *d = reinterpret_cast<quint32 *>(out.bits());
    if (bends(id)) {
        if (w < 2 || in.height() < 2 || w > 4095 || in.height() > 4095) return src;
        const auto map = bend(id, in.size());
        rows(in.height(), [&](int from, int to) {
            for (int y = from; y < to; ++y) { const quint32 *m = map->at.data() + size_t(y) * w; quint32 *o = d + size_t(y) * dp;
                for (int x = 0; x < w; ++x) { const quint32 k = m[x], fx = (k & 15) << 4, fy = (k >> 16 & 15) << 4; const quint32 *p = s + size_t(k >> 20) * sp + (k >> 4 & 0xfff); o[x] = blend(blend(p[0], p[1], fx), blend(p[sp], p[sp + 1], fx), fy); } }
        });
        return out;
    }
    const auto t = table(id); const quint32 *lut = t->data();
    static const quint32 bayer[4][4]{{0, 2, 0, 2}, {3, 1, 3, 1}, {0, 2, 0, 2}, {3, 1, 3, 1}};
    rows(in.height(), [&](int from, int to) {
        for (int y = from; y < to; ++y) { const quint32 *i = s + size_t(y) * sp; quint32 *o = d + size_t(y) * dp; const quint32 *q = bayer[y & 3];
            for (int x = 0; x < w; ++x) { const quint32 c = i[x], e = q[x & 3], r = std::min(255u, (c >> 16 & 0xff) + e) >> 2, g = std::min(255u, (c >> 8 & 0xff) + e) >> 2, b = std::min(255u, (c & 0xff) + e) >> 2; o[x] = lut[r << 12 | g << 6 | b]; } }
    });
    return out;
}

QImage CamFx::mix(const QImage &a, const QImage &b, int t) {
    if (a.size() != b.size() || a.format() != QImage::Format_RGB32 || b.format() != QImage::Format_RGB32) return b;
    QImage out(a.size(), QImage::Format_RGB32); auto *bits = out.bits(); const int bpl = out.bytesPerLine(); const quint32 k = qBound(0, t, 256);
    rows(a.height(), [&](int from, int to) { for (int y = from; y < to; ++y) { const auto *p = reinterpret_cast<const quint32 *>(a.constScanLine(y)), *q = reinterpret_cast<const quint32 *>(b.constScanLine(y)); auto *o = reinterpret_cast<quint32 *>(bits + size_t(y) * bpl); for (int x = 0; x < a.width(); ++x) o[x] = blend(p[x], q[x], k); } });
    return out;
}
