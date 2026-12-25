#include "mime.h"
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStringDecoder>
#include <iconv.h>

using QRE = QRegularExpression;

// ---- Juegos de caracteres ----------------------------------------------------------------------------------------------
QString Mime::decode(const QByteArray &b, const QByteArray &cs) {
    if (b.isEmpty()) return {};
    QByteArray c = cs.trimmed().toLower(); if (c.isEmpty() || c == "us-ascii" || c == "ascii" || c == "unknown-8bit" || c == "default" || c == "utf8") c = "utf-8";
    if (c == "utf-8") { QStringDecoder d(QStringDecoder::Utf8); const QString t = d(b); if (!d.hasError()) return t; c = "windows-1252"; }        // dice UTF-8 y no lo es: casi siempre, del Windows de alguien
    if (c == "iso-8859-1" || c == "latin1") c = "windows-1252"; else if (c == "gb2312" || c == "gbk" || c == "x-gbk") c = "gb18030"; else if (c == "ks_c_5601-1987" || c == "euc-kr") c = "cp949"; else if (c == "shift_jis" || c == "x-sjis") c = "cp932"; else if (c == "iso-8859-8-i") c = "iso-8859-8"; else if (c == "iso-8859-9") c = "windows-1254";
    iconv_t cd = iconv_open("UTF-8", c.constData()); if (cd == reinterpret_cast<iconv_t>(-1)) return c == "windows-1252" ? QString::fromLatin1(b) : decode(b, "utf-8");
    QByteArray out(b.size() * 4 + 16, Qt::Uninitialized); char *in = const_cast<char *>(b.constData()), *o = out.data(); size_t left = size_t(b.size()), room = size_t(out.size());
    while (left > 0 && iconv(cd, &in, &left, &o, &room) == size_t(-1)) { if (errno == E2BIG || room < 4) break; ++in; --left; memcpy(o, "\xef\xbf\xbd", 3); o += 3; room -= 3; }
    iconv(cd, nullptr, nullptr, &o, &room); iconv_close(cd); return QString::fromUtf8(out.constData(), o - out.constData());
}
QString MimePart::text() const { const QString t = Mime::decode(body, charset); return flowed ? Mime::unflow(t, delsp) : t; }

static QByteArray unquote(const QByteArray &b, bool header) {
    QByteArray o; o.reserve(b.size()); const auto hex = [](char c) { return c >= '0' && c <= '9' ? c - '0' : (c | 32) >= 'a' && (c | 32) <= 'f' ? (c | 32) - 'a' + 10 : -1; };
    for (qsizetype i = 0; i < b.size(); ++i) {
        const char c = b[i]; if (header && c == '_') { o += ' '; continue; } if (c != '=') { o += c; continue; }
        if (i + 2 < b.size() && hex(b[i + 1]) >= 0 && hex(b[i + 2]) >= 0) { o += char(hex(b[i + 1]) * 16 + hex(b[i + 2])); i += 2; continue; }
        qsizetype j = i + 1; while (j < b.size() && (b[j] == ' ' || b[j] == '\t' || b[j] == '\r')) ++j;        // «=» al final de la línea: sigue
        if (j < b.size() && b[j] == '\n') i = j; else if (j >= b.size()) i = j; else o += c;
    }
    return o;
}
static QByteArray uudecode(const QByteArray &b) {
    QByteArray o; bool on = false;
    for (const QByteArray &l0 : b.split('\n')) {
        const QByteArray l = l0.endsWith('\r') ? l0.chopped(1) : l0; if (!on) { on = l.startsWith("begin "); continue; } if (l == "end" || l.isEmpty()) break;
        int n = (l[0] - 32) & 63; for (qsizetype i = 1; n > 0; i += 4) { const auto v = [&](qsizetype k) { return i + k < l.size() ? (l[i + k] - 32) & 63 : 0; }; const int w = v(0) << 18 | v(1) << 12 | v(2) << 6 | v(3); for (int k = 16; k >= 0 && n > 0; k -= 8, --n) o += char(w >> k & 255); }
    }
    return o;
}
QByteArray Mime::untransfer(const QByteArray &b, const QByteArray &e0) {
    const QByteArray e = e0.trimmed().toLower();
    if (e == "base64") return QByteArray::fromBase64(b); if (e == "quoted-printable") return unquote(b, false); if (e.startsWith("x-uu") || e == "uuencode") return uudecode(b);
    return b;
}

// ---- Cabeceras ------------------------------------------------------------------------------------------------------------
QString Mime::words(const QByteArray &h) {
    static const QRE re("=\\?([^?*]+)(?:\\*[^?]*)?\\?([bBqQ])\\?([^?]*)\\?="); const QString s = QString::fromLatin1(h); QString out; qsizetype at = 0; bool was = false; QByteArray pend, cs;
    const auto flush = [&] { if (!pend.isEmpty()) { out += decode(pend, cs); pend.clear(); } };
    for (auto it = re.globalMatch(s); it.hasNext();) {
        const auto m = it.next(); const QByteArray gap = h.mid(at, m.capturedStart() - at); if (!(was && gap.trimmed().isEmpty())) { flush(); out += decode(gap, {}); }
        const QByteArray c = m.captured(1).toLatin1().toLower(), t = m.captured(3).toLatin1(), v = m.captured(2).toLower() == "b" ? QByteArray::fromBase64(t) : unquote(t, true);
        if (c != cs) flush(); cs = c; pend += v; at = m.capturedEnd(); was = true;                                     // una letra puede ir partida entre dos trozos
    }
    flush(); out += decode(h.mid(at), {}); return out.simplified();
}
QByteArray Mime::word(const QString &t, int used) {
    bool plain = true; for (const QChar c : t) if (c.unicode() < 32 || c.unicode() > 126) { plain = false; break; }
    if (plain && !t.contains("=?")) {                       // se pliega por los espacios
        QByteArray o; int line = used; for (const QString &w : t.split(' ')) { if (line + w.size() > 76 && !o.isEmpty()) { o += "\r\n"; line = 0; } if (!o.isEmpty()) { o += ' '; ++line; } o += w.toLatin1(); line += int(w.size()); }
        return o;
    }
    QByteArray o, chunk; int line = used; const auto put = [&] { if (chunk.isEmpty()) return; const QByteArray w = "=?utf-8?B?" + chunk.toBase64() + "?="; if (!o.isEmpty()) { o += "\r\n "; line = 1; } o += w; line += int(w.size()); chunk.clear(); };
    for (qsizetype i = 0; i < t.size(); ++i) { QString c(t[i]); if (t[i].isHighSurrogate() && i + 1 < t.size()) c += t[++i]; const QByteArray u = c.toUtf8(); if (12 + (chunk.size() + u.size() + 2) / 3 * 4 + (o.isEmpty() ? line : 1) > 75) put(); chunk += u; }
    put(); return o;
}
QList<MailAddress> Mime::addresses(const QByteArray &h) {
    QList<MailAddress> l; QByteArray name, mail, loose; bool angle = false, quote = false; int comment = 0; QByteArray note;
    const auto put = [&] {
        MailAddress a; if (!mail.trimmed().isEmpty()) { a.mail = decode(mail.trimmed(), {}); a.name = words(name.trimmed()); } else if (loose.trimmed().contains('@')) { a.mail = decode(loose.trimmed(), {}); a.name = words(note.trimmed()); }
        if (a.name.size() > 1 && ((a.name.startsWith('\'') && a.name.endsWith('\'')) || (a.name.startsWith('"') && a.name.endsWith('"')))) a.name = a.name.mid(1, a.name.size() - 2);
        if (a.name == a.mail) a.name.clear(); if (!a.mail.isEmpty()) l << a; name.clear(); mail.clear(); loose.clear(); note.clear(); angle = false;
    };
    for (qsizetype i = 0; i < h.size(); ++i) {
        const char c = h[i];
        if (comment) { if (c == '\\' && i + 1 < h.size()) note += h[++i]; else if (c == ')') { if (--comment) note += c; } else { if (c == '(') ++comment; note += c; } continue; }
        if (quote) { if (c == '\\' && i + 1 < h.size()) { name += h[i + 1]; loose += h[++i]; } else if (c == '"') quote = false; else { name += c; loose += c; } continue; }
        if (angle) { if (c == '>') angle = false; else mail += c; continue; }
        if (c == '"') quote = true; else if (c == '(') ++comment; else if (c == '<') { angle = true; mail.clear(); } else if (c == ',' || c == ';') put(); else if (c == ':' && !loose.contains('@')) { name.clear(); loose.clear(); } else { name += c; loose += c; }
    }
    put(); return l;
}
QByteArray Mime::write(const QList<MailAddress> &l, int used) {
    QByteArray o; int line = used;
    for (const MailAddress &a : l) {
        bool ascii = true; for (const QChar c : a.name) if (c.unicode() < 32 || c.unicode() > 126) ascii = false;
        static const QRE safe("^[A-Za-z0-9 !#$%&'*+/=?^_`{|}~-]*$");
        QByteArray w = a.name.isEmpty() ? a.mail.toUtf8() : (!ascii || a.name.contains("=?") ? word(a.name) : safe.match(a.name).hasMatch() ? a.name.toLatin1() : '"' + QString(a.name).replace('\\', "\\\\").replace('"', "\\\"").toLatin1() + '"') + " <" + a.mail.toUtf8() + '>';
        if (!o.isEmpty()) { o += ','; if (line + w.size() > 74) { o += "\r\n "; line = 1; } else { o += ' '; line += 2; } }
        o += w; line += int(w.size());
    }
    return o;
}
QList<QPair<QByteArray, QByteArray>> Mime::headers(const QByteArray &raw, qsizetype *end) {
    QList<QPair<QByteArray, QByteArray>> l; qsizetype i = 0;
    while (i < raw.size()) {
        qsizetype e = raw.indexOf('\n', i); if (e < 0) e = raw.size(); QByteArray line = raw.mid(i, e - i); if (line.endsWith('\r')) line.chop(1); i = e + 1;
        if (line.isEmpty()) break;
        if (line[0] == ' ' || line[0] == '\t') { if (!l.isEmpty()) l.last().second += ' ' + line.trimmed(); continue; }
        const qsizetype c = line.indexOf(':'); if (c < 1) { if (l.isEmpty() && line.startsWith("From ")) continue; if (l.isEmpty()) { i = 0; break; } continue; }
        l << qMakePair(line.left(c).trimmed().toLower(), line.mid(c + 1).trimmed());
    }
    if (end) *end = std::min(i, raw.size()); return l;
}
QByteArray Mime::header(const QByteArray &raw, const QByteArray &n) { const QByteArray k = n.toLower(); for (const auto &h : headers(raw)) if (h.first == k) return h.second; return {}; }
void Mime::fields(const QByteArray &h, QByteArray &value, QHash<QByteArray, QString> &params) {
    QList<QByteArray> bits; QByteArray cur; bool q = false; for (qsizetype i = 0; i < h.size(); ++i) { const char c = h[i]; if (q && c == '\\' && i + 1 < h.size()) { cur += c; cur += h[++i]; continue; } if (c == '"') q = !q; if (c == ';' && !q) { bits << cur; cur.clear(); } else cur += c; } bits << cur;
    value = bits.takeFirst().trimmed().toLower(); const qsizetype cm = value.indexOf('('); if (cm > 0) value = value.left(cm).trimmed();
    QHash<QByteArray, QMap<int, QPair<bool, QByteArray>>> split;                 // RFC 2231: nombre*0*=, nombre*1=…
    for (const QByteArray &b : std::as_const(bits)) {
        const qsizetype e = b.indexOf('='); if (e < 1) continue; QByteArray k = b.left(e).trimmed().toLower(), v = b.mid(e + 1).trimmed();
        if (v.startsWith('"')) { v = v.mid(1); if (v.endsWith('"')) v.chop(1); QByteArray u; for (qsizetype i = 0; i < v.size(); ++i) { if (v[i] == '\\' && i + 1 < v.size()) ++i; u += v[i]; } v = u; }
        if (!k.contains('*')) { if (!params.contains(k)) params[k] = words(v); continue; }
        const bool enc = k.endsWith('*'); if (enc) k.chop(1); int n = 0; if (const qsizetype s = k.indexOf('*'); s > 0) { n = k.mid(s + 1).toInt(); k = k.left(s); } split[k][n] = {enc, v};
    }
    for (auto it = split.cbegin(); it != split.cend(); ++it) {
        QByteArray cs, all; bool first = true; for (const auto &p : it.value()) { QByteArray v = p.second; if (first && p.first) { const QList<QByteArray> x = v.split('\''); if (x.size() >= 3) { cs = x[0]; v = v.mid(x[0].size() + x[1].size() + 2); } } all += p.first ? QByteArray::fromPercentEncoding(v) : v; first = false; }
        params[it.key()] = decode(all, cs);
    }
}

// ---- Leer un mensaje ---------------------------------------------------------------------------------------------------------
static MimePart part(const QByteArray &raw, const QString &section, int deep, bool digest = false) {
    MimePart p; qsizetype at = 0; if (digest) p.type = "message/rfc822"; QHash<QByteArray, QString> ct, cd; QString named;
    for (const auto &h : Mime::headers(raw, &at)) {
        if (h.first == "content-type") { ct.clear(); Mime::fields(h.second, p.type, ct); } else if (h.first == "content-transfer-encoding") p.encoding = h.second.toLower(); else if (h.first == "content-disposition") Mime::fields(h.second, p.disposition, cd);
        else if (h.first == "content-id") { p.id = h.second; if (p.id.startsWith('<')) p.id = p.id.mid(1); if (p.id.endsWith('>')) p.id.chop(1); }
    }
    if (!p.type.contains('/')) p.type = "text/plain";
    p.charset = ct.value("charset").toLatin1(); p.flowed = ct.value("format").compare("flowed", Qt::CaseInsensitive) == 0; p.delsp = ct.value("delsp").compare("yes", Qt::CaseInsensitive) == 0; p.file = cd.value("filename", ct.value("name")); p.section = section;
    const QByteArray body = raw.mid(at); p.size = body.size();
    if (p.multi() && deep < 24) {
        const QByteArray mark = "--" + ct.value("boundary").toUtf8(); QList<QPair<qsizetype, qsizetype>> cuts; qsizetype from = -1, i = 0; bool closed = false;
        while (mark.size() > 2 && i < body.size() && !closed) {      // línea a línea
            qsizetype e = body.indexOf('\n', i); if (e < 0) e = body.size();
            if (body.size() - i >= mark.size() && memcmp(body.constData() + i, mark.constData(), size_t(mark.size())) == 0) {
                const QByteArray rest = body.mid(i + mark.size(), e - i - mark.size()).trimmed(); if (rest.isEmpty() || rest == "--") { if (from >= 0) { qsizetype to = i; if (to > from && body[to - 1] == '\n') --to; if (to > from && body[to - 1] == '\r') --to; cuts << qMakePair(from, to); } from = e + 1; closed = rest == "--"; }
            }
            i = e + 1;
        }
        if (!closed && from >= 0 && from < body.size()) cuts << qMakePair(from, body.size());
        int n = 1; for (const auto &c : std::as_const(cuts)) { p.kids << part(body.mid(c.first, c.second - c.first), (section.isEmpty() ? QString() : section + '.') + QString::number(n), deep + 1, p.type == "multipart/digest"); ++n; }
        if (!p.kids.isEmpty()) return p; p.type = "text/plain";                                               // roto: se enseña tal cual
    }
    if (section.isEmpty()) p.section = "1";
    p.body = Mime::untransfer(body, p.encoding); return p;
}
MimePart Mime::parse(const QByteArray &raw) { return part(raw, {}, 0); }

static void walk(const MimePart &p, MailBody &b, bool related, QList<const MimePart *> &html, QList<const MimePart *> &plain) {
    if (p.type == "multipart/alternative") {                  // la mejor que se entienda: HTML y, si no, texto
        const MimePart *best = nullptr; for (const MimePart &k : p.kids) if (k.type == "text/html" || k.type == "multipart/related" || k.type == "multipart/mixed" || k.type == "multipart/alternative") best = &k;
        const MimePart *text = nullptr; for (const MimePart &k : p.kids) if (k.type == "text/plain" || k.type == "text/enriched") text = &k; else if (k.type == "text/calendar") b.files << k;
        if (text) plain << text; if (best) { QList<const MimePart *> none; walk(*best, b, related, html, best->type == "text/html" ? plain : none); } return;
    }
    if (p.multi()) { for (const MimePart &k : p.kids) walk(k, b, related || p.type == "multipart/related", html, plain); return; }
    const bool attached = p.disposition == "attachment" || (!p.file.isEmpty() && !p.type.startsWith("text/") && p.disposition != "inline");
    if (!attached && p.type == "text/html") { html << &p; return; } if (!attached && p.type == "text/plain" && p.file.isEmpty()) { plain << &p; html << &p; return; }
    if (p.type.startsWith("image/") && !p.id.isEmpty() && (related || p.disposition != "attachment")) { b.inlined << p; return; }
    if (p.type == "application/pgp-signature" || p.type == "application/pkcs7-signature" || p.type == "application/x-pkcs7-signature") return;
    b.files << p;
}
MailBody Mime::pick(const MimePart &root) {
    MailBody b; QList<const MimePart *> h, t; walk(root, b, false, h, t); bool rich = false; for (const MimePart *p : std::as_const(h)) if (p->type == "text/html") rich = true;
    for (const MimePart *p : std::as_const(t)) { const QString s = p->text(); if (!b.plain.isEmpty() && !s.isEmpty()) b.plain += "\n\n"; b.plain += s; }
    if (rich) { for (const MimePart *p : std::as_const(h)) b.html += p->type == "text/html" ? p->text() : Mime::html(p->text()); if (b.plain.trimmed().isEmpty()) b.plain = Mime::plain(b.html); }
    // Una imagen con identificador que el HTML no usa es un adjunto más
    for (qsizetype i = b.inlined.size() - 1; i >= 0; --i) if (!b.html.contains("cid:" + QString::fromLatin1(b.inlined[i].id), Qt::CaseInsensitive)) b.files.prepend(b.inlined.takeAt(i));
    return b;
}

// ---- Fechas ----------------------------------------------------------------------------------------------------------------------
QDateTime Mime::date(const QByteArray &h) {
    static const QRE re("(\\d{1,2})[ -]+([A-Za-z]{3})[a-z]*[ -]+(\\d{2,4})\\s+(\\d{1,2}):(\\d{2})(?::(\\d{2}))?\\s*([+-]\\d{4}|[A-Za-z]{1,5})?"); const auto m = re.match(QString::fromLatin1(h)); if (!m.hasMatch()) return {};
    static const QStringList mon{"jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"}; int y = m.captured(3).toInt(); if (y < 50) y += 2000; else if (y < 1000) y += 1900;
    static const QHash<QString, int> zones{{"EST", -5}, {"EDT", -4}, {"CST", -6}, {"CDT", -5}, {"MST", -7}, {"MDT", -6}, {"PST", -8}, {"PDT", -7}, {"CET", 1}, {"CEST", 2}, {"BST", 1}};
    const QString z = m.captured(7); int off = 0; if (z.startsWith('+') || z.startsWith('-')) { off = (z.mid(1, 2).toInt() * 60 + z.mid(3, 2).toInt()) * 60; if (z[0] == '-') off = -off; } else off = zones.value(z.toUpper(), 0) * 3600;
    const QDateTime d(QDate(y, int(mon.indexOf(m.captured(2).toLower())) + 1, m.captured(1).toInt()), QTime(m.captured(4).toInt(), m.captured(5).toInt(), std::min(59, m.captured(6).toInt())), Qt::UTC);
    return d.isValid() ? d.addSecs(-off) : QDateTime();
}
QByteArray Mime::date(const QDateTime &d) {
    static const char *day[]{"Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"}, *mon[]{"Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"}; const int o = d.offsetFromUtc() / 60;
    return QString::asprintf("%s, %d %s %d %02d:%02d:%02d %c%02d%02d", day[d.date().dayOfWeek() - 1], d.date().day(), mon[d.date().month() - 1], d.date().year(), d.time().hour(), d.time().minute(), d.time().second(), o < 0 ? '-' : '+', std::abs(o) / 60, std::abs(o) % 60).toLatin1();
}

// ---- Escribir un mensaje --------------------------------------------------------------------------------------------------------
static QByteArray quoted(const QString &t) {                  // quoted-printable, con líneas de 76 como mucho
    QByteArray in = t.toUtf8(), o; in.replace("\r\n", "\n"); int line = 0; static const char *hex = "0123456789ABCDEF";
    for (qsizetype i = 0; i < in.size(); ++i) {
        const uchar c = uchar(in[i]); if (c == '\n') { o += "\r\n"; line = 0; continue; }
        const bool last = i + 1 >= in.size() || in[i + 1] == '\n', raw = (c > 32 && c < 127 && c != '=') || ((c == ' ' || c == '\t') && !last); const bool dot = c == '.' && line == 0; const int n = raw && !dot ? 1 : 3;
        if (line + n > 75) { o += "=\r\n"; line = 0; } if (n == 1) o += char(c); else { o += '='; o += hex[c >> 4]; o += hex[c & 15]; } line += n;
    }
    return o;
}
static QByteArray wrapped(const QByteArray &d) { const QByteArray b = d.toBase64(); QByteArray o; o.reserve(b.size() + b.size() / 38); for (qsizetype i = 0; i < b.size(); i += 76) { o += b.mid(i, 76); o += "\r\n"; } return o; }
static QByteArray param(const QByteArray &k, const QString &v) {       // nombre de archivo: tal cual si es ASCII y, si no, RFC 2231
    bool ascii = true; for (const QChar c : v) if (c.unicode() < 32 || c.unicode() > 126 || c == '"' || c == '\\') ascii = false;
    return ascii ? ";\r\n " + k + "=\"" + v.toLatin1() + '"' : ";\r\n " + k + "*=utf-8''" + v.toUtf8().toPercentEncoding();
}
static QByteArray mark() { QByteArray r = "=_bc_"; for (int i = 0; i < 24; ++i) r += "0123456789abcdefghijklmnopqrstuvwxyz"[QRandomGenerator::system()->bounded(36)]; return r; }
static QByteArray multi(const QByteArray &kind, const QList<QByteArray> &parts) { const QByteArray b = mark(); QByteArray o = "Content-Type: multipart/" + kind + ";\r\n boundary=\"" + b + "\"\r\n\r\n"; for (const QByteArray &p : parts) o += "--" + b + "\r\n" + p + (p.endsWith("\r\n") ? "" : "\r\n"); return o + "--" + b + "--\r\n"; }
QByteArray Mime::newId(const QString &mail) { QByteArray r; for (int i = 0; i < 26; ++i) r += "0123456789ABCDEFGHJKMNPQRSTVWXYZ"[QRandomGenerator::system()->bounded(32)]; const QString d = mail.section('@', 1).trimmed(); return '<' + r + '@' + (d.isEmpty() ? QByteArray("bc-os.local") : d.toUtf8()) + '>'; }
QByteArray Mime::build(const MailDraft &d, bool withBcc) {
    const auto line = [](const QByteArray &v) { QByteArray x = v; x.replace('\r', "").replace('\n', ' '); return x; };        // nada de colar cabeceras
    QByteArray o = "From: " + write({d.from}, 6) + "\r\n";
    if (!d.to.isEmpty()) o += "To: " + write(d.to, 4) + "\r\n"; if (!d.cc.isEmpty()) o += "Cc: " + write(d.cc, 4) + "\r\n"; if (withBcc && !d.bcc.isEmpty()) o += "Bcc: " + write(d.bcc, 5) + "\r\n";
    if (!d.replyTo.isEmpty()) o += "Reply-To: " + line(d.replyTo) + "\r\n";
    o += "Subject: " + word(QString(d.subject).simplified(), 9) + "\r\nDate: " + date(d.date.isValid() ? d.date : QDateTime::currentDateTime()) + "\r\nMessage-ID: " + line(d.id.isEmpty() ? newId(d.from.mail) : d.id) + "\r\n";
    if (!d.inReplyTo.isEmpty()) o += "In-Reply-To: " + line(d.inReplyTo) + "\r\n";
    if (!d.references.isEmpty()) { o += "References:"; for (const QByteArray &r : line(d.references).simplified().split(' ')) o += "\r\n " + r; o += "\r\n"; }
    o += "MIME-Version: 1.0\r\nX-Mailer: BC OS Mail\r\n";
    const QByteArray plainPart = "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n" + quoted(d.plain.isEmpty() && !d.html.isEmpty() ? plain(d.html) : d.plain);
    const auto file = [](const MailDraft::File &f) { return "Content-Type: " + (f.type.isEmpty() ? QByteArray("application/octet-stream") : f.type) + param("name", f.name) + "\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: " + (f.cid.isEmpty() ? "attachment" : "inline") + param("filename", f.name) + (f.cid.isEmpty() ? QByteArray() : "\r\nContent-ID: <" + f.cid + '>') + "\r\n\r\n" + wrapped(f.data); };
    QByteArray body = plainPart; QList<QByteArray> in, out; for (const MailDraft::File &f : d.files) (f.cid.isEmpty() ? out : in) << file(f);
    if (!d.html.isEmpty()) { QByteArray h = "Content-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n" + quoted(d.html); if (!in.isEmpty()) h = multi("related", QList<QByteArray>{h} + in); body = multi("alternative", {plainPart, h}); }
    if (!out.isEmpty()) body = multi("mixed", QList<QByteArray>{body} + out);
    return o + body;
}

// ---- Texto y HTML ------------------------------------------------------------------------------------------------------------------
static QString entity(const QString &e) {
    static const QHash<QString, char32_t> k{{"nbsp", 0xa0}, {"amp", '&'}, {"lt", '<'}, {"gt", '>'}, {"quot", '"'}, {"apos", '\''}, {"euro", 0x20ac}, {"copy", 0xa9}, {"reg", 0xae}, {"trade", 0x2122}, {"hellip", 0x2026}, {"mdash", 0x2014}, {"ndash", 0x2013}, {"lsquo", 0x2018}, {"rsquo", 0x2019}, {"ldquo", 0x201c}, {"rdquo", 0x201d}, {"laquo", 0xab}, {"raquo", 0xbb}, {"iexcl", 0xa1}, {"iquest", 0xbf}, {"middot", 0xb7}, {"bull", 0x2022}, {"deg", 0xb0}, {"ordm", 0xba}, {"ordf", 0xaa}, {"zwnj", 0x200c}, {"zwj", 0x200d}, {"shy", 0xad}, {"rarr", 0x2192}, {"larr", 0x2190}, {"times", 0xd7},
        {"aacute", 0xe1}, {"eacute", 0xe9}, {"iacute", 0xed}, {"oacute", 0xf3}, {"uacute", 0xfa}, {"ntilde", 0xf1}, {"uuml", 0xfc}, {"Aacute", 0xc1}, {"Eacute", 0xc9}, {"Iacute", 0xcd}, {"Oacute", 0xd3}, {"Uacute", 0xda}, {"Ntilde", 0xd1}, {"Uuml", 0xdc}, {"agrave", 0xe0}, {"egrave", 0xe8}, {"ograve", 0xf2}, {"ccedil", 0xe7}, {"Ccedil", 0xc7}, {"auml", 0xe4}, {"ouml", 0xf6}, {"Auml", 0xc4}, {"Ouml", 0xd6}, {"szlig", 0xdf}, {"acirc", 0xe2}, {"ecirc", 0xea}, {"icirc", 0xee}, {"ocirc", 0xf4}, {"ucirc", 0xfb}, {"atilde", 0xe3}, {"otilde", 0xf5}, {"pound", 0xa3}, {"cent", 0xa2}, {"sect", 0xa7}, {"ensp", 0x2002}, {"emsp", 0x2003}, {"thinsp", 0x2009}, {"frac12", 0xbd}};
    char32_t c = 0; if (e.startsWith('#')) c = e.size() > 1 && (e[1] == 'x' || e[1] == 'X') ? e.mid(2).toUInt(nullptr, 16) : e.mid(1).toUInt(); else c = k.value(e, 0);
    return c && c < 0x110000 && !(c >= 0xd800 && c < 0xe000) ? QString::fromUcs4(&c, 1) : QString();
}
QString Mime::plain(const QString &h) {
    QString o; o.reserve(h.size() / 3); int skip = 0, pre = 0, quote = 0; bool space = false; static const QStringList blocks{"p", "div", "tr", "table", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "section", "article", "header", "footer", "center", "pre", "dl", "dd", "dt", "form"}; QStringList hidden;
    const auto nl = [&](int n) { while (o.endsWith(' ')) o.chop(1); int have = 0; for (qsizetype i = o.size() - 1; i >= 0 && o[i] == '\n'; --i) ++have; if (!o.isEmpty()) for (; have < n; ++have) o += '\n'; space = false; };
    for (qsizetype i = 0; i < h.size(); ++i) {
        const QChar c = h[i];
        if (c == '<') {
            if (QStringView(h).mid(i, 4) == QLatin1String("<!--")) { const qsizetype e = h.indexOf("-->", i + 4); if (e < 0) break; i = e + 2; continue; }
            qsizetype e = i + 1; QChar q; while (e < h.size() && (h[e] != '>' || !q.isNull())) { if (q.isNull() && (h[e] == '"' || h[e] == '\'')) q = h[e]; else if (h[e] == q) q = QChar(); ++e; } if (e >= h.size()) break;
            const QStringView all = QStringView(h).mid(i + 1, e - i - 1); const bool close = all.startsWith('/'); qsizetype a = close ? 1 : 0, b = a; while (b < all.size() && all[b].isLetterOrNumber()) ++b; const QString t = all.mid(a, b - a).toString().toLower(); i = e;
            if (t == "script" || t == "style" || t == "head" || t == "title") { skip = std::max(0, skip + (close ? -1 : 1)); continue; }
            if (skip) continue;
            // Lo escondido (preencabezados, relleno) no cuenta como texto
            if (!hidden.isEmpty()) { if (t == hidden.last()) { if (close) hidden.removeLast(); else if (!all.endsWith('/')) hidden << t; } continue; }
            if (!close && (t == "div" || t == "span" || t == "p" || t == "td" || t == "table") && all.contains(QLatin1String("display"), Qt::CaseInsensitive)) { static const QRE none("display\\s*:\\s*none", QRE::CaseInsensitiveOption); if (none.match(all.toString()).hasMatch()) { hidden << t; continue; } }
            if (t == "br") { while (o.endsWith(' ')) o.chop(1); o += '\n'; space = false; } else if (t == "li" && !close) { nl(1); o += QStringLiteral("• "); } else if (t == "p" || (t.size() == 2 && t[0] == 'h' && t[1].isDigit())) nl(2); else if (blocks.contains(t)) nl(1); else if (t == "td" || t == "th") space = !o.isEmpty() && !o.endsWith('\n'); else if (t == "hr") nl(2);
            if (t == "pre") pre += close ? -1 : 1; if (t == "blockquote") quote += close ? -1 : 1; continue;
        }
        if (skip || !hidden.isEmpty()) continue;
        if (c == '&') { const qsizetype e = h.indexOf(';', i); if (e > 0 && e - i < 12) { const QString v = entity(h.mid(i + 1, e - i - 1)); if (!v.isNull()) { i = e; const char32_t u = v.isEmpty() ? 0 : v.toUcs4().constFirst(); if (u == 0xa0) { space = true; continue; } if (u == 0xad || u == 0x200c || u == 0x200d || u == 0x34f || u == 0xfeff) continue; if (space && !o.isEmpty() && !o.endsWith('\n')) o += ' '; space = false; o += v; continue; } } }
        if (pre > 0 && c != '\r') { o += c; continue; }
        if (c.isSpace()) { space = true; continue; }
        if (c.unicode() == 0xad || c.unicode() == 0x200b || c.unicode() == 0x200c || c.unicode() == 0x200d || c.unicode() == 0x34f || c.unicode() == 0xfeff) continue;
        if (space && !o.isEmpty() && !o.endsWith('\n')) o += ' '; space = false; o += c;
    }
    return o.trimmed();
}
QString Mime::snippet(const QString &t, int n) {
    QString o; static const QRE url("https?://\\S+|\\[https?:[^\\]]*\\]|\\[cid:[^\\]]*\\]"), rule("^[-_=*#\\s]{4,}$"), wrote("^(El .{4,120} escribi[óo]:|On .{4,120} wrote:|-{2,} ?(Mensaje original|Original Message|Forwarded message|Mensaje reenviado).*|_{10,})$", QRE::CaseInsensitiveOption);
    for (const QStringView l0 : QStringView(t).split('\n')) { const QString l = l0.trimmed().toString(); if (l.isEmpty() || l.startsWith('>') || rule.match(l).hasMatch()) continue; if (l == "--" || wrote.match(l).hasMatch()) break; QString x = l; x.remove(url); x = x.simplified(); if (x.isEmpty()) continue; if (!o.isEmpty()) o += ' '; o += x; if (o.size() > n) break; }
    return o.left(n);
}
QString Mime::unflow(const QString &t, bool delsp) {
    QString o; int was = -1; bool soft = false;
    for (QString l : t.split('\n')) {
        if (l.endsWith('\r')) l.chop(1); int q = 0; while (q < l.size() && l[q] == '>') ++q; l = l.mid(q); if (l.startsWith(' ')) l = l.mid(1);
        if (was >= 0 && !(soft && q == was)) o += '\n'; if (was < 0 || !(soft && q == was)) if (q) o += QString(q, '>') + ' ';
        soft = l.endsWith(' ') && l != "-- "; if (soft && delsp) l.chop(1); o += l; was = q;
    }
    return o;
}
QString Mime::html(const QString &t) {
    static const QRE link("(https?://[^\\s<>\"]+[^\\s<>\".,;:!?)\\]»'])|(www\\.[^\\s<>\"]+[^\\s<>\".,;:!?)\\]»'])|([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,})");
    const auto line = [&](const QString &l) { QString o; qsizetype at = 0; for (auto it = link.globalMatch(l); it.hasNext();) { const auto m = it.next(); o += l.mid(at, m.capturedStart() - at).toHtmlEscaped(); const QString x = m.captured().toHtmlEscaped(); o += "<a href=\"" + QString(m.capturedLength(1) ? x : m.capturedLength(2) ? "https://" + x : "mailto:" + x) + "\">" + x + "</a>"; at = m.capturedEnd(); } return o + l.mid(at).toHtmlEscaped(); };
    QString o = "<div class=\"bc-texto\">"; int deep = 0;
    for (QString l : t.split('\n')) {
        if (l.endsWith('\r')) l.chop(1); int q = 0; qsizetype i = 0; while (i < l.size() && (l[i] == '>' || (l[i] == ' ' && q && i + 1 < l.size() && l[i + 1] == '>'))) { if (l[i] == '>') ++q; ++i; } if (q) l = l.mid(i); if (q && l.startsWith(' ')) l = l.mid(1);
        for (; deep < q; ++deep) o += "<blockquote type=\"cite\">"; for (; deep > q; --deep) o += "</blockquote>";
        o += l.isEmpty() ? "<br>" : "<div>" + line(l).replace("  ", "&nbsp; ") + "</div>";
    }
    for (; deep > 0; --deep) o += "</blockquote>";
    return o + "</div>";
}
QString Mime::subjectKey(const QString &s) { static const QRE re("^\\s*((re|rv|fwd?|aw|wg|sv|res|enc|tr|r|i|antw|vs)(\\[\\d+\\])?\\s*:\\s*|\\[[^\\]]{1,30}\\]\\s*(?=re:|rv:|fwd?:))+", QRE::CaseInsensitiveOption); QString x = s; x.remove(re); return x.simplified(); }
