// bc-html.so: convierte el HTML de un mensaje en una lista de dibujo (HtmlPage) con litehtml. No ejecuta nada: ni guiones, ni
// formularios, ni marcos; lo de fuera se pide a través de HtmlAsk, que decide si se trae.
#include "page.h"
#include <QFontMetricsF>
#include <QLinearGradient>
#include <QRadialGradient>
#include <QRegularExpression>
#include <QUrl>
#include <litehtml.h>
#include <litehtml/render_item.h>
#include <cmath>
#include <map>
namespace lh = litehtml;

static QRgb rgb(const lh::web_color &c) { return qRgba(c.red, c.green, c.blue, c.alpha); }
static QRectF rect(const lh::position &p) { return {p.x, p.y, p.width, p.height}; }
static const char *kCss = R"(
html,body{margin:0;padding:0} body{line-height:1.42} p{margin:0 0 .9em} a{color:#0a6cff}
blockquote[type=cite]{margin:.5em 0 .5em 0;padding:0 0 0 12px;border-left:2px solid #7a52c7;color:#7a52c7} blockquote[type=cite] blockquote[type=cite]{border-left-color:#1a8f9c;color:#1a8f9c} blockquote[type=cite] blockquote[type=cite] blockquote[type=cite]{border-left-color:#3c9a4b;color:#3c9a4b}
.gmail_quote>blockquote,blockquote.gmail_quote{margin:.5em 0;padding-left:12px;border-left:2px solid #c9c9ce} [align=center] table,center table,[align=right] table{text-align:left} img{max-width:100%} pre{white-space:pre-wrap;font-family:monospace} hr{border:0;border-top:1px solid #d2d2d7;height:0;margin:1em 0} head,script,style,title,noscript,object,embed,iframe,template{display:none})";
static const char *kQuote = "blockquote[type=cite],.gmail_quote,.gmail_quote_container,.bc-cita,#divRplyFwdMsg,#divRplyFwdMsg~*,#appendonsend,#appendonsend~*,.yahoo_quoted,.moz-cite-prefix,.protonmail_quote,#mail-editor-reference-message-container{display:none!important}";

class Lite final : public HtmlEngine, public lh::document_container {
    struct Font { QFont f; QFontMetricsF m; int index; }; std::map<lh::uint_ptr, std::unique_ptr<Font>> m_fonts; lh::uint_ptr m_next = 1; HtmlAsk m_ask; lh::document::ptr m_doc; HtmlPage *m_p = nullptr; mutable double m_w = 600; double m_h = 0; bool m_remote = false; std::string m_family; bool m_quoted = false;
public:
    ~Lite() override { m_doc.reset(); }
    void load(const QString &html, const HtmlAsk &ask) override {
        m_doc.reset(); m_fonts.clear(); m_ask = ask; m_family = ask.family.toStdString(); m_remote = false; m_quoted = false; QString h = html; h.remove(QChar(0)); if (h.size() > 4 << 20) h.truncate(4 << 20);
        // Trozos condicionales de Outlook: son comentarios, pero hay clientes que los dejan a medias
        static const QRegularExpression cond("<!(?:--)?\\[(?:if [^\\]]*|endif)\\](?:--)?>", QRegularExpression::CaseInsensitiveOption); h.remove(cond);
        const std::string s = h.toStdString(); const auto make = [&](const std::string &user) { m_doc = lh::document::createFromString(lh::estring(s, lh::encoding::utf_8, lh::confidence::certain), this, std::string(lh::master_css) + kCss, ask.extra.toStdString() + user); }; make({}); m_quoted = trailing(m_doc->root()); if (m_quoted && ask.hideQuote) make(kQuote);
    }
    std::shared_ptr<HtmlPage> run(double w) override {
        auto p = std::make_shared<HtmlPage>(); if (!m_doc) return p; m_w = std::max(200., w); m_doc->media_changed(); m_doc->render(lh::pixel_t(m_w));
        p->width = std::ceil(m_doc->width()); p->height = std::ceil(m_doc->height()); m_h = p->height; m_p = p.get(); for (auto &f : m_fonts) f.second->index = -1; const lh::position all(0, 0, float(p->width), float(p->height)); m_doc->draw(0, 0, 0, &all); links(m_doc->root()); m_p = nullptr; p->quoted = m_quoted; p->remote = m_remote; return p;
    }
    // ¿Acaba el mensaje con la cita del anterior? (si se contesta entre líneas, no se esconde nada)
    static bool quote(const lh::element::ptr &e) { const char *t = e->get_tagName(); const QByteArray cls = QByteArray(e->get_attr("class", "")), id = QByteArray(e->get_attr("id", "")); return (!qstrcmp(t, "blockquote") && !qstricmp(e->get_attr("type", ""), "cite")) || cls.contains("gmail_quote") || cls.contains("bc-cita") || cls.contains("yahoo_quoted") || cls.contains("moz-cite-prefix") || cls.contains("protonmail_quote") || id == "divRplyFwdMsg" || id == "appendonsend" || id == "mail-editor-reference-message-container"; }
    static bool trailing(const lh::element::ptr &root) {
        bool seen = false, after = false, before = false, outlook = false; const std::function<void(const lh::element::ptr &, int)> walk = [&](const lh::element::ptr &e, int deep) { if (!e || deep > 400) return; if (quote(e)) { seen = true; if (QByteArray(e->get_attr("id", "")).startsWith("divRply") || QByteArray(e->get_attr("id", "")) == "appendonsend") outlook = true; return; } if (e->is_text()) { lh::string t; e->get_text(t); const QString q = QString::fromStdString(t).trimmed(); if (!q.isEmpty() && q != QChar(0xa0)) (seen ? after : before) = true; return; } const char *t = e->get_tagName(); if (!qstrcmp(t, "style") || !qstrcmp(t, "head") || !qstrcmp(t, "title") || !qstrcmp(t, "script")) return; if (!qstrcmp(t, "img")) (seen ? after : before) = true; for (const auto &c : e->children()) walk(c, deep + 1); };
        walk(root, 0); return seen && before && (!after || outlook);
    }
    void links(const lh::element::ptr &root) {
        QHash<QString, int> had; const std::function<void(const lh::element::ptr &, int, int)> walk = [&](const lh::element::ptr &e, int url, int deep) {
            if (!e || deep > 400) return; const char *t = e->get_tagName(); if (!qstrcmp(t, "a")) if (const char *h = e->get_attr("href")) { const QString u = QString::fromUtf8(h).trimmed(); static const QRegularExpression ok("^(https?|mailto|tel|webcals?):", QRegularExpression::CaseInsensitiveOption); if (ok.match(u).hasMatch()) { if (!had.contains(u)) { had[u] = int(m_p->urls.size()); m_p->urls << u; } url = had[u]; } else url = -1; }
            if (url >= 0 && (e->is_text() || !qstrcmp(t, "img") || (e->children().empty() && e->is_replaced()))) { const QRectF r = rect(e->get_placement()); if (r.width() > 0 && r.height() > 0) { HtmlLink *l = m_p->links.isEmpty() ? nullptr : &m_p->links.last(); if (l && l->url == url && std::abs(l->r.top() - r.top()) < 3 && std::abs(l->r.right() - r.left()) < 12) l->r |= r; else m_p->links << HtmlLink{r, url}; } }
            for (const auto &c : e->children()) walk(c, url, deep + 1); };
        walk(root, -1, 0);
    }
    // ---- Letras
    lh::uint_ptr create_font(const lh::font_description &d, const lh::document *, lh::font_metrics *fm) override {
        QStringList fam; bool mono = false; for (QString f : QString::fromStdString(d.family).split(',')) { f = f.trimmed(); f.remove('"').remove('\''); const QString l = f.toLower(); if (l.isEmpty() || l.startsWith("-apple") || l == "blinkmacsystemfont" || l == "system-ui" || l == "sans-serif" || l.startsWith("sf pro") || l == "helvetica" || l == "helvetica neue" || l == "arial" || l.startsWith("segoe ui") || l == "inherit") f = m_ask.family; else if (l == "monospace" || l == "courier" || l == "courier new" || l == "menlo" || l == "consolas" || l == "monaco" || l == "sf mono") { f = "monospace"; mono = true; } if (!fam.contains(f)) fam << f; } if (!mono && !fam.contains(m_ask.family)) fam << m_ask.family;
        QFont f; f.setFamilies(fam); if (mono) f.setStyleHint(QFont::Monospace); f.setPixelSize(std::clamp(int(std::lround(d.size)), 1, 300)); f.setWeight(QFont::Weight(std::clamp(d.weight, 100, 900))); f.setItalic(d.style == lh::font_style_italic); f.setHintingPreference(QFont::PreferNoHinting); f.setUnderline(d.decoration_line & lh::text_decoration_line_underline); f.setStrikeOut(d.decoration_line & lh::text_decoration_line_line_through); f.setOverline(d.decoration_line & lh::text_decoration_line_overline);
        auto x = std::make_unique<Font>(Font{f, QFontMetricsF(f), -1}); const auto &m = x->m; if (fm) { fm->font_size = d.size; fm->ascent = float(m.ascent()); fm->descent = float(m.descent()); fm->height = float(m.ascent() + m.descent()); fm->x_height = float(m.xHeight()); fm->ch_width = float(m.horizontalAdvance('0')); fm->draw_spaces = true; fm->sub_shift = d.size / 5; fm->super_shift = d.size / 3; }
        const auto id = m_next++; m_fonts[id] = std::move(x); return id;
    }
    void delete_font(lh::uint_ptr h) override { m_fonts.erase(h); }
    lh::pixel_t text_width(const char *t, lh::uint_ptr h) override { const auto i = m_fonts.find(h); return i == m_fonts.end() ? 0 : float(i->second->m.horizontalAdvance(QString::fromUtf8(t))); }
    void draw_text(lh::uint_ptr, const char *t, lh::uint_ptr h, lh::web_color c, const lh::position &p) override { const auto i = m_fonts.find(h); if (!m_p || i == m_fonts.end() || !c.alpha) return; Font &f = *i->second; if (f.index < 0) { f.index = int(m_p->fonts.size()); m_p->fonts << f.f; } const QRectF r = rect(p); if (!m_p->ops.isEmpty()) { HtmlOp &b = m_p->ops.last(); if (b.kind == HtmlOp::Text && b.a == f.index && b.color == rgb(c) && b.text.size() < 240 && std::abs(b.r.top() - r.top()) < .3 && std::abs(b.r.right() - r.left()) < .3) { b.text += QString::fromUtf8(t); b.r.setRight(r.right()); return; } }      // palabras seguidas: un solo trazo
        HtmlOp o; o.kind = HtmlOp::Text; o.r = r; o.color = rgb(c); o.a = f.index; o.text = QString::fromUtf8(t); o.base = float(f.m.ascent()); m_p->ops << o; }
    lh::pixel_t pt_to_px(float pt) const override { return pt * 96 / 72; }
    lh::pixel_t get_default_font_size() const override { return lh::pixel_t(m_ask.px); }
    const char *get_default_font_name() const override { return m_family.c_str(); }
    void draw_list_marker(lh::uint_ptr, const lh::list_marker &m) override {
        if (!m_p) return; HtmlOp o; o.r = rect(m.pos); o.color = rgb(m.color); if (m.marker_type == lh::list_style_type_none) return; if (m.marker_type == lh::list_style_type_circle || m.marker_type == lh::list_style_type_disc || m.marker_type == lh::list_style_type_square) { o.kind = m.marker_type == lh::list_style_type_circle ? HtmlOp::Circle : m.marker_type == lh::list_style_type_square ? HtmlOp::Square : HtmlOp::Disc; m_p->ops << o; return; }
        const auto i = m_fonts.find(m.font); if (i == m_fonts.end()) return; QString t = QString::number(m.index); if (m.marker_type == lh::list_style_type_lower_alpha || m.marker_type == lh::list_style_type_lower_latin) t = QChar('a' + (m.index - 1) % 26); else if (m.marker_type == lh::list_style_type_upper_alpha || m.marker_type == lh::list_style_type_upper_latin) t = QChar('A' + (m.index - 1) % 26); t += '.'; draw_text(0, t.toUtf8().constData(), m.font, m.color, lh::position(m.pos.right() - float(i->second->m.horizontalAdvance(t)), m.pos.y, m.pos.width, m.pos.height));
    }
    // ---- Imágenes y fondos
    QString address(const char *src, const char *base) const { const QString s = QString::fromUtf8(src ? src : "").trimmed(); if (s.startsWith("//")) return "https:" + s; if (base && *base && QUrl(s).isRelative()) return QUrl(QString::fromUtf8(base)).resolved(QUrl(s)).toString(); return s; }
    static bool outside(const QString &u) { return u.startsWith("http:", Qt::CaseInsensitive) || u.startsWith("https:", Qt::CaseInsensitive); }
    void load_image(const char *src, const char *base, bool) override { const QString u = address(src, base); if (u.isEmpty()) return; if (outside(u)) { m_remote = true; if (!m_ask.remote) return; } if (m_ask.want) m_ask.want(u); }
    void get_image_size(const char *src, const char *base, lh::size &z) override { const QSizeF s = m_ask.size ? m_ask.size(address(src, base)) : QSizeF(); z.width = float(std::max(0., s.width())); z.height = float(std::max(0., s.height())); }
    int extra(const lh::background_layer &l) { HtmlExtra x; x.clip = rect(l.clip_box); x.origin = rect(l.origin_box); x.repeat = l.repeat == lh::background_repeat_repeat ? 0 : l.repeat == lh::background_repeat_repeat_x ? 1 : l.repeat == lh::background_repeat_repeat_y ? 2 : 3; radii(l.border_radius, x); m_p->extra << x; return int(m_p->extra.size()) - 1; }
    static void radii(const lh::border_radiuses &b, HtmlExtra &x) { const float r[8]{b.top_left_x, b.top_left_y, b.top_right_x, b.top_right_y, b.bottom_right_x, b.bottom_right_y, b.bottom_left_x, b.bottom_left_y}; for (int i = 0; i < 8; ++i) { x.radius[i] = r[i]; if (r[i] > 0) x.round = true; } }
    void own(const lh::background_layer &l) { if (l.border_box.width > 60 && l.border_box.height > 12) m_p->styled = true; }
    void draw_image(lh::uint_ptr, const lh::background_layer &l, const std::string &url, const std::string &base) override { if (!m_p || url.empty()) return; HtmlOp o; o.kind = HtmlOp::Image; o.r = rect(l.border_box); o.a = extra(l); m_p->extra[o.a].url = address(url.c_str(), base.c_str()); m_p->ops << o; }
    void draw_solid_fill(lh::uint_ptr, const lh::background_layer &l, const lh::web_color &c) override { if (!m_p || !c.alpha) return; HtmlOp o; o.kind = HtmlOp::Fill; o.r = l.is_root ? QRectF(0, 0, m_w, m_h) : rect(l.border_box); o.color = rgb(c); if (l.border_radius.top_left_x > 0 || l.border_radius.bottom_right_x > 0 || l.border_radius.top_right_x > 0 || l.border_radius.bottom_left_x > 0) o.a = extra(l); if (c.red < 250 || c.green < 250 || c.blue < 250) own(l); m_p->ops << o; }
    template <class G> void stops(QGradient &q, const G &g) { for (const auto &p : g.color_points) q.setColorAt(std::clamp<double>(p.offset, 0, 1), QColor::fromRgba(rgb(p.color))); }
    void gradient(const lh::background_layer &l, const QBrush &b) { HtmlOp o; o.kind = HtmlOp::Gradient; o.r = rect(l.border_box); o.a = extra(l); m_p->extra[o.a].brush = b; own(l); m_p->ops << o; }
    void draw_linear_gradient(lh::uint_ptr, const lh::background_layer &l, const lh::background_layer::linear_gradient &g) override { if (!m_p) return; QLinearGradient q(g.start.x, g.start.y, g.end.x, g.end.y); stops(q, g); gradient(l, q); }
    void draw_radial_gradient(lh::uint_ptr, const lh::background_layer &l, const lh::background_layer::radial_gradient &g) override { if (!m_p) return; QRadialGradient q(g.position.x, g.position.y, std::max(1.f, g.radius.x)); stops(q, g); gradient(l, q); }
    void draw_conic_gradient(lh::uint_ptr, const lh::background_layer &l, const lh::background_layer::conic_gradient &g) override { if (!m_p || g.color_points.empty()) return; gradient(l, QColor::fromRgba(rgb(g.color_points.front().color))); }
    void draw_borders(lh::uint_ptr, const lh::borders &b, const lh::position &p, bool) override { if (!m_p) return; HtmlExtra x; const lh::border *s[4]{&b.left, &b.top, &b.right, &b.bottom}; bool any = false; for (int i = 0; i < 4; ++i) if (s[i]->style > lh::border_style_hidden && s[i]->width > 0 && s[i]->color.alpha) { x.side[i] = {s[i]->width, int(s[i]->style), rgb(s[i]->color)}; any = true; } if (!any) return; radii(b.radius, x); HtmlOp o; o.kind = HtmlOp::Border; o.r = rect(p); m_p->extra << x; o.a = int(m_p->extra.size()) - 1; m_p->ops << o; }
    void set_clip(const lh::position &p, const lh::border_radiuses &r) override { if (!m_p) return; HtmlOp o; o.kind = HtmlOp::Clip; o.r = rect(p); HtmlExtra x; radii(r, x); if (x.round) { m_p->extra << x; o.a = int(m_p->extra.size()) - 1; } m_p->ops << o; }
    void del_clip() override { if (m_p) { HtmlOp o; o.kind = HtmlOp::Unclip; m_p->ops << o; } }
    // ---- Lo demás
    void set_caption(const char *) override {} void set_base_url(const char *) override {} void link(const std::shared_ptr<lh::document> &, const lh::element::ptr &) override {} void on_anchor_click(const char *, const lh::element::ptr &) override {} void on_mouse_event(const lh::element::ptr &, lh::mouse_event) override {} void set_cursor(const char *) override {}
    void transform_text(lh::string &t, lh::text_transform k) override { QString s = QString::fromStdString(t); if (k == lh::text_transform_uppercase) s = s.toUpper(); else if (k == lh::text_transform_lowercase) s = s.toLower(); else if (k == lh::text_transform_capitalize && !s.isEmpty()) s[0] = s[0].toUpper(); t = s.toStdString(); }
    void import_css(lh::string &t, const lh::string &url, lh::string &base) override { const QString u = address(url.c_str(), base.c_str()); if (outside(u)) { m_remote = true; if (m_ask.remote && m_ask.css) t = m_ask.css(u).toStdString(); } }
    void get_viewport(lh::position &v) const override { v = lh::position(0, 0, float(m_w), 800); }
    lh::element::ptr create_element(const char *, const lh::string_map &, const std::shared_ptr<lh::document> &) override { return nullptr; }
    void get_media_features(lh::media_features &m) const override { m.type = lh::media_type_screen; m.width = m.device_width = float(m_w); m.height = m.device_height = 800; m.color = 8; m.monochrome = 0; m.color_index = 256; m.resolution = 96; }
    void get_language(lh::string &l, lh::string &c) const override { l = "es"; c = ""; }
};
extern "C" Q_DECL_EXPORT HtmlEngine *bc_html(int abi) { return abi == kHtmlAbi ? new Lite : nullptr; }
