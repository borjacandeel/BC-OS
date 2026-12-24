#include "qrcode.h"
#include <QPainter>
#include <cmath>
#include <cstdlib>

// Corrección M, versiones 1 a 30: palabras de corrección por bloque y número de bloques
static const int kEcc[31] = {0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28};
static const int kBlocks[31] = {0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29};

static int rawModules(int v) {
    int r = (16 * v + 128) * v + 64;
    if (v >= 2) { const int n = v / 7 + 2; r -= (25 * n - 10) * n - 55; if (v >= 7) r -= 36; }
    return r;
}
static quint8 mul(quint8 x, quint8 y) { int z = 0; for (int i = 7; i >= 0; --i) { z = (z << 1) ^ ((z >> 7) * 0x11D); z ^= ((y >> i) & 1) * x; } return quint8(z); }
static QByteArray divisor(int degree) {
    QByteArray r(degree, 0); r[degree - 1] = 1; quint8 root = 1;
    for (int i = 0; i < degree; ++i) { for (int j = 0; j < degree; ++j) { r[j] = char(mul(quint8(r[j]), root)); if (j + 1 < degree) r[j] = char(r[j] ^ r[j + 1]); } root = mul(root, 2); }
    return r;
}
static QByteArray remainder(const QByteArray &data, const QByteArray &div) {
    QByteArray r(div.size(), 0);
    for (const char b : data) { const quint8 f = quint8(b ^ r[0]); r.remove(0, 1); r.append(char(0)); for (int i = 0; i < r.size(); ++i) r[i] = char(quint8(r[i]) ^ mul(quint8(div[i]), f)); }
    return r;
}
namespace {
struct Maker {
    int v, n; QList<bool> on, fixed;
    explicit Maker(int version) : v(version), n(version * 4 + 17), on(n * n, false), fixed(n * n, false) {}
    void put(int x, int y, bool d) { on[y * n + x] = d; fixed[y * n + x] = true; }
    void finder(int cx, int cy) {
        for (int dy = -4; dy <= 4; ++dy) for (int dx = -4; dx <= 4; ++dx) {
            const int x = cx + dx, y = cy + dy, d = qMax(std::abs(dx), std::abs(dy)); if (x >= 0 && x < n && y >= 0 && y < n) put(x, y, d != 2 && d != 4); }
    }
    QList<int> aligns() const {
        if (v == 1) return {};
        const int c = v / 7 + 2, step = (v * 8 + c * 3 + 5) / (c * 4 - 4) * 2; QList<int> r;
        for (int i = 0, p = n - 7; i < c - 1; ++i, p -= step) r.prepend(p);
        r.prepend(6); return r;
    }
    void format(int mask) {
        const int d = mask;                                // nivel M = 00
        int rem = d; for (int i = 0; i < 10; ++i) rem = (rem << 1) ^ ((rem >> 9) * 0x537);
        const int b = (d << 10 | rem) ^ 0x5412; const auto bit = [b](int i) { return ((b >> i) & 1) != 0; };
        for (int i = 0; i <= 5; ++i) put(8, i, bit(i));
        put(8, 7, bit(6)); put(8, 8, bit(7)); put(7, 8, bit(8));
        for (int i = 9; i < 15; ++i) put(14 - i, 8, bit(i));
        for (int i = 0; i < 8; ++i) put(n - 1 - i, 8, bit(i));
        for (int i = 8; i < 15; ++i) put(8, n - 15 + i, bit(i));
        put(8, n - 8, true);
    }
    void patterns() {
        for (int i = 0; i < n; ++i) { put(6, i, i % 2 == 0); put(i, 6, i % 2 == 0); }
        finder(3, 3); finder(n - 4, 3); finder(3, n - 4);
        const QList<int> a = aligns(); const int c = a.size();
        for (int i = 0; i < c; ++i) for (int j = 0; j < c; ++j) {
            if ((i == 0 && j == 0) || (i == 0 && j == c - 1) || (i == c - 1 && j == 0)) continue;
            for (int dy = -2; dy <= 2; ++dy) for (int dx = -2; dx <= 2; ++dx) put(a[i] + dx, a[j] + dy, qMax(std::abs(dx), std::abs(dy)) != 1); }
        format(0);
        if (v < 7) return;
        int rem = v; for (int i = 0; i < 12; ++i) rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
        const long bits = long(v) << 12 | rem;
        for (int i = 0; i < 18; ++i) { const bool b = (bits >> i) & 1; const int x = n - 11 + i % 3, y = i / 3; put(x, y, b); put(y, x, b); }
    }
    void words(const QByteArray &all) {
        int i = 0;
        for (int right = n - 1; right >= 1; right -= 2) {
            if (right == 6) right = 5;
            for (int k = 0; k < n; ++k) for (int j = 0; j < 2; ++j) {
                const int x = right - j; const bool up = ((right + 1) & 2) == 0; const int y = up ? n - 1 - k : k;
                if (!fixed[y * n + x] && i < all.size() * 8) { on[y * n + x] = (quint8(all[i >> 3]) >> (7 - (i & 7))) & 1; ++i; } }
        }
    }
    void mask(int m) {
        for (int y = 0; y < n; ++y) for (int x = 0; x < n; ++x) {
            if (fixed[y * n + x]) continue;
            bool f = false;
            switch (m) { case 0: f = (x + y) % 2 == 0; break; case 1: f = y % 2 == 0; break; case 2: f = x % 3 == 0; break; case 3: f = (x + y) % 3 == 0; break;
                case 4: f = (x / 3 + y / 2) % 2 == 0; break; case 5: f = x * y % 2 + x * y % 3 == 0; break; case 6: f = (x * y % 2 + x * y % 3) % 2 == 0; break; default: f = ((x + y) % 2 + x * y % 3) % 2 == 0; }
            if (f) on[y * n + x] = !on[y * n + x];
        }
    }
    int penalty() const {
        int p = 0, dark = 0;
        for (int dir = 0; dir < 2; ++dir) for (int a = 0; a < n; ++a) {
            int run = 0; bool last = false; quint32 hist = 0;
            for (int b = 0; b < n; ++b) {
                const bool c = dir ? on[b * n + a] : on[a * n + b];
                if (b && c == last) { if (++run == 5) p += 3; else if (run > 5) ++p; } else { run = 1; last = c; }
                hist = ((hist << 1) | (c ? 1 : 0)) & 0x7ff;
                if (b >= 10 && (hist == 0x05d || hist == 0x5d0)) p += 40;      // parecido a una esquina
                if (!dir && c) ++dark;
            } }
        for (int y = 0; y + 1 < n; ++y) for (int x = 0; x + 1 < n; ++x) { const bool c = on[y * n + x]; if (c == on[y * n + x + 1] && c == on[(y + 1) * n + x] && c == on[(y + 1) * n + x + 1]) p += 3; }
        return p + 10 * (std::abs(dark * 20 - n * n * 10) / (n * n));
    }
};
}
QrMatrix QrMatrix::encode(const QByteArray &data) {
    int v = 1, cap = 0;
    for (; v <= 30; ++v) { cap = rawModules(v) / 8 - kEcc[v] * kBlocks[v]; if (4 + (v < 10 ? 8 : 16) + data.size() * 8 <= cap * 8) break; }
    if (v > 30 || data.isEmpty()) return {};
    QByteArray w; quint32 acc = 0; int have = 0;
    const auto add = [&](quint32 value, int len) { for (int i = len - 1; i >= 0; --i) { acc = (acc << 1) | ((value >> i) & 1); if (++have == 8) { w.append(char(acc)); acc = 0; have = 0; } } };
    add(4, 4); add(quint32(data.size()), v < 10 ? 8 : 16);
    for (const char c : data) add(quint8(c), 8);
    add(0, qMin(4, cap * 8 - (int(w.size()) * 8 + have))); if (have) add(0, 8 - have);
    for (quint8 pad = 0xEC; w.size() < cap; pad ^= 0xEC ^ 0x11) w.append(char(pad));
    // Bloques con su corrección, intercalados
    const int raw = rawModules(v) / 8, nb = kBlocks[v], ec = kEcc[v], shortN = nb - raw % nb, shortLen = raw / nb;
    QList<QByteArray> blocks; const QByteArray div = divisor(ec);
    for (int i = 0, k = 0; i < nb; ++i) { const int len = shortLen - ec + (i < shortN ? 0 : 1); QByteArray d = w.mid(k, len); k += len; const QByteArray e = remainder(d, div); if (i < shortN) d.append(char(0)); blocks << d + e; }
    QByteArray all; for (int i = 0; i < blocks[0].size(); ++i) for (int j = 0; j < nb; ++j) if (i != shortLen - ec || j >= shortN) all.append(blocks[j][i]);
    Maker m(v); m.patterns(); m.words(all);
    int best = 0, least = 0x7fffffff;
    for (int k = 0; k < 8; ++k) { m.mask(k); m.format(k); const int p = m.penalty(); if (p < least) { least = p; best = k; } m.mask(k); }
    m.mask(best); m.format(best);
    return {m.n, m.on};
}

QrCode::QrCode(QQuickItem *parent) : QQuickPaintedItem(parent) { setAntialiasing(false); connect(this, &QrCode::changed, this, [this] { update(); }); }
void QrCode::setText(const QString &t) { if (t == m_text) return; m_text = t; m_m = QrMatrix::encode(t.toUtf8()); emit changed(); }
void QrCode::paint(QPainter *p) {
    if (!m_m.side) return;
    // Cada cuadro, un número entero de píxeles de la pantalla: sin rayas finas entre ellos
    const qreal dpr = p->device()->devicePixelRatio(), px = qMin(width(), height()) * dpr; const int cell = qMax(1, int(px / m_m.side)); const qreal off = std::floor((px - cell * m_m.side) / 2);
    p->scale(1 / dpr, 1 / dpr); p->translate(off, off);
    for (int y = 0; y < m_m.side; ++y) for (int x = 0; x < m_m.side;) { if (!m_m.at(x, y)) { ++x; continue; } int e = x; while (e < m_m.side && m_m.at(e, y)) ++e; p->fillRect(QRect(x * cell, y * cell, (e - x) * cell, cell), m_color); x = e; }
}
