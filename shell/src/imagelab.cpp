#include "plain.h"
#include "proc.h"
#include "imagelab.h"
#include "tinynet.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include "bclocale.h"
#include <QLocale>
#include <QMap>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QProcess>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThreadPool>
#include <algorithm>
#include <cmath>
#include <vector>

namespace {
using V = std::vector<float>;
constexpr int kMaxLoad = 6000;          // fotos enormes: se trabaja a 6000 px como mucho

// Media en ventana cuadrada de radio r con sumas acumuladas (coste fijo por píxel)
V box(const V &a, int w, int h, int r) {
    V t(a.size()), o(a.size());
    for (int y = 0; y < h; ++y) {
        double s = 0; const float *q = &a[size_t(y) * w]; float *d = &t[size_t(y) * w];
        for (int x = 0; x <= qMin(r, w - 1); ++x) s += q[x];
        for (int x = 0; x < w; ++x) {
            d[x] = float(s / (qMin(w - 1, x + r) - qMax(0, x - r) + 1));
            if (x + r + 1 < w) s += q[x + r + 1];
            if (x - r >= 0) s -= q[x - r];
        }
    }
    std::vector<double> s(size_t(w), 0);
    for (int y = 0; y <= qMin(r, h - 1); ++y) for (int x = 0; x < w; ++x) s[size_t(x)] += t[size_t(y) * w + x];
    for (int y = 0; y < h; ++y) {
        const int n = qMin(h - 1, y + r) - qMax(0, y - r) + 1;
        for (int x = 0; x < w; ++x) o[size_t(y) * w + x] = float(s[size_t(x)] / n);
        if (y + r + 1 < h) for (int x = 0; x < w; ++x) s[size_t(x)] += t[size_t(y + r + 1) * w + x];
        if (y - r >= 0) for (int x = 0; x < w; ++x) s[size_t(x)] -= t[size_t(y - r) * w + x];
    }
    return o;
}

struct Rgb { V r, g, b; int w = 0, h = 0; };
Rgb planes(const QImage &src) {
    const QImage i = src.convertToFormat(QImage::Format_RGB32);
    Rgb p; p.w = i.width(); p.h = i.height();
    const size_t n = size_t(p.w) * p.h;
    p.r.resize(n); p.g.resize(n); p.b.resize(n);
    for (int y = 0; y < p.h; ++y) {
        auto *l = reinterpret_cast<const QRgb *>(i.constScanLine(y));
        for (int x = 0; x < p.w; ++x) { const size_t k = size_t(y) * p.w + x; p.r[k] = qRed(l[x]) / 255.f; p.g[k] = qGreen(l[x]) / 255.f; p.b[k] = qBlue(l[x]) / 255.f; }
    }
    return p;
}

// Filtro guiado en color (He, Sun y Tang): suaviza p respetando los bordes de la foto
V guided(const Rgb &I, const V &p, int r, float eps) {
    const int w = I.w, h = I.h; const size_t n = p.size();
    auto mul = [n](const V &a, const V &b) { V o(n); for (size_t i = 0; i < n; ++i) o[i] = a[i] * b[i]; return o; };
    const V mr = box(I.r, w, h, r), mg = box(I.g, w, h, r), mb = box(I.b, w, h, r), mp = box(p, w, h, r);
    const V rp = box(mul(I.r, p), w, h, r), gp = box(mul(I.g, p), w, h, r), bp = box(mul(I.b, p), w, h, r);
    const V rr = box(mul(I.r, I.r), w, h, r), rg = box(mul(I.r, I.g), w, h, r), rb = box(mul(I.r, I.b), w, h, r),
            gg = box(mul(I.g, I.g), w, h, r), gb = box(mul(I.g, I.b), w, h, r), bb = box(mul(I.b, I.b), w, h, r);
    V ar(n), ag(n), ab(n), b(n);
    for (size_t i = 0; i < n; ++i) {
        const double a11 = rr[i] - mr[i] * mr[i] + eps, a12 = rg[i] - mr[i] * mg[i], a13 = rb[i] - mr[i] * mb[i],
                     a22 = gg[i] - mg[i] * mg[i] + eps, a23 = gb[i] - mg[i] * mb[i], a33 = bb[i] - mb[i] * mb[i] + eps;
        const double c1 = rp[i] - mr[i] * mp[i], c2 = gp[i] - mg[i] * mp[i], c3 = bp[i] - mb[i] * mp[i];
        const double i11 = a22 * a33 - a23 * a23, i12 = a13 * a23 - a12 * a33, i13 = a12 * a23 - a13 * a22,
                     i22 = a11 * a33 - a13 * a13, i23 = a12 * a13 - a11 * a23, i33 = a11 * a22 - a12 * a12;
        const double det = a11 * i11 + a12 * i12 + a13 * i13;
        const double k = std::abs(det) > 1e-14 ? 1 / det : 0;
        ar[i] = float((i11 * c1 + i12 * c2 + i13 * c3) * k); ag[i] = float((i12 * c1 + i22 * c2 + i23 * c3) * k); ab[i] = float((i13 * c1 + i23 * c2 + i33 * c3) * k);
        b[i] = mp[i] - ar[i] * mr[i] - ag[i] * mg[i] - ab[i] * mb[i];
    }
    ar = box(ar, w, h, r); ag = box(ag, w, h, r); ab = box(ab, w, h, r); b = box(b, w, h, r);
    V o(n);
    for (size_t i = 0; i < n; ++i) o[i] = qBound(0.f, ar[i] * I.r[i] + ag[i] * I.g[i] + ab[i] * I.b[i] + b[i], 1.f);
    return o;
}

// Se queda con las piezas grandes de la silueta y rellena sus huecos pequeños
void tidy(V &p, int w, int h) {
    const int n = w * h;
    auto flood = [&](bool on, auto &&keep) {
        std::vector<int> id(size_t(n), 0), st; QList<QPair<int, bool>> area{{0, false}}; int next = 0;
        for (int i = 0; i < n; ++i) {
            if (id[size_t(i)] || (p[size_t(i)] > 0.5f) != on) continue;
            ++next; int c = 0; bool edge = false; st.assign(1, i); id[size_t(i)] = next;
            while (!st.empty()) {
                const int k = st.back(); st.pop_back(); ++c;
                const int x = k % w, y = k / w;
                if (x == 0 || y == 0 || x == w - 1 || y == h - 1) edge = true;
                const int nb[4] = {x > 0 ? k - 1 : -1, x < w - 1 ? k + 1 : -1, y > 0 ? k - w : -1, y < h - 1 ? k + w : -1};
                for (int q : nb) if (q >= 0 && !id[size_t(q)] && (p[size_t(q)] > 0.5f) == on) { id[size_t(q)] = next; st.push_back(q); }
            }
            area << QPair<int, bool>(c, edge);
        }
        keep(id, area);
    };
    flood(true, [&](const std::vector<int> &id, const QList<QPair<int, bool>> &a) {
        int best = 0; for (const auto &v : a) best = qMax(best, v.first);
        for (int i = 0; i < n; ++i) if (id[size_t(i)] && a[id[size_t(i)]].first < best * 0.2) p[size_t(i)] = 0;
    });
    flood(false, [&](const std::vector<int> &id, const QList<QPair<int, bool>> &a) {
        for (int i = 0; i < n; ++i) if (id[size_t(i)] && !a[id[size_t(i)]].second && a[id[size_t(i)]].first < n * 0.01) p[size_t(i)] = 1;
    });
}

QImage gray(const V &p, int w, int h) {
    QImage o(w, h, QImage::Format_Grayscale8);
    for (int y = 0; y < h; ++y) { uchar *l = o.scanLine(y); for (int x = 0; x < w; ++x) l[x] = uchar(qBound(0.f, p[size_t(y) * w + x], 1.f) * 255 + 0.5f); }
    return o;
}
V fromGray(const QImage &g) {
    V o(size_t(g.width()) * g.height());
    for (int y = 0; y < g.height(); ++y) { const uchar *l = g.constScanLine(y); for (int x = 0; x < g.width(); ++x) o[size_t(y) * g.width() + x] = l[x] / 255.f; }
    return o;
}
}

QImage ImageLab::subjectMask(const QImage &src, const QString &model) {
    if (src.width() < 24 || src.height() < 24) return {};
    static const QString own = qEnvironmentVariable("BC_MODELOS", "/usr/share/bc/modelos") + "/u2netp.bin";
    QFile f(model.isEmpty() ? own : model);
    if (!f.open(QIODevice::ReadOnly)) return {};
    constexpr int S = TinyNet::Side; constexpr size_t N = size_t(S) * S;
    const Rgb I = planes(src.scaled(S, S, Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
    float top = 1e-3f;
    for (size_t i = 0; i < N; ++i) top = qMax(top, qMax(I.r[i], qMax(I.g[i], I.b[i])));
    V in(3 * N);
    for (size_t i = 0; i < N; ++i) { in[i] = (I.r[i] / top - 0.485f) / 0.229f; in[N + i] = (I.g[i] / top - 0.456f) / 0.224f; in[2 * N + i] = (I.b[i] / top - 0.406f) / 0.225f; }
    V p = TinyNet(f.readAll()).run(in);
    if (p.size() != N) return {};
    double area = 0; float peak = 0;
    for (float v : p) { area += v > 0.5f; peak = qMax(peak, v); }
    if (peak < 0.7f || area < N * 0.004 || area > N * 0.97) return {};       // paisajes y fotos sin protagonista
    tidy(p, S, S);
    // Borde fino: filtro guiado a más resolución y un poco de contraste
    const QImage mid = qMax(src.width(), src.height()) > 1100 ? src.scaled(1100, 1100, Qt::KeepAspectRatio, Qt::SmoothTransformation) : src;
    V m = fromGray(gray(p, S, S).scaled(mid.size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8));
    m = guided(planes(mid), m, qMax(2, mid.width() / 160), 2e-5f);
    for (float &v : m) { const float t = qBound(0.f, (v - 0.25f) / 0.5f, 1.f); v = t * t * (3 - 2 * t); }
    return gray(m, mid.width(), mid.height()).scaled(src.size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
}

QImage ImageLab::inpaint(const QImage &source, const QImage &maskIn) {
    QImage src = source.convertToFormat(QImage::Format_RGB32);
    const QImage mask = maskIn.convertToFormat(QImage::Format_Grayscale8);
    if (src.size() != mask.size()) return source;
    QRect hole;
    for (int y = 0; y < mask.height(); ++y) { const uchar *l = mask.constScanLine(y); for (int x = 0; x < mask.width(); ++x) if (l[x] > 127) hole |= QRect(x, y, 1, 1); }
    if (hole.isEmpty()) return source;
    // Solo se trabaja en los alrededores (1,2 veces el hueco) y a un tamaño razonable
    const int pad = qMax(48, int(qMax(hole.width(), hole.height()) * 1.2));
    const QRect roi = hole.adjusted(-pad, -pad, pad, pad) & src.rect();
    const double k = qMin(1.0, 420.0 / qMax(roi.width(), roi.height()));
    const QSize work(qMax(16, qRound(roi.width() * k)), qMax(16, qRound(roi.height() * k)));
    const QImage crop = src.copy(roi).scaled(work, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    const QImage cm = mask.copy(roi).scaled(work, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
    constexpr int R = 3;
    QRandomGenerator rnd(5);
    int levels = 1; while (qMin(work.width(), work.height()) >> levels >= 26 && levels < 5) ++levels;
    Rgb cur; std::vector<int> nn; int pw = 0, ph = 0;
    for (int lv = levels - 1; lv >= 0; --lv) {
        const int w = qMax(12, work.width() >> lv), h = qMax(12, work.height() >> lv);
        const Rgb ref = planes(crop.scaled(w, h, Qt::IgnoreAspectRatio, Qt::SmoothTransformation));
        const QImage ms = cm.scaled(w, h, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8);
        const size_t n = size_t(w) * h;
        std::vector<char> hol(n), good(n, 0);
        for (int y = 0; y < h; ++y) for (int x = 0; x < w; ++x) hol[size_t(y) * w + x] = ms.constScanLine(y)[x] > 20;
        std::vector<int> valid, todo;
        for (int y = 0; y < h; ++y) for (int x = 0; x < w; ++x) {
            bool in = x >= R && y >= R && x < w - R && y < h - R, any = false;
            for (int j = -R; j <= R; ++j) for (int i = -R; i <= R; ++i) { const int a = x + i, b = y + j; if (a >= 0 && b >= 0 && a < w && b < h && hol[size_t(b) * w + a]) any = true; }
            if (in && !any) { good[size_t(y) * w + x] = 1; valid.push_back(y * w + x); }
            if (any) todo.push_back(y * w + x);
        }
        if (valid.empty()) return source;
        Rgb im = ref; std::vector<int> f(n, 0);
        if (cur.w) {       // empieza por lo del nivel anterior, ampliado
            for (size_t i = 0; i < n; ++i) {
                const int x = int(i) % w, y = int(i) / w, px = qMin(pw - 1, x * pw / w), py = qMin(ph - 1, y * ph / h); const size_t q = size_t(py) * pw + px;
                if (hol[i]) { im.r[i] = cur.r[q]; im.g[i] = cur.g[q]; im.b[i] = cur.b[q]; }
                const int t = nn[q], tx = qBound(R, (t % pw) * w / pw + x - px * w / pw, w - R - 1), ty = qBound(R, (t / pw) * h / ph + y - py * h / ph, h - R - 1);
                f[i] = good[size_t(ty) * w + tx] ? ty * w + tx : valid[size_t(rnd.bounded(int(valid.size())))];
            }
        } else {           // nivel más pequeño: el hueco se rellena de fuera adentro con la media de los vecinos
            std::vector<char> left = hol; bool more = true;
            while (more) {
                more = false; std::vector<char> nx = left;
                for (int y = 0; y < h; ++y) for (int x = 0; x < w; ++x) {
                    const size_t i = size_t(y) * w + x; if (!left[i]) continue;
                    float r = 0, g = 0, b = 0; int c = 0;
                    for (int j = -1; j <= 1; ++j) for (int d = -1; d <= 1; ++d) { const int a = x + d, e = y + j; if (a < 0 || e < 0 || a >= w || e >= h) continue; const size_t q = size_t(e) * w + a; if (!left[q]) { r += im.r[q]; g += im.g[q]; b += im.b[q]; ++c; } }
                    if (c) { im.r[i] = r / c; im.g[i] = g / c; im.b[i] = b / c; nx[i] = 0; more = true; }
                }
                left = nx;
            }
            for (size_t i = 0; i < n; ++i) f[i] = valid[size_t(rnd.bounded(int(valid.size())))];
        }
        auto dist = [&](int p, int q, float lim) {
            const int px = p % w, py = p / w, qx = q % w, qy = q / w; float s = 0;
            for (int j = -R; j <= R; ++j) { for (int i = -R; i <= R; ++i) {
                const int a = px + i, b = py + j; if (a < 0 || b < 0 || a >= w || b >= h) continue;
                const size_t u = size_t(b) * w + a, v = size_t(qy + j) * w + qx + i;
                const float dr = im.r[u] - ref.r[v], dg = im.g[u] - ref.g[v], db = im.b[u] - ref.b[v]; s += dr * dr + dg * dg + db * db; }
                if (s > lim) return s; }
            return s;
        };
        const int rounds = lv == 0 ? 5 : 10;
        for (int it = 0; it < rounds; ++it) {
            std::vector<float> cost(n, 0);
            for (int p : todo) cost[size_t(p)] = dist(p, f[size_t(p)], 1e9f);
            for (int pass = 0; pass < 3; ++pass) {
                const bool fw = pass % 2 == 0; const int s = fw ? -1 : 1;
                for (size_t z = 0; z < todo.size(); ++z) {
                    const int p = todo[fw ? z : todo.size() - 1 - z], x = p % w, y = p / w;
                    auto test = [&](int tx, int ty) {
                        if (tx < R || ty < R || tx >= w - R || ty >= h - R) return;
                        const int t = ty * w + tx; if (!good[size_t(t)] || t == f[size_t(p)]) return;
                        const float d = dist(p, t, cost[size_t(p)]); if (d < cost[size_t(p)]) { cost[size_t(p)] = d; f[size_t(p)] = t; }
                    };
                    if (x + s >= 0 && x + s < w) { const int t = f[size_t(p + s)]; test(t % w - s, t / w); }
                    if (y + s >= 0 && y + s < h) { const int t = f[size_t(p + s * w)]; test(t % w, t / w - s); }
                    for (int rad = qMax(w, h); rad >= 1; rad /= 2) { const int t = f[size_t(p)]; test(t % w + rnd.bounded(-rad, rad + 1), t / w + rnd.bounded(-rad, rad + 1)); }
                }
            }
            // Cada píxel del hueco es la media, ponderada por parecido, de los trozos que lo cubren
            V r(n, 0), g(n, 0), b(n, 0), ww(n, 0);
            for (int p : todo) {
                const int px = p % w, py = p / w, q = f[size_t(p)], qx = q % w, qy = q / w; const float wt = std::exp(-cost[size_t(p)] / 0.35f) + 1e-6f;
                for (int j = -R; j <= R; ++j) for (int i = -R; i <= R; ++i) {
                    const int a = px + i, e = py + j; if (a < 0 || e < 0 || a >= w || e >= h) continue;
                    const size_t u = size_t(e) * w + a, v = size_t(qy + j) * w + qx + i; if (!hol[u]) continue;
                    r[u] += wt * ref.r[v]; g[u] += wt * ref.g[v]; b[u] += wt * ref.b[v]; ww[u] += wt; }
            }
            for (size_t i = 0; i < n; ++i) if (hol[i] && ww[i] > 0) { im.r[i] = r[i] / ww[i]; im.g[i] = g[i] / ww[i]; im.b[i] = b[i] / ww[i]; }
        }
        cur = im; nn = f; pw = w; ph = h;
    }
    QImage fill(cur.w, cur.h, QImage::Format_ARGB32);
    for (int y = 0; y < cur.h; ++y) { auto *l = reinterpret_cast<QRgb *>(fill.scanLine(y)); for (int x = 0; x < cur.w; ++x) { const size_t i = size_t(y) * cur.w + x; l[x] = qRgb(int(qBound(0.f, cur.r[i], 1.f) * 255 + .5f), int(qBound(0.f, cur.g[i], 1.f) * 255 + .5f), int(qBound(0.f, cur.b[i], 1.f) * 255 + .5f)); } }
    fill = fill.scaled(roi.size(), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_RGB32);
    // Costura: transición de unos píxeles para que no se note el borde
    const int soft = qMax(1, int(2 / k));
    const V a = box(fromGray(mask.copy(roi)), roi.width(), roi.height(), soft);
    for (int y = 0; y < roi.height(); ++y) {
        auto *d = reinterpret_cast<QRgb *>(src.scanLine(roi.y() + y)) + roi.x(); auto *s = reinterpret_cast<const QRgb *>(fill.constScanLine(y)); const uchar *m = mask.constScanLine(roi.y() + y) + roi.x();
        for (int x = 0; x < roi.width(); ++x) {
            const float t = m[x] > 127 ? 1.f : qMin(1.f, a[size_t(y) * roi.width() + x] * 2);
            if (t > 0) d[x] = qRgb(int(qRed(d[x]) + (qRed(s[x]) - qRed(d[x])) * t), int(qGreen(d[x]) + (qGreen(s[x]) - qGreen(d[x])) * t), int(qBlue(d[x]) + (qBlue(s[x]) - qBlue(d[x])) * t));
        }
    }
    return src;
}

QVariantList ImageLab::parseTsv(const QString &tsv) {
    QVariantList out;
    for (const QString &ln : tsv.split('\n')) {        // level page block par line word left top width height conf text
        const QStringList c = ln.split('\t');
        if (c.size() < 12 || c[0] != "5" || c[10].toDouble() < 45) continue;
        const QString t = c.mid(11).join('\t').trimmed();
        if (t.isEmpty()) continue;
        out << QVariantMap{{"t", t}, {"x", c[6].toInt()}, {"y", c[7].toInt()}, {"w", c[8].toInt()}, {"h", c[9].toInt()}, {"line", c[2] + "." + c[3] + "." + c[4]}};
    }
    return out;
}

bool ImageLab::canRead() const { return !QStandardPaths::findExecutable("tesseract").isEmpty(); }

QImage ImageLab::load(const QString &path) {
    QImageReader r(path); r.setAutoTransform(true);
    if (const QSize s = r.size(); s.isValid() && qMax(s.width(), s.height()) > kMaxLoad) r.setScaledSize(s.scaled(kMaxLoad, kMaxLoad, Qt::KeepAspectRatio));
    return r.read();
}
QString ImageLab::tempPath(const QString &tag) {
    QString d = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (d.isEmpty()) d = QDir::tempPath();
    d += "/bc-imagen";
    QDir().mkpath(d); QFile::setPermissions(d, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    return d + "/" + tag + "-" + QString::number(QCoreApplication::applicationPid()) + "-" + QString::number(QDateTime::currentMSecsSinceEpoch()) + ".png";
}
void ImageLab::discard() {
    QDir d(QFileInfo(tempPath("x")).absolutePath());
    for (const QString &f : d.entryList({"*-" + QString::number(QCoreApplication::applicationPid()) + "-*.png"}, QDir::Files)) d.remove(f);
}

void ImageLab::readText(const QString &path) {
    const QString exe = QStandardPaths::findExecutable("tesseract");
    if (exe.isEmpty()) { emit failed(path, tr("Falta el paquete «tesseract» para leer texto en las fotos")); return; }
    begin();
    QPointer<ImageLab> self(this);
    QThreadPool::globalInstance()->start([self, path, exe] {
        if (Proc::leaving()) return;
        // Texto pequeño: se amplía hasta 2000 px de lado para que lo lea mejor; las cajas vuelven a píxeles de la imagen
        QImage i = load(path); QVariantList words; QString err;
        if (i.isNull()) err = tr("No se puede abrir la imagen");
        else {
            const int side = qMax(i.width(), i.height()); const double k = side < 1400 ? qMin(3.0, 2000.0 / side) : side > 3200 ? 3200.0 / side : 1;
            const QString tmp = tempPath("texto");
            const QSize full = i.size();
            i.convertToFormat(QImage::Format_Grayscale8).scaled(QSize(qRound(full.width() * k), qRound(full.height() * k)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).save(tmp);
            QProcess p; p.start(exe, {tmp, "-", "-l", "spa+eng", "--psm", "11", "tsv"});
            bool ok = Proc::wait(p, 60000) && p.exitCode() == 0;
            if (!ok && !Proc::leaving()) { p.start(exe, {tmp, "-", "--psm", "11", "tsv"}); ok = Proc::wait(p, 60000) && p.exitCode() == 0; }   // sin los idiomas: el que haya
            if (ok) for (const QVariant &v : parseTsv(QString::fromUtf8(p.readAllStandardOutput()))) {
                QVariantMap m = v.toMap(); for (const char *c : {"x", "w"}) m[c] = m[c].toDouble() / (full.width() * k); for (const char *c : {"y", "h"}) m[c] = m[c].toDouble() / (full.height() * k); words << m; }
            else err = tr("No se pudo leer el texto");
            QFile::remove(tmp);
        }
        QMetaObject::invokeMethod(qApp, [self, path, words, err] { if (!self) return; self->end(); if (err.isEmpty()) emit self->textReady(path, words); else emit self->failed(path, err); });
    });
}

void ImageLab::liftSubject(const QString &path) {
    begin();
    QPointer<ImageLab> self(this);
    QThreadPool::globalInstance()->start([self, path] {
        const QImage i = load(path); const QImage m = i.isNull() ? QImage() : subjectMask(i);
        QString cut, glow; QRect boxR; QRectF part;
        if (!m.isNull()) {
            QImage o = i.convertToFormat(QImage::Format_ARGB32);
            for (int y = 0; y < o.height(); ++y) { auto *l = reinterpret_cast<QRgb *>(o.scanLine(y)); const uchar *a = m.constScanLine(y);
                for (int x = 0; x < o.width(); ++x) { l[x] = (l[x] & 0xffffff) | (uint(a[x]) << 24); if (a[x] > 24) boxR |= QRect(x, y, 1, 1); } }
            // Contorno luminoso que recorre la silueta (a 900 px de lado basta)
            const QSize gs = i.size().scaled(900, 900, Qt::KeepAspectRatio);
            const V a = fromGray(m.scaled(gs, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8));
            const V b1 = box(a, gs.width(), gs.height(), 2), b2 = box(box(a, gs.width(), gs.height(), 6), gs.width(), gs.height(), 6);
            QImage g(gs, QImage::Format_ARGB32_Premultiplied);
            for (int y = 0; y < gs.height(); ++y) { auto *l = reinterpret_cast<QRgb *>(g.scanLine(y)); for (int x = 0; x < gs.width(); ++x) { const size_t k = size_t(y) * gs.width() + x;
                const float line = qMin(1.f, 4 * b1[k] * (1 - b1[k]) * 1.2f), halo = b2[k] * (1 - a[k]) * 0.9f; const int v = int(255 * qMin(1.f, line * 0.95f + halo)); l[x] = qRgba(v, v, v, v); } }
            cut = tempPath("sujeto"); glow = tempPath("contorno");
            part = QRectF(double(boxR.x()) / o.width(), double(boxR.y()) / o.height(), double(boxR.width()) / o.width(), double(boxR.height()) / o.height());
            if (!o.copy(boxR).save(cut) || !g.save(glow)) cut.clear();
        }
        QMetaObject::invokeMethod(qApp, [self, path, cut, glow, part] { if (!self) return; self->end(); if (cut.isEmpty()) emit self->failed(path, tr("No se distingue un sujeto claro en esta foto")); else emit self->subjectReady(path, cut, glow, part); });
    });
}

void ImageLab::erase(const QString &path, const QVariantList &from) {
    const QVariantList strokes = plain(from).toList(); begin();
    QPointer<ImageLab> self(this);
    QThreadPool::globalInstance()->start([self, path, strokes] {
        const QImage i = load(path); QString out;
        if (!i.isNull()) {
            QImage m(i.size(), QImage::Format_Grayscale8); m.fill(0);
            QPainter p(&m); p.setRenderHint(QPainter::Antialiasing);
            for (const QVariant &v : strokes) {
                const QVariantMap s = v.toMap(); const QVariantList c = s["pts"].toList(); const double r = qMax(1.0, s["r"].toDouble() * i.width());
                QPainterPath pa; for (int k = 0; k + 1 < c.size(); k += 2) { const QPointF q(c[k].toDouble() * i.width(), c[k + 1].toDouble() * i.height()); if (k) pa.lineTo(q); else { pa.moveTo(q); pa.lineTo(q + QPointF(0.01, 0)); } }
                p.setPen(QPen(Qt::white, 2 * r, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin)); p.drawPath(pa);
            }
            p.end();
            out = tempPath("borrado"); if (!inpaint(i, m).save(out)) out.clear();
        }
        QMetaObject::invokeMethod(qApp, [self, path, out] { if (!self) return; self->end(); if (out.isEmpty()) emit self->failed(path, tr("No se pudo editar la imagen")); else emit self->erased(path, out); });
    });
}

bool ImageLab::saveCopy(const QString &from, const QString &original, const QString &suffix) {
    const QFileInfo o(original);
    for (int n = 1; n < 1000; ++n) {
        const QString to = o.absolutePath() + "/" + o.completeBaseName() + " (" + suffix + (n > 1 ? " " + QString::number(n) : QString()) + ").png";
        if (!QFileInfo::exists(to)) return QFile::copy(from, to);
    }
    return false;
}
void ImageLab::copyImage(const QString &path) {
    const QString exe = QStandardPaths::findExecutable("wl-copy");
    if (exe.isEmpty()) return;
    auto *p = new QProcess(this);
    p->setStandardInputFile(path);
    connect(p, &QProcess::finished, p, &QObject::deleteLater);
    p->start(exe, {"--type", "image/png"});
}

// ————— Recuerdos: fotos agrupadas por día y por mes, sin salir del equipo —————
QByteArray ImageLab::exifOf(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QString ext = QFileInfo(path).suffix().toLower();
    if (ext != "heic" && ext != "heif" && ext != "avif") return f.read(65536);
    // En las fotos del iPhone el bloque puede estar en cualquier sitio del archivo
    const qint64 n = qMin<qint64>(f.size(), 64 << 20);
    const uchar *p = f.map(0, n);
    if (!p) return {};
    const QByteArray all = QByteArray::fromRawData(reinterpret_cast<const char *>(p), n), mark("Exif\0\0", 6);
    for (qsizetype i = all.indexOf(mark); i >= 0; i = all.indexOf(mark, i + 6)) {
        const QByteArray t = all.mid(i + 6, 4);
        if (t == QByteArray("MM\0*", 4) || t == QByteArray("II*\0", 4)) { const QByteArray raw = all.mid(i + 6, 65536); return QByteArray(raw.constData(), raw.size()); }
    }
    return {};
}
QDateTime ImageLab::takenAt(const QString &path) {
    // La fecha de la foto va en claro al principio del archivo (EXIF: «AAAA:MM:DD HH:MM:SS»); si no hay, la del archivo
    if (const QByteArray d0 = exifOf(path); !d0.isEmpty()) {
        static const QRegularExpression re("((?:19|20)\\d\\d):(\\d\\d):(\\d\\d) (\\d\\d):(\\d\\d):(\\d\\d)");
        const auto m = re.match(QString::fromLatin1(d0));
        const QDateTime d(QDate(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt()), QTime(m.captured(4).toInt(), m.captured(5).toInt(), m.captured(6).toInt()));
        if (m.hasMatch() && d.isValid()) return d;
    }
    return QFileInfo(path).lastModified();
}
QVariantList ImageLab::groupMemories(QList<QPair<QDateTime, QString>> photos, const QDate &today) {
    std::sort(photos.begin(), photos.end());
    const QLocale loc = bcLocale();
    QMap<QDate, QStringList> days, months; QStringList onThisDay; int years = 0, lastYear = 0;
    for (const auto &p : photos) {
        const QDate d = p.first.date();
        days[d] << p.second; months[QDate(d.year(), d.month(), 1)] << p.second;
        if (d.month() == today.month() && d.day() == today.day() && d.year() < today.year()) { onThisDay << p.second; if (d.year() != lastYear) { ++years; lastYear = d.year(); } }
    }
    auto pick = [](const QStringList &l) {      // como mucho 24 fotos, repartidas por todo el recuerdo
        if (l.size() <= 24) return l;
        QStringList o; for (int i = 0; i < 24; ++i) o << l[int(qint64(i) * l.size() / 24)]; return o; };
    auto cap = [](QString s) { if (!s.isEmpty()) s[0] = s[0].toUpper(); return s; };
    QVariantList out;
    auto add = [&](const QString &title, const QString &sub, const QStringList &l) { out << QVariantMap{{"title", title}, {"subtitle", sub}, {"paths", pick(l)}, {"count", l.size()}}; };
    if (!onThisDay.isEmpty()) add(tr("Tal día como hoy"), years > 1 ? tr("%1 años de recuerdos").arg(years) : loc.toString(QDate(lastYear, today.month(), today.day()), bcEnglish() ? "MMMM d, yyyy" : "d 'de' MMMM 'de' yyyy"), onThisDay);
    for (auto it = months.constEnd(); it != months.constBegin() && out.size() < 24;) {
        --it;
        if (it.value().size() >= 3) add(cap(loc.standaloneMonthName(it.key().month())), QString::number(it.key().year()), it.value());
        for (auto d = days.constEnd(); d != days.constBegin();) {
            --d;
            if (d.key().year() == it.key().year() && d.key().month() == it.key().month() && d.value().size() >= 5 && d.value().size() < it.value().size())
                add(cap(loc.toString(d.key(), bcEnglish() ? "dddd, MMMM d" : "dddd, d 'de' MMMM")), QString::number(d.key().year()), d.value());
        }
    }
    return out;
}
void ImageLab::findMemories(const QString &dir) {
    begin();
    QPointer<ImageLab> self(this);
    QThreadPool::globalInstance()->start([self, dir] {
        QList<QPair<QDateTime, QString>> l;
        QDirIterator it(dir, {"*.jpg", "*.jpeg", "*.png", "*.webp", "*.heic", "*.avif"}, QDir::Files | QDir::Readable, QDirIterator::Subdirectories);
        while (it.hasNext() && l.size() < 5000) { const QString f = it.next(); l << QPair<QDateTime, QString>(takenAt(f), f); }
        const QVariantList m = groupMemories(l, QDate::currentDate());
        QMetaObject::invokeMethod(qApp, [self, m] { if (!self) return; self->end(); emit self->memoriesReady(m); });
    });
}
