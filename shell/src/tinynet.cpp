#include "tinynet.h"
#include <QThread>
#include <QtEndian>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>
#include <memory>
#include <qfloat16.h>
#include <thread>

namespace {
struct Tensor { int c = 0, h = 0, w = 0; std::shared_ptr<std::vector<float>> v; };

template <typename F> void parallel(int n, F &&f) {
    const int th = std::clamp(QThread::idealThreadCount(), 1, 8);
    if (th == 1 || n < 2) { for (int i = 0; i < n; ++i) f(i); return; }
    std::atomic<int> next{0};
    auto work = [&] { for (int i; (i = next++) < n;) f(i); };
    std::vector<std::thread> t;
    for (int k = 1; k < std::min(th, n); ++k) t.emplace_back(work);
    work();
    for (auto &x : t) x.join();
}

Tensor conv(const Tensor &a, int oc, int k, int dil, const float *w) {
    const int p = (k / 2) * dil, W = a.w + 2 * p, H = a.h + 2 * p, h = a.h, wd = a.w, ic = a.c;
    std::vector<float> pad;                                // entrada con margen de ceros
    const float *in = a.v->data();
    if (p) {
        pad.assign(size_t(ic) * W * H, 0.f);
        for (int c = 0; c < ic; ++c) for (int y = 0; y < h; ++y) std::memcpy(&pad[(size_t(c) * H + y + p) * W + p], in + (size_t(c) * h + y) * wd, size_t(wd) * sizeof(float));
        in = pad.data();
    }
    Tensor o{oc, h, wd, std::make_shared<std::vector<float>>(size_t(oc) * h * wd)};
    const float *bias = w + size_t(oc) * ic * k * k;
    parallel(oc, [&](int c) {
        float *dst = o.v->data() + size_t(c) * h * wd;
        std::fill(dst, dst + size_t(h) * wd, bias[c]);
        for (int y = 0; y < h; ++y) {
            float *__restrict d = dst + size_t(y) * wd;
            for (int i = 0; i < ic; ++i) {
                const float *q = w + (size_t(c) * ic + i) * k * k;
                const float *r = in + (size_t(i) * H + y) * W;
                if (k == 1) { const float w0 = q[0]; for (int x = 0; x < wd; ++x) d[x] += w0 * r[x]; continue; }
                const float *a0 = r, *a1 = r + size_t(dil) * W, *a2 = r + size_t(2 * dil) * W;
                const float q0 = q[0], q1 = q[1], q2 = q[2], q3 = q[3], q4 = q[4], q5 = q[5], q6 = q[6], q7 = q[7], q8 = q[8];
                const int e = dil, f = 2 * dil;
                for (int x = 0; x < wd; ++x)
                    d[x] += q0 * a0[x] + q1 * a0[x + e] + q2 * a0[x + f] + q3 * a1[x] + q4 * a1[x + e] + q5 * a1[x + f] + q6 * a2[x] + q7 * a2[x + e] + q8 * a2[x + f];
            }
        }
    });
    return o;
}

Tensor pool(const Tensor &a) {
    Tensor o{a.c, (a.h + 1) / 2, (a.w + 1) / 2, nullptr};
    o.v = std::make_shared<std::vector<float>>(size_t(o.c) * o.h * o.w);
    for (int c = 0; c < a.c; ++c) for (int y = 0; y < o.h; ++y) {
        const float *r0 = a.v->data() + (size_t(c) * a.h + 2 * y) * a.w, *r1 = 2 * y + 1 < a.h ? r0 + a.w : r0;
        float *d = o.v->data() + (size_t(c) * o.h + y) * o.w;
        for (int x = 0; x < o.w; ++x) { const int e = std::min(2 * x + 1, a.w - 1); d[x] = std::max(std::max(r0[2 * x], r0[e]), std::max(r1[2 * x], r1[e])); }
    }
    return o;
}

Tensor resize(const Tensor &a, int h, int w) {             // bilineal con centros de píxel, como PyTorch
    if (a.h == h && a.w == w) return a;
    Tensor o{a.c, h, w, std::make_shared<std::vector<float>>(size_t(a.c) * h * w)};
    auto axis = [](int n, int m, std::vector<int> &lo, std::vector<int> &hi, std::vector<float> &t) {
        for (int i = 0; i < n; ++i) { const float s = std::max(0.f, (i + 0.5f) * m / n - 0.5f); const int l = std::min(int(s), m - 1); lo.push_back(l); hi.push_back(std::min(l + 1, m - 1)); t.push_back(s - l); }
    };
    std::vector<int> xl, xh, yl, yh; std::vector<float> xt, yt;
    axis(w, a.w, xl, xh, xt); axis(h, a.h, yl, yh, yt);
    parallel(a.c, [&](int c) {
        const float *s = a.v->data() + size_t(c) * a.h * a.w; float *d = o.v->data() + size_t(c) * h * w;
        for (int y = 0; y < h; ++y) {
            const float *r0 = s + size_t(yl[size_t(y)]) * a.w, *r1 = s + size_t(yh[size_t(y)]) * a.w; const float ty = yt[size_t(y)];
            for (int x = 0; x < w; ++x) { const size_t i = size_t(x); const float u = r0[xl[i]] + (r0[xh[i]] - r0[xl[i]]) * xt[i], v = r1[xl[i]] + (r1[xh[i]] - r1[xl[i]]) * xt[i]; d[size_t(y) * w + i] = u + (v - u) * ty; }
        }
    });
    return o;
}
}

std::vector<float> TinyNet::run(const std::vector<float> &input) const {
    const auto *b = reinterpret_cast<const uchar *>(m_data.constData()); const qsizetype len = m_data.size();
    if (len < 20 || std::memcmp(b, "BCNN1", 5) != 0 || input.size() != size_t(3) * Side * Side) return {};
    qsizetype at = 8;
    auto u32 = [&]() -> quint32 { if (at + 4 > len) { at = len + 1; return 0; } const quint32 v = qFromLittleEndian<quint32>(b + at); at += 4; return v; };
    struct Op { quint32 kind, dst, a, b, ci, co, k, dil, h, w, off; std::vector<quint32> src; };
    const quint32 nOps = u32(), nT = u32(), out = u32();
    if (nOps > 4096 || nT > 4096 || out >= nT) return {};
    std::vector<Op> ops; std::vector<int> last(nT, -1);
    for (quint32 i = 0; i < nOps; ++i) {
        Op o{}; o.kind = u32(); o.dst = u32(); o.a = u32(); o.b = u32(); o.ci = u32(); o.co = u32(); o.k = u32(); o.dil = u32(); o.h = u32(); o.w = u32(); o.off = u32();
        const quint32 n = u32();
        if (o.kind == 5) for (quint32 j = 0; j < n && j < 64; ++j) o.src.push_back(u32()); else o.src = {o.a};
        if (o.kind == 6) o.src.push_back(o.b);
        if (at > len || o.dst >= nT) return {};
        for (quint32 s : o.src) { if (s >= nT) return {}; last[s] = int(i); }
        ops.push_back(o);
    }
    const qsizetype weights = (len - at) / 2;              // los pesos van detrás de las operaciones
    std::vector<Tensor> t(nT);
    t[0] = {3, Side, Side, std::make_shared<std::vector<float>>(input)};
    for (size_t i = 0; i < ops.size(); ++i) {
        const Op &o = ops[i];
        for (quint32 s : o.src) if (!t[s].v) return {};
        const Tensor &a = t[o.src[0]];
        Tensor r;
        if (o.kind == 1) {
            const size_t n = size_t(o.co) * o.ci * o.k * o.k + o.co;
            if ((o.k != 1 && o.k != 3) || int(o.ci) != a.c || qsizetype(o.off + n) > weights) return {};
            std::vector<float> w(n);
            const uchar *p = b + at + qsizetype(o.off) * 2;
            for (size_t j = 0; j < n; ++j) { qfloat16 f; const quint16 bits = qFromLittleEndian<quint16>(p + j * 2); std::memcpy(&f, &bits, 2); w[j] = float(f); }
            r = conv(a, int(o.co), int(o.k), std::max(1, int(o.dil)), w.data());
        } else if (o.kind == 2 || o.kind == 7) {
            r = {a.c, a.h, a.w, last[o.src[0]] == int(i) && a.v.use_count() == 1 ? a.v : std::make_shared<std::vector<float>>(*a.v)};
            if (o.kind == 2) for (float &v : *r.v) v = std::max(v, 0.f); else for (float &v : *r.v) v = 1 / (1 + std::exp(-v));
        } else if (o.kind == 3) r = pool(a);
        else if (o.kind == 4) r = resize(a, int(o.h), int(o.w));
        else if (o.kind == 5) {
            r = {0, a.h, a.w, std::make_shared<std::vector<float>>()};
            for (quint32 s : o.src) { if (t[s].h != a.h || t[s].w != a.w) return {}; r.c += t[s].c; r.v->insert(r.v->end(), t[s].v->begin(), t[s].v->end()); }
        } else if (o.kind == 6) {
            const Tensor &c = t[o.b]; if (c.v->size() != a.v->size()) return {};
            r = {a.c, a.h, a.w, std::make_shared<std::vector<float>>(*a.v)};
            for (size_t j = 0; j < r.v->size(); ++j) (*r.v)[j] += (*c.v)[j];
        } else return {};
        for (quint32 s : o.src) if (last[s] == int(i)) t[s] = {};
        t[o.dst] = r;
    }
    return t[out].v ? *t[out].v : std::vector<float>();
}
