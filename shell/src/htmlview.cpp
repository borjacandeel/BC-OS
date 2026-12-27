#include "htmlview.h"
#include <QAbstractTextDocumentLayout>
#include <QClipboard>
#include <QCoreApplication>
#include <QCursor>
#include <QDir>
#include <QFile>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QImageReader>
#include <QBuffer>
#include <QLibrary>
#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QNetworkReply>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QSGImageNode>
#include <QSGRectangleNode>
#include <QStandardPaths>
#include <QTextBlock>
#include <QTextDocument>
#include <QThreadPool>
#include <QUrl>

static constexpr int kTile = 512;
std::function<QByteArray(qint64, const QByteArray &)> HtmlView::cid;
struct HtmlState { QMutex lock, work; HtmlView *item = nullptr; std::unique_ptr<HtmlEngine> engine; QHash<QString, QImage> images; QHash<QString, QString> css; QStringList asked; qint64 message = 0; bool loaded = false; };
static QThreadPool *pool() { static QThreadPool *p = [] { auto *q = new QThreadPool(qApp); q->setMaxThreadCount(2); q->setStackSize(16 << 20); q->setExpiryTimeout(15000); return q; }(); return p; }

HtmlEngine *HtmlView::engine() {
    using Make = HtmlEngine *(*)(int); static const Make make = []() -> Make { QStringList at; if (const QString e = qEnvironmentVariable("BC_HTML"); !e.isEmpty()) at << e; at << QCoreApplication::applicationDirPath() + "/bc-html.so" << QCoreApplication::applicationDirPath() + "/../lib/bc/bc-html.so" << QStringLiteral("/usr/lib/bc/bc-html.so"); for (const QString &f : at) if (QFile::exists(f)) { QLibrary l(f); if (auto r = l.resolve("bc_html")) return reinterpret_cast<Make>(r); qWarning().noquote() << "[correo]" << l.errorString(); } return nullptr; }();
    return make ? make(kHtmlAbi) : nullptr;
}
QNetworkAccessManager *HtmlView::net() { static QNetworkAccessManager *n = [] { auto *m = new QNetworkAccessManager(qApp); auto *c = new QNetworkDiskCache(m); c->setCacheDirectory(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/bc/correo"); c->setMaximumCacheSize(80 << 20); m->setCache(c); return m; }(); return n; }

HtmlView::HtmlView(QQuickItem *p) : QQuickItem(p), m_accent("#0a84ff"), m_s(std::make_shared<HtmlState>()) {
    m_s->item = this; setFlag(ItemHasContents); setAcceptedMouseButtons(Qt::LeftButton | Qt::RightButton); setAcceptHoverEvents(true); m_late.setSingleShot(true); m_late.setInterval(90); connect(&m_late, &QTimer::timeout, this, [this] { m_relayout = true; polish(); }); m_anim.setInterval(8); connect(&m_anim, &QTimer::timeout, this, [this] { const qreal d = m_clock.restart() / 160.; bool more = false; for (Tile &t : m_tiles) if (t.fade < 1) { t.fade = std::min(1., t.fade + d); more = more || t.fade < 1; } if (!more) m_anim.stop(); update(); });
}
HtmlView::~HtmlView() { QMutexLocker l(&m_s->lock); m_s->item = nullptr; }
void HtmlView::setHtml(const QString &h) { if (h == m_html) return; m_html = h; m_ready = false; ++m_gen; ++m_job; m_page.reset(); m_tiles.clear(); m_a = m_b = -1; m_current = -1; m_at.clear(); m_marks.clear(); m_found.clear(); emit htmlChanged(); emit readyChanged(); reload(); }
void HtmlView::setZoom(qreal z) { z = std::clamp(z, .5, 3.); if (z == m_zoom) return; m_zoom = z; m_relayout = true; polish(); emit lookChanged(); }
void HtmlView::setDark(bool d) { if (d == m_dark) return; m_dark = d; if (m_page && !m_page->styled) { ++m_gen; tiles(); } emit lookChanged(); }
void HtmlView::setViewTop(qreal t) { if (t == m_top) return; m_top = t; tiles(); emit viewChanged(); }
void HtmlView::setViewHeight(qreal h) { if (h == m_tall) return; m_tall = h; tiles(); emit viewChanged(); }
qreal HtmlView::dpr() const { return window() ? window()->effectiveDevicePixelRatio() : qApp->devicePixelRatio(); }
void HtmlView::reload() { m_reload = true; polish(); }
void HtmlView::geometryChange(const QRectF &n, const QRectF &o) { QQuickItem::geometryChange(n, o); if (n.width() != o.width() && std::abs(n.width() - m_asked) > .5) { m_relayout = true; polish(); } }
void HtmlView::itemChange(ItemChange c, const ItemChangeData &d) { QQuickItem::itemChange(c, d); if (c == ItemDevicePixelRatioHasChanged || (c == ItemSceneChange && d.window)) { ++m_gen; tiles(); } }
void HtmlView::updatePolish() { if ((m_reload || m_relayout) && width() > 20 && !m_html.isEmpty()) arrange(); }

// ---- Componer ------------------------------------------------------------------------------------------------------------------------
static QImage decode(const QByteArray &d) { QByteArray b = d; QBuffer f(&b); f.open(QIODevice::ReadOnly); QImageReader r(&f); r.setAutoTransform(true); r.setDecideFormatFromContent(true); const QSize z = r.size(); if (z.isValid() && qint64(z.width()) * z.height() > 60000000) return {}; return r.read(); }
void HtmlView::arrange() {
    const bool load = m_reload; m_reload = m_relayout = false; m_asked = width(); { QMutexLocker l(&m_s->lock); m_s->message = m_message; if (load) { m_s->asked.clear(); } }
    const auto s = m_s; const QString html = m_html, family = m_family; const double px = m_px, w = width() / m_zoom; const qreal zoom = m_zoom, full = width(); const bool remote = m_remote, quotes = m_quotes; const int gen = ++m_job;
    pool()->start([=] {
        QMutexLocker work(&s->work); if (!s->engine) s->engine.reset(engine()); std::shared_ptr<HtmlPage> page;
        if (!s->engine) page = plain(html, w, family, px); else {
            if (load || !s->loaded) {
                HtmlAsk a; a.family = family; a.px = px; a.hideQuote = !quotes; a.remote = remote; HtmlState *st = s.get();
                a.size = [st](const QString &u) { QMutexLocker l(&st->lock); return QSizeF(st->images.value(u).size()); }; a.css = [st](const QString &u) { QMutexLocker l(&st->lock); if (!st->css.contains(u)) st->asked << u; return st->css.value(u); };
                a.want = [st](const QString &u) {
                    { QMutexLocker l(&st->lock); if (st->images.contains(u)) return; } QByteArray d; if (u.startsWith("data:", Qt::CaseInsensitive)) { const qsizetype c = u.indexOf(','); d = u.left(c).contains(";base64", Qt::CaseInsensitive) ? QByteArray::fromBase64(u.mid(c + 1).toLatin1()) : QByteArray::fromPercentEncoding(u.mid(c + 1).toLatin1()); }
                    else if (u.startsWith("cid:", Qt::CaseInsensitive)) { if (cid) d = cid(st->message, QUrl::fromPercentEncoding(u.mid(4).toUtf8()).toUtf8()); if (d.isEmpty()) return; } else { QMutexLocker l(&st->lock); if (!st->asked.contains(u)) st->asked << u; return; }
                    const QImage i = decode(d); QMutexLocker l(&st->lock); st->images[u] = i; };
                s->engine->load(html, a); s->loaded = true;
            }
            page = s->engine->run(w);
        }
        work.unlock(); const qreal scale = zoom * (page->width * zoom > full + 1 ? std::max(.5, full / (page->width * zoom)) : 1.);
        QMutexLocker l(&s->lock); if (!s->item) return; const QStringList urls = s->asked; QMetaObject::invokeMethod(s->item, [v = s->item, page, scale, gen, urls] { v->got(page, scale, gen); if (!urls.isEmpty()) v->want(urls); }, Qt::QueuedConnection);
    });
}
void HtmlView::got(std::shared_ptr<HtmlPage> p, qreal scale, int gen) {
    if (gen != m_job) return; m_page = std::move(p); m_scale = scale; ++m_gen; const qreal h = std::ceil(m_page->height * scale); if (m_a >= m_page->ops.size() || m_b >= m_page->ops.size()) m_a = m_b = -1; mark(); setImplicitHeight(h); emit pageChanged(); tiles();
}
void HtmlView::want(const QStringList &urls) {
    for (const QString &u : urls) {
        if (m_loading.contains(u)) continue; m_loading << u; QNetworkRequest q{QUrl(u)}; q.setTransferTimeout(20000); q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy); q.setAttribute(QNetworkRequest::CookieLoadControlAttribute, QNetworkRequest::Manual); q.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual); q.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::PreferCache); q.setHeader(QNetworkRequest::UserAgentHeader, "Mozilla/5.0");
        QNetworkReply *r = net()->get(q); connect(r, &QNetworkReply::downloadProgress, r, [r](qint64 n, qint64) { if (n > 20 << 20) r->abort(); });
        connect(r, &QNetworkReply::finished, this, [this, r, u] { r->deleteLater(); const QByteArray d = r->error() == QNetworkReply::NoError ? r->readAll() : QByteArray(); const bool css = r->header(QNetworkRequest::ContentTypeHeader).toString().contains("css"); const auto s = m_s; pool()->start([s, d, u, css] { const QImage i = css ? QImage() : decode(d); QMutexLocker l(&s->lock); if (css) s->css[u] = QString::fromUtf8(d); else s->images[u] = i; if (s->item) QMetaObject::invokeMethod(s->item, [v = s->item, css] { if (css) v->reload(); else if (!v->m_late.isActive()) v->m_late.start(); }, Qt::QueuedConnection); }); }); connect(this, &QObject::destroyed, r, &QNetworkReply::abort);
    }
}
std::shared_ptr<HtmlPage> HtmlView::plain(const QString &html, double w, const QString &family, double px) {
    auto p = std::make_shared<HtmlPage>(); QTextDocument d; QFont f(family); f.setPixelSize(int(px)); d.setDefaultFont(f); d.setDocumentMargin(0); d.setHtml(html); d.setTextWidth(w); p->width = w; p->height = d.size().height();
    for (QTextBlock b = d.begin(); b.isValid(); b = b.next()) { const QRectF br = d.documentLayout()->blockBoundingRect(b); const QTextLayout *l = b.layout(); for (int i = 0; i < l->lineCount(); ++i) { const QTextLine n = l->lineAt(i); for (auto it = b.begin(); !it.atEnd(); ++it) { const QTextFragment g = it.fragment(); const int a = std::max(g.position() - b.position(), n.textStart()), z = std::min(g.position() - b.position() + g.length(), n.textStart() + n.textLength()); if (a >= z) continue; HtmlOp o; const qreal x0 = n.cursorToX(a), x1 = n.cursorToX(z); o.r = QRectF(br.x() + x0, br.y() + n.y(), x1 - x0, n.height()); QFont ff = g.charFormat().font().resolve(f); o.a = int(p->fonts.indexOf(ff)); if (o.a < 0) { o.a = int(p->fonts.size()); p->fonts << ff; } o.text = b.text().mid(a, z - a); o.base = float(n.ascent()); o.color = g.charFormat().foreground().style() == Qt::NoBrush ? 0xff000000 : g.charFormat().foreground().color().rgba(); if (g.charFormat().isAnchor()) { const QString u = g.charFormat().anchorHref(); int k = int(p->urls.indexOf(u)); if (k < 0) { k = int(p->urls.size()); p->urls << u; } p->links << HtmlLink{o.r, k}; o.color = 0xff0a6cff; } p->ops << o; } } }
    return p;
}

// ---- Pintar ----------------------------------------------------------------------------------------------------------------------------
// En oscuro, un mensaje corriente se lee con letra clara sobre el fondo de la ventana: se conserva el tono y se da la vuelta a la luz
static QColor night(QRgb c, bool text) {
    QColor q = QColor::fromRgba(c); float h, s, l, a; q.getHslF(&h, &s, &l, &a); if (text) l = l < .62f ? (s < .12f ? .92f - l * .5f : std::max(.72f, 1 - l)) : l; else l = l > .5f ? .16f + (1 - l) * .6f : l; q.setHslF(std::max(0.f, h), s, std::clamp(l, 0.f, 1.f), a); return q;
}
static QPainterPath rounded(const QRectF &r, const float *k) { QPainterPath p; const auto fit = [](double v, double max) { return v > 0 && max > 0 ? std::min(v, max) : 0.; }; const auto x = [&](int i) { return fit(k[i], r.width() / 2); }; const auto y = [&](int i) { return fit(k[i], r.height() / 2); }; p.moveTo(r.left() + x(0), r.top()); p.lineTo(r.right() - x(2), r.top()); p.arcTo(r.right() - 2 * x(2), r.top(), 2 * x(2), 2 * y(3), 90, -90); p.lineTo(r.right(), r.bottom() - y(5)); p.arcTo(r.right() - 2 * x(4), r.bottom() - 2 * y(5), 2 * x(4), 2 * y(5), 0, -90); p.lineTo(r.left() + x(6), r.bottom()); p.arcTo(r.left(), r.bottom() - 2 * y(7), 2 * x(6), 2 * y(7), 270, -90); p.lineTo(r.left(), r.top() + y(1)); p.arcTo(r.left(), r.top(), 2 * x(0), 2 * y(1), 180, -90); p.closeSubpath(); return p; }
void HtmlView::paint(QPainter &p, const HtmlPage &page, const QRectF &clip, const QHash<QString, QImage> &images, bool dark) {
    p.setRenderHints(QPainter::Antialiasing | QPainter::TextAntialiasing | QPainter::SmoothPixmapTransform); const bool flip = dark && !page.styled; int deep = 0, lastFont = -1; const auto ink = [&](QRgb c, bool text) { return flip ? night(c, text) : QColor::fromRgba(c); };
    for (const HtmlOp &o : page.ops) {
        if (o.kind == HtmlOp::Clip) { p.save(); ++deep; if (o.a >= 0) p.setClipPath(rounded(o.r, page.extra[o.a].radius), Qt::IntersectClip); else p.setClipRect(o.r, Qt::IntersectClip); lastFont = -1; continue; }
        if (o.kind == HtmlOp::Unclip) { if (deep) { p.restore(); --deep; lastFont = -1; } continue; }
        if (!o.r.adjusted(-6, -6, 6, 6).intersects(clip)) continue; const HtmlExtra *x = o.a >= 0 && o.kind != HtmlOp::Text ? &page.extra[o.a] : nullptr;
        switch (o.kind) {
        case HtmlOp::Text: if (o.a != lastFont) { p.setFont(page.fonts[o.a]); lastFont = o.a; } p.setPen(ink(o.color, true)); p.drawText(QPointF(o.r.x(), o.r.y() + o.base), o.text); break;
        case HtmlOp::Fill: { if (flip && qRed(o.color) > 249 && qGreen(o.color) > 249 && qBlue(o.color) > 249) break; const QColor c = ink(o.color, false); if (x && x->round) { p.setPen(Qt::NoPen); p.setBrush(c); p.drawPath(rounded(o.r, x->radius)); } else { const QTransform t = p.worldTransform(); QRectF d = t.mapRect(o.r); d = QRectF(QPointF(std::round(d.left()), std::round(d.top())), QPointF(std::round(d.right()), std::round(d.bottom()))); p.save(); p.resetTransform(); p.fillRect(d, c); p.restore(); } break; }      // a píxeles enteros: dos franjas vecinas no dejan raya
        case HtmlOp::Gradient: p.save(); if (x->round) p.setClipPath(rounded(o.r, x->radius), Qt::IntersectClip); p.fillRect(o.r, x->brush); p.restore(); break;
        case HtmlOp::Image: {
            const QImage i = images.value(x->url); if (i.isNull() || x->origin.isEmpty()) break; p.save(); p.setClipRect(x->clip.intersected(o.r), Qt::IntersectClip); if (x->round) p.setClipPath(rounded(o.r, x->radius), Qt::IntersectClip); const QRectF g = x->origin; const bool rx = x->repeat == 0 || x->repeat == 1, ry = x->repeat == 0 || x->repeat == 2; double x0 = g.x(), y0 = g.y(); if (rx) while (x0 > o.r.left()) x0 -= g.width(); if (ry) while (y0 > o.r.top()) y0 -= g.height(); int guard = 0;
            for (double yy = y0; yy < o.r.bottom() && guard < 4000; yy += g.height()) { for (double xx = x0; xx < o.r.right() && ++guard < 4000; xx += g.width()) { const QRectF t(xx, yy, g.width(), g.height()); if (t.intersects(clip)) { const double k = p.worldTransform().m11(), need = g.width() * k; if (i.width() > need * 2.2 && need > 1) p.drawImage(t, i.scaled(int(std::ceil(need)), int(std::ceil(g.height() * k)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation)); else p.drawImage(t, i); } if (!rx) break; } if (!ry) break; } p.restore(); break; }
        case HtmlOp::Border: {
            const auto &s = x->side; bool same = true; for (int i = 1; i < 4; ++i) if (s[i].w != s[0].w || s[i].color != s[0].color || s[i].style != s[0].style) same = false; const auto line = [](int style) { return style == 2 ? Qt::DotLine : style == 3 ? Qt::DashLine : Qt::SolidLine; };
            if (same) { const double w = s[0].w; p.setBrush(Qt::NoBrush); QPen n(ink(s[0].color, false), w, line(s[0].style)); n.setJoinStyle(Qt::MiterJoin); p.setPen(n); const QRectF r = o.r.adjusted(w / 2, w / 2, -w / 2, -w / 2); float k[8]; for (int i = 0; i < 8; ++i) k[i] = std::max(0.f, x->radius[i] - float(w / 2)); if (x->round) p.drawPath(rounded(r, k)); else p.drawRect(r); break; }
            p.save(); if (x->round) p.setClipPath(rounded(o.r, x->radius), Qt::IntersectClip); const QRectF r = o.r; for (int i = 0; i < 4; ++i) { if (s[i].w <= 0) continue; const double w = s[i].w; const QRectF e = i == 0 ? QRectF(r.left(), r.top(), w, r.height()) : i == 1 ? QRectF(r.left(), r.top(), r.width(), w) : i == 2 ? QRectF(r.right() - w, r.top(), w, r.height()) : QRectF(r.left(), r.bottom() - w, r.width(), w); if (s[i].style == 2 || s[i].style == 3) { p.setPen(QPen(ink(s[i].color, false), w, line(s[i].style))); if (i % 2) p.drawLine(QPointF(e.left(), e.center().y()), QPointF(e.right(), e.center().y())); else p.drawLine(QPointF(e.center().x(), e.top()), QPointF(e.center().x(), e.bottom())); } else p.fillRect(e, ink(s[i].color, false)); } p.restore(); break; }
        case HtmlOp::Disc: p.setPen(Qt::NoPen); p.setBrush(ink(o.color, true)); p.drawEllipse(o.r); break;
        case HtmlOp::Circle: p.setPen(ink(o.color, true)); p.setBrush(Qt::NoBrush); p.drawEllipse(o.r); break;
        case HtmlOp::Square: p.fillRect(o.r, ink(o.color, true)); break;
        default: break; }
    }
    while (deep--) p.restore();
}
void HtmlView::tiles() {
    if (!m_page || !window()) return; const qreal h = m_page->height * m_scale, k = dpr(); const int n = int(std::ceil(h / kTile)); int a = int(std::floor((m_top - kTile * .6) / kTile)), b = int(std::floor((m_top + m_tall + kTile * .6) / kTile)); a = std::clamp(a, 0, std::max(0, n - 1)); b = std::clamp(b, 0, std::max(0, n - 1));
    for (auto i = m_tiles.begin(); i != m_tiles.end();) if (i.key() < a - 2 || i.key() > b + 2 || i.key() >= n) i = m_tiles.erase(i); else ++i;
    if (!n && !m_ready) { m_ready = true; emit readyChanged(); }
    const auto s = m_s; const auto page = m_page; const int gen = m_gen; const double scale = m_scale; const bool dark = m_dark; const double w = std::max(1., width());
    for (int i = a; i <= b && i < n; ++i) { Tile &t = m_tiles[i]; if (t.asked == gen) continue; t.asked = gen; const double tall = std::min<double>(kTile, h - i * kTile); const QSize z(int(std::ceil(w * k)), std::max(1, int(std::ceil(tall * k)))); const bool here = i * kTile < m_top + m_tall && (i + 1) * kTile > m_top;
        pool()->start([=] { { QMutexLocker l(&s->lock); if (!s->item) return; } QHash<QString, QImage> pics; { QMutexLocker l(&s->lock); pics = s->images; } QImage img(z, QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent); { QPainter p(&img); p.scale(k * scale, k * scale); p.translate(0, -i * kTile / scale); paint(p, *page, QRectF(0, i * kTile / scale, w / scale, kTile / scale), pics, dark); } QMutexLocker l(&s->lock); if (s->item) QMetaObject::invokeMethod(s->item, [v = s->item, i, img, gen] { v->painted(i, img, gen); }, Qt::QueuedConnection); }, here ? 1 : 0); }
    update();
}
void HtmlView::painted(int i, const QImage &img, int gen) {
    if (gen != m_gen || !m_tiles.contains(i)) return; Tile &t = m_tiles[i]; const bool had = t.gen >= 0; t.img = img; t.gen = gen; t.fresh = true; t.fade = had && m_ready ? 0 : 1; if (t.fade < 1 && !m_anim.isActive()) { m_clock.start(); m_anim.start(); }
    if (!m_ready) { bool all = true; for (auto k = m_tiles.constBegin(); k != m_tiles.constEnd(); ++k) if (k->gen != m_gen && k.key() * kTile < m_top + m_tall && (k.key() + 1) * kTile > m_top) all = false; if (all) { m_ready = true; emit readyChanged(); } } update();
}
namespace { struct TileNode : QSGOpacityNode { QSGImageNode *under = nullptr, *over = nullptr; QSGOpacityNode *veil = nullptr; }; struct Root : QSGTransformNode { QHash<int, TileNode *> tiles; QSGNode *marks = nullptr; }; }      // de transformación, aunque no mueva nada: colgado de un QSGNode a secas, sin gráfica lo nuevo sale en la esquina de la ventana (Qt hasta la 6.12.1)
QSGNode *HtmlView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *root = static_cast<Root *>(old); if (!root) { root = new Root; root->marks = new QSGTransformNode; root->appendChildNode(root->marks); } const qreal k = dpr();
    for (auto i = root->tiles.begin(); i != root->tiles.end();) if (!m_tiles.contains(i.key())) { root->removeChildNode(i.value()); delete i.value(); i = root->tiles.erase(i); } else ++i;
    for (auto i = m_tiles.begin(); i != m_tiles.end(); ++i) {
        Tile &t = i.value(); if (t.gen < 0) continue; TileNode *n = root->tiles.value(i.key()); if (!n) { n = new TileNode; root->tiles[i.key()] = n; root->insertChildNodeBefore(n, root->marks); }
        if (t.fresh) { t.fresh = false; if (n->veil) { if (n->under) { n->removeChildNode(n->under); delete n->under; } n->veil->removeChildNode(n->over); n->under = n->over; n->appendChildNode(n->under); n->removeChildNode(n->veil); delete n->veil; n->veil = nullptr; } else if (!n->under) n->under = nullptr;
            QSGImageNode *m = window()->createImageNode(); m->setTexture(window()->createTextureFromImage(t.img, QQuickWindow::TextureHasAlphaChannel)); m->setOwnsTexture(true); m->setRect(0, i.key() * kTile, t.img.width() / k, t.img.height() / k); m->setFiltering(QSGTexture::Linear); n->veil = new QSGOpacityNode; n->over = m; n->veil->appendChildNode(m); n->appendChildNode(n->veil); if (t.fade >= 1 && n->under) { n->removeChildNode(n->under); delete n->under; n->under = nullptr; } t.img = QImage(); }
        if (n->veil) { n->veil->setOpacity(t.fade); if (t.fade >= 1 && n->under) { n->removeChildNode(n->under); delete n->under; n->under = nullptr; } }
    }
    while (QSGNode *c = root->marks->firstChild()) { root->marks->removeChildNode(c); delete c; } QColor sel = m_accent; sel.setAlphaF(.32f); const auto put = [&](const QRectF &r, const QColor &c) { QSGRectangleNode *n = window()->createRectangleNode(); n->setRect(QRectF(r.x() * m_scale, r.y() * m_scale, r.width() * m_scale, r.height() * m_scale)); n->setColor(c); root->marks->appendChildNode(n); };
    for (const QRectF &r : std::as_const(m_marks)) put(r, sel); for (qsizetype i = 0; i < m_found.size(); ++i) put(m_found[i], QColor(255, 204, 0, i == m_current ? 150 : 80)); return root;
}

// ---- Selección, enlaces y búsqueda --------------------------------------------------------------------------------------------------------
QRectF HtmlView::chars(int op, int from, int to) const { const HtmlOp &o = m_page->ops[op]; if (from <= 0 && to >= o.text.size()) return o.r; const QFontMetricsF f(m_page->fonts[o.a]); const double a = f.horizontalAdvance(o.text.left(from)), b = f.horizontalAdvance(o.text.left(to)); return {o.r.x() + a, o.r.y(), b - a, o.r.height()}; }
bool HtmlView::hit(QPointF p, int *op, int *ch, bool exact) const {
    if (!m_page) return false; p /= m_scale; int best = -1; double d = 1e18; const auto &l = m_page->ops; for (int i = 0; i < l.size(); ++i) { if (l[i].kind != HtmlOp::Text) continue; const QRectF &r = l[i].r; const double dy = p.y() < r.top() ? r.top() - p.y() : p.y() > r.bottom() ? p.y() - r.bottom() : 0, dx = p.x() < r.left() ? r.left() - p.x() : p.x() > r.right() ? p.x() - r.right() : 0; if (exact && (dx > 1 || dy > 1)) continue; const double q = dy * 1000 + dx; if (q < d) { d = q; best = i; } }
    if (best < 0) return false; const HtmlOp &o = l[best]; const QFontMetricsF f(m_page->fonts[o.a]); int c = 0; double at = 0; for (; c < o.text.size(); ++c) { const double n = f.horizontalAdvance(o.text.left(c + 1)); if (o.r.x() + (at + n) / 2 > p.x()) break; at = n; } *op = best; *ch = c; return true;
}
void HtmlView::mark() {
    m_marks.clear(); if (m_page && m_a >= 0) { int a = m_a, b = m_b, ac = m_ac, bc = m_bc; if (a > b || (a == b && ac > bc)) { std::swap(a, b); std::swap(ac, bc); } for (int i = a; i <= b && i < m_page->ops.size(); ++i) { const HtmlOp &o = m_page->ops[i]; if (o.kind != HtmlOp::Text) continue; const QRectF r = chars(i, i == a ? ac : 0, i == b ? bc : int(o.text.size())); if (r.width() <= 0) continue; if (!m_marks.isEmpty() && std::abs(m_marks.last().top() - r.top()) < 2 && std::abs(m_marks.last().right() - r.left()) < 2) m_marks.last() |= r; else m_marks << r; } } update(); emit selectionChanged();
}
void HtmlView::selectAll() { if (!m_page || m_page->ops.isEmpty()) return; m_a = 0; m_ac = 0; m_b = int(m_page->ops.size()) - 1; m_bc = int(m_page->ops.last().text.size()); mark(); }
void HtmlView::clearSelection() { if (m_a < 0) return; m_a = m_b = -1; mark(); }
static QString join(const HtmlPage &p, int a, int ac, int b, int bc) { QString t; const HtmlOp *last = nullptr; for (int i = a; i <= b; ++i) { const HtmlOp &o = p.ops[i]; if (o.kind != HtmlOp::Text) continue; QString s = o.text; if (i == b) s = s.left(bc); if (i == a) s = s.mid(ac); if (last) { const double gap = o.r.top() - last->r.top(); if (gap > last->r.height() * .6) t += gap > last->r.height() * 1.6 ? "\n\n" : "\n"; else if (gap < -last->r.height() || o.r.left() - last->r.right() > 14) t += '\t'; } t += s; last = &o; } t.replace(QChar(0xa0), ' '); return t.trimmed(); }
QString HtmlView::selectedText() const { if (!selected() || !m_page) return {}; int a = m_a, b = m_b, ac = m_ac, bc = m_bc; if (a > b || (a == b && ac > bc)) { std::swap(a, b); std::swap(ac, bc); } return join(*m_page, a, ac, std::min<int>(b, int(m_page->ops.size()) - 1), bc); }
QString HtmlView::text() const { return m_page && !m_page->ops.isEmpty() ? join(*m_page, 0, 0, int(m_page->ops.size()) - 1, int(m_page->ops.last().text.size())) : QString(); }
bool HtmlView::copy() { const QString t = selectedText(); if (t.isEmpty()) return false; QGuiApplication::clipboard()->setText(t); return true; }
int HtmlView::find(const QString &q) {
    m_found.clear(); m_at.clear(); m_current = -1; if (m_page && !q.trimmed().isEmpty()) { QString all; QList<QPair<int, int>> at; for (int i = 0; i < m_page->ops.size(); ++i) { const HtmlOp &o = m_page->ops[i]; if (o.kind != HtmlOp::Text) continue; at << QPair{int(all.size()), i}; all += o.text; } for (qsizetype i = 0; (i = all.indexOf(q, i, Qt::CaseInsensitive)) >= 0 && m_found.size() < 2000; i += q.size()) { const qsizetype e = i + q.size(); bool first = true; for (auto it = std::upper_bound(at.begin(), at.end(), i, [](qsizetype v, const auto &p) { return v < p.first; }) - 1; it != at.end() && it->first < e; ++it) { const int n = int(m_page->ops[it->second].text.size()); const QRectF r = chars(it->second, std::max<int>(0, int(i) - it->first), std::min<int>(n, int(e) - it->first)); if (first || std::abs(m_found.last().top() - r.top()) > 2) m_found << r; else m_found.last() |= r; if (first) { m_at << r.top() * m_scale; first = false; } } } } update(); return int(m_at.size());
}
qreal HtmlView::showMatch(int i) { m_current = i; update(); return m_at.value(i, 0); }
QString HtmlView::linkAt(qreal x, qreal y) const { if (!m_page) return {}; const QPointF p(x / m_scale, y / m_scale); for (const HtmlLink &l : m_page->links) if (l.r.adjusted(-1, -1, 1, 1).contains(p)) return m_page->urls[l.url]; return {}; }
void HtmlView::hoverMoveEvent(QHoverEvent *e) { const QString u = linkAt(e->position().x(), e->position().y()); int a, b; setCursor(!u.isEmpty() ? Qt::PointingHandCursor : hit(e->position(), &a, &b, true) ? Qt::IBeamCursor : Qt::ArrowCursor); if (u != m_hover) { m_hover = u; emit hoverUrlChanged(); } }
void HtmlView::hoverLeaveEvent(QHoverEvent *) { if (!m_hover.isEmpty()) { m_hover.clear(); emit hoverUrlChanged(); } }
void HtmlView::mousePressEvent(QMouseEvent *e) {
    if (e->button() == Qt::RightButton) { emit menu(e->position().x(), e->position().y(), linkAt(e->position().x(), e->position().y())); return; }
    m_press = e->position(); m_drag = false; m_word = false; setKeepMouseGrab(true); if (m_click.isValid() && m_click.elapsed() < 400 && m_a >= 0) { int a = m_a, b = m_b; const auto &l = m_page->ops; while (a > 0 && (l[a - 1].kind != HtmlOp::Text || std::abs(l[a - 1].r.top() - l[a].r.top()) < 4)) --a; while (b + 1 < l.size() && (l[b + 1].kind != HtmlOp::Text || std::abs(l[b + 1].r.top() - l[b].r.top()) < 4)) ++b; m_a = a; m_ac = 0; m_b = b; m_bc = int(l[b].text.size()); mark(); m_word = true; return; }      // tercer clic: la línea
    if (e->modifiers() & Qt::ShiftModifier && m_a >= 0) { hit(e->position(), &m_b, &m_bc, false); mark(); m_drag = true; return; } int a, c; if (hit(e->position(), &a, &c, false)) { m_a = m_b = a; m_ac = m_bc = c; mark(); } forceActiveFocus(Qt::MouseFocusReason);
}
void HtmlView::mouseMoveEvent(QMouseEvent *e) { if (m_word || !(e->buttons() & Qt::LeftButton)) return; if (!m_drag && (e->position() - m_press).manhattanLength() < 5) return; m_drag = true; if (hit(e->position(), &m_b, &m_bc, false)) mark(); }
void HtmlView::mouseReleaseEvent(QMouseEvent *e) { if (e->button() != Qt::LeftButton || m_drag || m_word) return; const QString u = linkAt(e->position().x(), e->position().y()); if (!u.isEmpty() && (e->position() - m_press).manhattanLength() < 5) emit activated(u); }
void HtmlView::mouseDoubleClickEvent(QMouseEvent *e) { int a, c; if (!hit(e->position(), &a, &c, true)) return; const QString &t = m_page->ops[a].text; int i = std::min<int>(c, int(t.size()) - 1), z = i; const auto w = [&](int k) { return t[k].isLetterOrNumber() || t[k] == '_' || t[k] == '\''; }; while (i > 0 && w(i - 1)) --i; while (z < t.size() && w(z)) ++z; if (z <= i) z = i + 1; m_a = m_b = a; m_ac = i; m_bc = z; m_word = true; m_click.start(); mark(); }
