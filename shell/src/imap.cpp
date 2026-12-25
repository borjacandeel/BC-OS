#include "imap.h"
#include <QElapsedTimer>
#include <QEventLoop>
#include <QMutex>
#include <QSslCertificate>
#include <QSslConfiguration>
#include <QSslSocket>
#include <QSysInfo>
#include <QTimer>
#include <QCryptographicHash>

// ---- Conexión ------------------------------------------------------------------------------------------------------------
MailLink::MailLink() : m_s(new QSslSocket), m_owner(new QObject), m_lock(new QMutex) {
    QSslConfiguration c = m_s->sslConfiguration(); c.setProtocol(QSsl::TlsV1_2OrLater); m_s->setSslConfiguration(c); m_s->setSocketOption(QAbstractSocket::KeepAliveOption, 1);
}
MailLink::~MailLink() { { QMutexLocker l(m_lock); m_poke = {}; } delete m_s; delete m_owner; delete m_lock; }
bool MailLink::encrypted() const { return m_s->isEncrypted(); }
bool MailLink::check(bool ok) {
    if (ok) return true;
    const QList<QSslError> e = m_s->sslHandshakeErrors(); if (e.isEmpty()) { error = "red"; return false; }
    const QSslCertificate c = m_s->peerCertificate(); certificate = c.toDer(); error = "certificado"; return false;
}
bool MailLink::open(const QString &host, int port, Mode mode) {
    error.clear(); m_buf.clear(); certificate.clear();
    // Un certificado propio (servidor de casa) solo vale si es justo el que el usuario aceptó
    QObject::disconnect(m_s, nullptr, m_owner, nullptr); QObject::connect(m_s, &QSslSocket::sslErrors, m_owner, [this](const QList<QSslError> &e) { if (!trust.isEmpty() && m_s->peerCertificate().digest(QCryptographicHash::Sha256) == trust) m_s->ignoreSslErrors(e); });
    if (mode == Plain && host != "localhost" && host != "127.0.0.1" && host != "::1") { error = "sin-cifrado"; return false; }
    if (mode == Tls) { m_s->connectToHostEncrypted(host, quint16(port)); return check(m_s->waitForEncrypted(20000)); }
    m_s->setPeerVerifyName(host); m_s->connectToHost(host, quint16(port)); return check(m_s->waitForConnected(20000));
}
bool MailLink::secure() { m_buf.clear(); m_s->startClientEncryption(); return check(m_s->waitForEncrypted(20000)); }       // lo que llegara en claro no cuenta
void MailLink::close() { m_s->disconnectFromHost(); m_s->abort(); m_buf.clear(); }
bool MailLink::write(const QByteArray &d) { if (m_s->state() != QAbstractSocket::ConnectedState) { error = "red"; return false; } m_s->write(d); while (m_s->bytesToWrite() + (m_s->isEncrypted() ? m_s->encryptedBytesToWrite() : 0) > 0) if (!m_s->waitForBytesWritten(60000)) { error = "red"; return false; } return true; }
bool MailLink::fill(int ms) {
    if (!m_s->bytesAvailable() && !m_s->waitForReadyRead(ms)) { if (!m_s->bytesAvailable()) { error = "red"; return false; } }
    m_buf += m_s->readAll(); return true;
}
bool MailLink::line(QByteArray &out, int ms) { qsizetype from = 0, e; while ((e = m_buf.indexOf('\n', from)) < 0) { from = m_buf.size(); if (from > 1 << 24 || !fill(ms)) return false; } out = m_buf.left(e); m_buf.remove(0, e + 1); if (out.endsWith('\r')) out.chop(1); return true; }
bool MailLink::bytes(QByteArray &out, qint64 n, int ms) { while (m_buf.size() < n) if (!fill(ms)) return false; out += m_buf.left(n); m_buf.remove(0, n); return true; }
int MailLink::peek(int ms) {
    if (!m_buf.isEmpty() || m_s->bytesAvailable()) return 1;
    if (m_s->state() != QAbstractSocket::ConnectedState) return -1;
    QEventLoop loop; QTimer t; t.setSingleShot(true); QObject::connect(&t, &QTimer::timeout, &loop, &QEventLoop::quit); QObject::connect(m_s, &QSslSocket::readyRead, &loop, &QEventLoop::quit); QObject::connect(m_s, &QAbstractSocket::disconnected, &loop, &QEventLoop::quit);
    { QMutexLocker l(m_lock); if (m_poked) { m_poked = false; return 0; } m_poke = [&loop] { QMetaObject::invokeMethod(&loop, "quit", Qt::QueuedConnection); }; }
    t.start(ms); loop.exec(); { QMutexLocker l(m_lock); m_poke = {}; m_poked = false; }
    if (m_s->bytesAvailable()) return 1; return m_s->state() == QAbstractSocket::ConnectedState ? 0 : -1;
}
void MailLink::poke() { QMutexLocker l(m_lock); m_poked = true; if (m_poke) m_poke(); }

// ---- Respuestas ------------------------------------------------------------------------------------------------------------
ImapValue ImapValue::parse(const QByteArray &d, qsizetype &i) {
    ImapValue v; while (i < d.size() && d[i] == ' ') ++i; if (i >= d.size()) return v;
    const char c = d[i];
    if (c == '(') { v.kind = List; ++i; while (i < d.size()) { while (i < d.size() && d[i] == ' ') ++i; if (i >= d.size()) break; if (d[i] == ')') { ++i; break; } v.l << parse(d, i); } return v; }
    if (c == '"') { v.kind = String; ++i; while (i < d.size() && d[i] != '"') { if (d[i] == '\\' && i + 1 < d.size()) ++i; v.s += d[i++]; } ++i; return v; }
    if (c == '{') { const qsizetype e = d.indexOf('}', i); const qint64 n = e < 0 ? 0 : d.mid(i + 1, e - i - 1).toLongLong(); v.kind = String; const qsizetype from = e + 3; v.s = d.mid(from, n); i = from + n; return v; }      // {n}\r\n + n bytes
    v.kind = Atom; int deep = 0; while (i < d.size()) { const char x = d[i]; if (x == '[') ++deep; else if (x == ']') --deep; else if (!deep && (x == ' ' || x == ')' || x == '(')) break; v.s += x; ++i; }
    if (i < d.size() && v.s.isEmpty()) ++i; if (v.s.compare("NIL", Qt::CaseInsensitive) == 0) { v.kind = Nil; v.s.clear(); } return v;
}
ImapValue ImapValue::line(const QByteArray &d) { ImapValue v; v.kind = List; for (qsizetype i = 0; i < d.size();) { while (i < d.size() && (d[i] == ' ' || d[i] == ')')) ++i; if (i < d.size()) v.l << parse(d, i); } return v; }

QByteArray Imap::quote(const QByteArray &s) { QByteArray o = "\""; for (const char c : s) { if (c == '"' || c == '\\') o += '\\'; o += c; } return o + '"'; }
QString Imap::fromUtf7(const QByteArray &s) {
    QString o; for (qsizetype i = 0; i < s.size(); ++i) { if (s[i] != '&') { o += QLatin1Char(s[i]); continue; } const qsizetype e = s.indexOf('-', i); if (e < 0) { o += QString::fromLatin1(s.mid(i)); break; } if (e == i + 1) { o += '&'; i = e; continue; }
        QByteArray b = s.mid(i + 1, e - i - 1); b.replace(',', '/'); const QByteArray r = QByteArray::fromBase64(b); for (qsizetype k = 0; k + 1 < r.size(); k += 2) o += QChar(uchar(r[k]) << 8 | uchar(r[k + 1])); i = e; }
    return o.contains(QChar(0xfffd)) ? QString::fromUtf8(s) : o;
}
QByteArray Imap::toUtf7(const QString &s) {
    QByteArray o, w; const auto put = [&] { if (w.isEmpty()) return; QByteArray b = w.toBase64(QByteArray::OmitTrailingEquals); b.replace('/', ','); o += '&' + b + '-'; w.clear(); };
    for (const QChar c : s) { if (c.unicode() >= 32 && c.unicode() < 127) { put(); o += c == '&' ? QByteArray("&-") : QByteArray(1, char(c.unicode())); } else { w += char(c.unicode() >> 8); w += char(c.unicode() & 255); } } put(); return o;
}
QByteArray Imap::set(QList<quint32> u) {
    std::sort(u.begin(), u.end()); QByteArray o; for (qsizetype i = 0; i < u.size();) { qsizetype j = i; while (j + 1 < u.size() && u[j + 1] <= u[j] + 1) ++j; if (!o.isEmpty()) o += ','; o += QByteArray::number(u[i]); if (u[j] != u[i]) o += ':' + QByteArray::number(u[j]); i = j + 1; } return o;
}

// ---- Órdenes ------------------------------------------------------------------------------------------------------------------
bool Imap::read(QByteArray &out, int ms) {
    out.clear(); QByteArray l; if (!link.line(l, ms)) { error = link.error; return false; } out = l;
    while (out.endsWith('}')) { const qsizetype b = out.lastIndexOf('{'); bool ok = false; const qint64 n = b < 0 ? 0 : out.mid(b + 1, out.size() - b - 2).toLongLong(&ok); if (!ok) break; if (n > 200ll << 20) { error = "servidor"; return false; } out += "\r\n"; if (!link.bytes(out, n, ms) || !link.line(l, ms)) { error = link.error; return false; } out += l; if (l.isEmpty()) break; }
    return true;
}
void Imap::caps(const ImapValue &v, qsizetype from) { m_caps.clear(); for (qsizetype i = from; i < v.l.size(); ++i) m_caps << v.l[i].s.toUpper(); }
static QByteArray code(const QByteArray &r) { const qsizetype a = r.indexOf('['), b = r.indexOf(']', a); return a >= 0 && a < 12 && b > a ? r.mid(a + 1, b - a - 1) : QByteArray(); }
bool Imap::run(const QByteArray &cmd, const On &on, const QList<QByteArray> &lits) {
    const QByteArray tag = "b" + QByteArray::number(++m_tag); error.clear(); m_code.clear();
    if (!link.write(tag + ' ' + cmd + (lits.isEmpty() ? "" : " {" + QByteArray::number(lits[0].size()) + "}") + "\r\n")) { error = link.error; return false; }
    qsizetype lit = 0; QByteArray r;
    while (read(r)) {
        if (r.startsWith('+')) { if (lit < lits.size()) { const QByteArray d = lits[lit++]; if (!link.write(d + (lit < lits.size() ? " {" + QByteArray::number(lits[lit].size()) + "}" : QByteArray()) + "\r\n")) { error = link.error; return false; } } else link.write("\r\n"); continue; }
        if (r.startsWith("* ")) {
            const QByteArray b = r.mid(2); const QByteArray first = b.left(b.indexOf(' ')).toUpper();
            if (first == "OK" || first == "NO" || first == "BAD" || first == "BYE" || first == "PREAUTH") { const QByteArray c = code(b); if (c.toUpper().startsWith("CAPABILITY")) caps(ImapValue::line(c), 1); if (on && !c.isEmpty()) { ImapValue v = ImapValue::line(c); v.l.prepend(ImapValue{ImapValue::Atom, "[]", {}}); on(v); } if (first == "BYE" && !cmd.startsWith("LOGOUT")) { error = "red"; said = QString::fromUtf8(b.mid(4)); } continue; }
            const ImapValue v = ImapValue::line(b); if (first == "CAPABILITY") caps(v, 1); else if (on) on(v);
            if (v.at(1).s.toUpper() == "EXISTS") m_state.exists = int(v.at(0).num());
            continue;
        }
        if (r.startsWith(tag + ' ')) {
            const QByteArray b = r.mid(tag.size() + 1); m_code = code(b); if (m_code.toUpper().startsWith("CAPABILITY")) caps(ImapValue::line(m_code), 1);
            if (b.left(2).toUpper() == "OK") return true; said = QString::fromUtf8(b.mid(b.indexOf(' ') + 1)); if (error.isEmpty()) error = "servidor"; return false;
        }
    }
    return false;
}
bool Imap::open(const QString &host, int port, MailLink::Mode mode) {
    m_caps.clear(); m_box.clear(); if (!link.open(host, port, mode)) { error = link.error; return false; }
    QByteArray r; if (!read(r, 30000)) return false; if (!r.startsWith("* OK") && !r.startsWith("* PREAUTH")) { error = "servidor"; said = QString::fromUtf8(r); return false; }
    if (const QByteArray c = code(r.mid(2)); c.toUpper().startsWith("CAPABILITY")) caps(ImapValue::line(c), 1);
    if (mode == MailLink::StartTls) { if (!run("STARTTLS")) { error = "sin-cifrado"; return false; } if (!link.secure()) { error = link.error; return false; } m_caps.clear(); }
    return !m_caps.isEmpty() || run("CAPABILITY");
}
bool Imap::login(const QString &user, const QString &secret, bool oauth) {
    bool ok; const QByteArray u = user.toUtf8(), s = secret.toUtf8();
    if (oauth) { const QByteArray t = ("user=" + u + "\1auth=Bearer " + s + "\1\1").toBase64(); ok = can("SASL-IR") ? run("AUTHENTICATE XOAUTH2 " + t) : run("AUTHENTICATE XOAUTH2", {}, {t}); }
    else if (can("AUTH=PLAIN") && can("SASL-IR")) ok = run("AUTHENTICATE PLAIN " + (QByteArray(1, '\0') + u + '\0' + s).toBase64());
    else { bool ascii = true; for (const char c : u + s) if (uchar(c) < 32 || uchar(c) > 126) ascii = false; ok = ascii ? run("LOGIN " + quote(u) + ' ' + quote(s)) : run("LOGIN", {}, {u, s}); }
    if (!ok) { if (error == "servidor") error = "clave"; return false; }
    if (m_caps.size() < 4 || !can("IDLE")) run("CAPABILITY");       // muchos solo lo cuentan todo tras entrar
    if (can("ENABLE") && can("CONDSTORE")) run("ENABLE CONDSTORE");
    if (can("ID")) run("ID (\"name\" \"BC OS\")");
    return true;
}
QList<ImapBox> Imap::boxes() {
    QList<ImapBox> l; const On on = [&](const ImapValue &v) {
        const QByteArray k = v.at(0).s.toUpper(); if (k != "LIST" && k != "XLIST") return; ImapBox b; b.sep = v.at(2).s; b.path = fromUtf7(v.at(3).s); QByteArray use;
        for (const ImapValue &f : v.at(1).l) { const QByteArray x = f.s.toLower(); if (x == "\\noselect" || x == "\\nonexistent") b.pick = false; else if (x == "\\sent" || x == "\\drafts" || x == "\\trash" || x == "\\junk" || x == "\\archive" || x == "\\all" || x == "\\flagged" || x == "\\important") use = x.mid(1); else if (x == "\\spam") use = "junk"; else if (x == "\\allmail") use = "all"; else if (x == "\\starred") use = "flagged"; }
        if (b.path.compare("INBOX", Qt::CaseInsensitive) == 0) { b.path = "INBOX"; use = "inbox"; } b.use = use; b.name = b.sep.isEmpty() ? b.path : b.path.section(QString::fromLatin1(b.sep), -1); for (const ImapBox &o : std::as_const(l)) if (o.path == b.path) return; l << b;
    };
    if (!run(can("SPECIAL-USE") && can("LIST-EXTENDED") ? "LIST (SPECIAL-USE) \"\" \"*\"" : "LIST \"\" \"*\"", on) && error == "red") return {};
    if (can("SPECIAL-USE") && can("LIST-EXTENDED")) run("LIST \"\" \"*\"", on);
    // Los que no lo dicen: por el nombre, en los idiomas de siempre
    static const QList<QPair<QByteArray, QStringList>> names{{"sent", {"sent", "sent messages", "sent items", "sent mail", "enviados", "elementos enviados", "mensajes enviados", "correo enviado", "enviats", "gesendet", "envoyés"}}, {"drafts", {"drafts", "borradores", "esborranys", "draft", "entwürfe", "brouillons"}}, {"trash", {"trash", "deleted messages", "deleted items", "papelera", "elementos eliminados", "paperera", "bin", "deleted", "papierkorb", "corbeille"}}, {"junk", {"junk", "spam", "correo no deseado", "correo basura", "junk e-mail", "junk email", "bulk mail"}}, {"archive", {"archive", "archivo", "archives", "archivados", "arxiu"}}};
    for (const auto &n : names) { bool have = false; for (const ImapBox &b : std::as_const(l)) if (b.use == n.first) have = true; if (have) continue; for (const QString &w : n.second) { for (ImapBox &b : l) if (b.use.isEmpty() && b.pick && b.name.compare(w, Qt::CaseInsensitive) == 0) { b.use = n.first; have = true; break; } if (have) break; } }
    return l;
}
ImapState Imap::select(const QString &path, bool force) {
    if (m_box == path && !force) return m_state; m_state = {}; m_box.clear(); ImapState s;
    s.ok = run("SELECT " + quote(toUtf7(path)) + (can("CONDSTORE") ? " (CONDSTORE)" : ""), [&](const ImapValue &v) { if (v.at(0).s == "[]") { const QByteArray k = v.at(1).s.toUpper(); if (k == "UIDVALIDITY") s.validity = quint32(v.at(2).num()); else if (k == "UIDNEXT") s.next = quint32(v.at(2).num()); else if (k == "HIGHESTMODSEQ") s.mod = v.at(2).s.toULongLong(); } });
    s.exists = m_state.exists; if (s.ok) { m_box = path; m_state = s; } return s;
}
ImapState Imap::status(const QString &path, int *unseen) {
    ImapState s; s.ok = run("STATUS " + quote(toUtf7(path)) + " (MESSAGES UIDNEXT UIDVALIDITY UNSEEN" + (can("CONDSTORE") ? " HIGHESTMODSEQ" : "") + ")", [&](const ImapValue &v) { if (v.at(0).s.toUpper() != "STATUS") return; const ImapValue &p = v.at(2); for (qsizetype i = 0; i + 1 < p.l.size(); i += 2) { const QByteArray k = p.at(i).s.toUpper(); const qint64 n = p.at(i + 1).num(); if (k == "MESSAGES") s.exists = int(n); else if (k == "UIDNEXT") s.next = quint32(n); else if (k == "UIDVALIDITY") s.validity = quint32(n); else if (k == "HIGHESTMODSEQ") s.mod = p.at(i + 1).s.toULongLong(); else if (k == "UNSEEN" && unseen) *unseen = int(n); } });
    return s;
}
MimePart Imap::structure(const ImapValue &v, const QString &section) {
    MimePart p; if (v.at(0).kind == ImapValue::List) {
        qsizetype i = 0; for (; i < v.l.size() && v.at(i).kind == ImapValue::List; ++i) p.kids << structure(v.at(i), (section.isEmpty() ? QString() : section + '.') + QString::number(i + 1)); p.type = "multipart/" + v.at(i).s.toLower(); p.section = section; return p;
    }
    const auto params = [](const ImapValue &l) { QByteArray h = "x"; for (qsizetype i = 0; i + 1 < l.l.size(); i += 2) h += "; " + l.at(i).s + "=\"" + QByteArray(l.at(i + 1).s).replace('\\', "\\\\").replace('"', "\\\"") + '"'; QByteArray x; QHash<QByteArray, QString> m; Mime::fields(h, x, m); return m; };
    p.section = section.isEmpty() ? "1" : section; p.type = v.at(0).s.toLower() + '/' + v.at(1).s.toLower(); const auto c = params(v.at(2)); p.id = v.at(3).s; if (p.id.startsWith('<')) p.id = p.id.mid(1); if (p.id.endsWith('>')) p.id.chop(1); p.encoding = v.at(5).s.toLower(); p.size = v.at(6).num();
    p.charset = c.value("charset").toLatin1(); p.flowed = c.value("format").compare("flowed", Qt::CaseInsensitive) == 0; p.delsp = c.value("delsp").compare("yes", Qt::CaseInsensitive) == 0; p.file = c.value("name");
    const bool text = p.type.startsWith("text/"), msg = p.type == "message/rfc822"; const ImapValue &d = v.at(text ? 9 : msg ? 11 : 8); if (d.kind == ImapValue::List) { p.disposition = d.at(0).s.toLower(); const auto q = params(d.at(1)); if (q.contains("filename")) p.file = q["filename"]; }
    if (msg && p.file.isEmpty()) { const QString s = Mime::words(v.at(7).at(1).s); p.file = (s.isEmpty() ? QStringLiteral("mensaje") : s.left(60)) + ".eml"; }
    return p;
}
static QList<MailAddress> people(const ImapValue &v) { QList<MailAddress> l; for (const ImapValue &a : v.l) if (a.at(3).kind != ImapValue::Nil && !a.at(2).s.isEmpty()) { MailAddress m{Mime::words(a.at(0).s), Mime::decode(a.at(2).s + '@' + a.at(3).s, {})}; if (m.name == m.mail) m.name.clear(); l << m; } return l; }
QHash<QString, QByteArray> Imap::sections(quint32 uid, const QStringList &want) {
    QHash<QString, QByteArray> out; if (want.isEmpty()) return out; QByteArray q; for (const QString &w : want) q += (q.isEmpty() ? "BODY.PEEK[" : " BODY.PEEK[") + w.toLatin1() + ']';
    run("UID FETCH " + QByteArray::number(uid) + " (" + q + ")", [&](const ImapValue &v) { if (v.at(1).s.toUpper() != "FETCH") return; const ImapValue &p = v.at(2); for (qsizetype i = 0; i + 1 < p.l.size(); i += 2) { const QByteArray k = p.at(i).s; if (k.toUpper().startsWith("BODY[")) out[QString::fromLatin1(k.mid(5, k.indexOf(']') - 5))] = p.at(i + 1).s; } }); return out;
}
bool Imap::fetch(const QByteArray &u, bool headers, const std::function<void(const ImapMessage &)> &on, const QByteArray &extra) {
    if (u.isEmpty()) return true;
    return run("UID FETCH " + u + (headers ? " (UID FLAGS INTERNALDATE RFC822.SIZE ENVELOPE BODYSTRUCTURE BODY.PEEK[HEADER.FIELDS (REFERENCES LIST-UNSUBSCRIBE LIST-UNSUBSCRIBE-POST LIST-ID PRECEDENCE)])" : " (UID FLAGS)") + extra, [&](const ImapValue &v) {
        if (v.at(1).s.toUpper() != "FETCH") return; ImapMessage m; m.full = headers; const ImapValue &p = v.at(2); bool flags = false;
        for (qsizetype i = 0; i + 1 < p.l.size(); i += 2) {
            const QByteArray k = p.at(i).s.toUpper(); const ImapValue &x = p.at(i + 1);
            if (k == "UID") m.uid = quint32(x.num()); else if (k == "FLAGS") { flags = true; for (const ImapValue &f : x.l) m.flags << QString::fromLatin1(f.s); } else if (k == "MODSEQ") m.mod = x.at(0).s.toULongLong(); else if (k == "RFC822.SIZE") m.size = x.num(); else if (k == "INTERNALDATE") m.received = Mime::date(x.s);
            else if (k == "ENVELOPE") { m.date = Mime::date(x.at(0).s); m.subject = Mime::words(x.at(1).s); m.from = people(x.at(2)); m.replyTo = people(x.at(4)); m.to = people(x.at(5)); m.cc = people(x.at(6)); m.bcc = people(x.at(7)); m.inReplyTo = x.at(8).s; m.id = x.at(9).s; }
            else if (k == "BODYSTRUCTURE") m.body = structure(x);
            else if (k.startsWith("BODY[HEADER")) for (const auto &h : Mime::headers(x.s)) { if (h.first == "references") m.references = h.second; else if (h.first == "list-unsubscribe") m.unsubscribe = h.second; else if (h.first == "list-unsubscribe-post") m.oneClick = h.second.toLower().contains("one-click"); else if (h.first == "list-id" || h.first == "precedence") m.bulk = true; }
        }
        if (m.uid && (flags || headers)) on(m);
    });
}
QByteArray Imap::part(quint32 uid, const QString &sec, qint64 first, qint64 n) {
    QByteArray out; run("UID FETCH " + QByteArray::number(uid) + " (BODY.PEEK[" + sec.toLatin1() + "]" + (n > 0 ? "<" + QByteArray::number(first) + '.' + QByteArray::number(n) + ">" : QByteArray()) + ")", [&](const ImapValue &v) { if (v.at(1).s.toUpper() != "FETCH") return; const ImapValue &p = v.at(2); for (qsizetype i = 0; i + 1 < p.l.size(); i += 2) if (p.at(i).s.toUpper().startsWith("BODY[")) out = p.at(i + 1).s; }); return out;
}
QHash<quint32, QByteArray> Imap::parts(const QByteArray &u, const QString &sec, qint64 n) {
    QHash<quint32, QByteArray> out; if (u.isEmpty()) return out;
    run("UID FETCH " + u + " (UID BODY.PEEK[" + sec.toLatin1() + "]" + (n > 0 ? "<0." + QByteArray::number(n) + ">" : QByteArray()) + ")", [&](const ImapValue &v) { if (v.at(1).s.toUpper() != "FETCH") return; const ImapValue &p = v.at(2); quint32 id = 0; QByteArray b; for (qsizetype i = 0; i + 1 < p.l.size(); i += 2) { const QByteArray k = p.at(i).s.toUpper(); if (k == "UID") id = quint32(p.at(i + 1).num()); else if (k.startsWith("BODY[")) b = p.at(i + 1).s; } if (id) out[id] = b; }); return out;
}
QList<quint32> Imap::uids(const QByteArray &s) { QList<quint32> l; run("UID SEARCH " + s, [&](const ImapValue &v) { if (v.at(0).s.toUpper() == "SEARCH") for (qsizetype i = 1; i < v.l.size(); ++i) if (const quint32 u = quint32(v.at(i).num())) l << u; }); return l; }
QList<quint32> Imap::search(const QString &t) { QList<quint32> l; run("UID SEARCH CHARSET UTF-8 TEXT", [&](const ImapValue &v) { if (v.at(0).s.toUpper() == "SEARCH") for (qsizetype i = 1; i < v.l.size(); ++i) l << quint32(v.at(i).num()); }, {t.toUtf8()}); return l; }
bool Imap::store(const QByteArray &u, const QByteArray &flags, bool add) { return u.isEmpty() || run("UID STORE " + u + (add ? " +FLAGS.SILENT (" : " -FLAGS.SILENT (") + flags + ")"); }
QHash<quint32, quint32> Imap::move(const QByteArray &u, const QString &to, bool *ok) {
    QHash<quint32, quint32> map; QByteArray cu; const auto expand = [](const QByteArray &s) { QList<quint32> l; for (const QByteArray &r : s.split(',')) { const QList<QByteArray> b = r.split(':'); const quint32 a = b[0].toUInt(), z = b.last().toUInt(); for (quint32 i = std::min(a, z); i <= std::max(a, z) && l.size() < 200000; ++i) l << i; } return l; };
    const On on = [&](const ImapValue &v) { if (v.at(0).s == "[]" && v.at(1).s.toUpper() == "COPYUID") cu = v.at(3).s + ' ' + v.at(4).s; }; bool good;
    if (can("MOVE")) good = run("UID MOVE " + u + ' ' + quote(toUtf7(to)), on); else good = run("UID COPY " + u + ' ' + quote(toUtf7(to)), on);
    if (cu.isEmpty() && m_code.toUpper().startsWith("COPYUID")) { const QList<QByteArray> c = m_code.split(' '); if (c.size() >= 4) cu = c[2] + ' ' + c[3]; }
    if (good && !can("MOVE")) good = store(u, "\\Deleted", true) && expunge(u);
    if (!cu.isEmpty()) { const auto a = expand(cu.split(' ')[0]), b = expand(cu.split(' ')[1]); if (a.size() == b.size()) for (qsizetype i = 0; i < a.size(); ++i) map[a[i]] = b[i]; }
    if (ok) *ok = good; return map;
}
bool Imap::expunge(const QByteArray &u) { return run(can("UIDPLUS") ? "UID EXPUNGE " + u : QByteArray("EXPUNGE")); }
quint32 Imap::append(const QString &path, const QByteArray &raw, const QByteArray &flags, bool *ok) { const bool good = run("APPEND " + quote(toUtf7(path)) + " (" + flags + ")", {}, {raw}); if (ok) *ok = good; const QList<QByteArray> c = m_code.split(' '); return good && c.size() >= 3 && c[0].toUpper() == "APPENDUID" ? c[2].toUInt() : 0; }
bool Imap::create(const QString &p) { return run("CREATE " + quote(toUtf7(p))) && (run("SUBSCRIBE " + quote(toUtf7(p))) || true); }
bool Imap::rename(const QString &a, const QString &b) { if (m_box == a) { m_box.clear(); } return run("RENAME " + quote(toUtf7(a)) + ' ' + quote(toUtf7(b))); }
bool Imap::remove(const QString &p) { if (m_box == p) { run("CLOSE"); m_box.clear(); } return run("DELETE " + quote(toUtf7(p))); }
bool Imap::noop() { return run("NOOP"); }
bool Imap::idle(int ms, bool *down) {
    *down = false; if (!can("IDLE")) { const int r = link.peek(std::min(ms, 120000)); if (r < 0) { *down = true; return false; } const int had = m_state.exists; bool news = false; if (!run("NOOP", [&](const ImapValue &v) { const QByteArray k = v.at(1).s.toUpper(); if (k == "EXPUNGE" || k == "FETCH" || (k == "EXISTS" && v.at(0).num() != had)) news = true; })) *down = error == "red"; return news; }
    const QByteArray tag = "b" + QByteArray::number(++m_tag); if (!link.write(tag + " IDLE\r\n")) { *down = true; return false; }
    bool news = false, done = false; QByteArray r; const auto stop = [&] { if (!done) { done = true; link.write("DONE\r\n"); } }; QElapsedTimer t; t.start(); bool ready = false;
    while (true) {
        if (!done && ready) { const int left = int(ms - t.elapsed()); const int w = left <= 0 ? 0 : link.peek(news ? 250 : left); if (w < 0) { *down = true; return news; } if (w == 0) { if (hurry && hurry()) { link.close(); *down = true; return false; } stop(); continue; } }
        if (!read(r, 30000)) { *down = true; return news; }
        if (r.startsWith('+')) { ready = true; continue; }
        if (r.startsWith(tag + ' ')) return news;
        if (r.startsWith("* ")) { const ImapValue v = ImapValue::line(r.mid(2)); const QByteArray k = v.at(1).s.toUpper(); if (k == "EXISTS") { if (int(v.at(0).num()) != m_state.exists) news = true; m_state.exists = int(v.at(0).num()); } else if (k == "EXPUNGE" || k == "FETCH") { news = true; if (k == "EXPUNGE") --m_state.exists; } else if (v.at(0).s.toUpper() == "BYE") { *down = true; return news; } }
    }
}
void Imap::bye() { if (!m_caps.isEmpty()) link.write("z LOGOUT\r\n"); link.close(); }

// ---- SMTP -----------------------------------------------------------------------------------------------------------------------
int Smtp::say(const QByteArray &cmd, QStringList *lines) {
    if (!cmd.isEmpty() && !link.write(cmd + "\r\n")) { error = "red"; return 0; }
    QByteArray l; QString all; while (link.line(l, 90000)) { const QString t = QString::fromUtf8(l.mid(4)); if (lines) *lines << t; all += (all.isEmpty() ? "" : " ") + t; if (l.size() < 4 || l[3] != '-') { said = all; return l.left(3).toInt(); } }
    error = "red"; return 0;
}
bool Smtp::hello() { m_ext.clear(); QStringList l; if (say("EHLO [127.0.0.1]", &l) != 250) { if (error.isEmpty()) error = "servidor"; return false; } for (const QString &x : l) m_ext << x.toUpper(); return true; }      // sin el nombre del equipo: no hace falta decirlo
bool Smtp::open(const QString &host, int port, MailLink::Mode mode) {
    error.clear(); if (!link.open(host, port, mode)) { error = link.error; return false; } if (say({}) != 220) { if (error.isEmpty()) error = "servidor"; return false; }
    if (!hello()) return false; if (mode != MailLink::StartTls) return true;
    if (!m_ext.contains("STARTTLS") || say("STARTTLS") != 220) { error = "sin-cifrado"; return false; } if (!link.secure()) { error = link.error; return false; } return hello();
}
bool Smtp::login(const QString &user, const QString &secret, bool oauth) {
    QString auth; for (const QString &x : std::as_const(m_ext)) if (x.startsWith("AUTH")) auth = ' ' + x.mid(5) + ' '; if (auth.isEmpty() && !oauth) return true;                     // hay servidores internos que no la piden
    const QByteArray u = user.toUtf8(), s = secret.toUtf8(); int r;
    if (oauth) { r = say("AUTH XOAUTH2 " + ("user=" + u + "\1auth=Bearer " + s + "\1\1").toBase64()); if (r == 334) r = say(""); }
    else if (auth.contains(" PLAIN ")) r = say("AUTH PLAIN " + (QByteArray(1, '\0') + u + '\0' + s).toBase64());
    else { r = say("AUTH LOGIN"); if (r == 334) r = say(u.toBase64()); if (r == 334) r = say(s.toBase64()); }
    if (r == 235) return true; if (error.isEmpty()) error = "clave"; return false;
}
bool Smtp::send(const QString &from, const QStringList &to, const QByteArray &raw) {
    error.clear(); const bool utf = m_ext.contains("SMTPUTF8"); bool wide = false; for (const QString &x : QStringList{from} + to) for (const QChar c : x) if (c.unicode() > 126) wide = true;
    const auto safe = [](const QString &x) { QString y = x; return y.remove('\r').remove('\n').remove('<').remove('>').toUtf8(); };
    for (const QString &x : std::as_const(m_ext)) if (x.startsWith("SIZE ")) { const qint64 max = x.mid(5).toLongLong(); if (max > 0 && raw.size() > max) { error = "grande"; return false; } }
    if (say("MAIL FROM:<" + safe(from) + '>' + (wide && utf ? " SMTPUTF8" : "")) / 100 != 2) { if (error.isEmpty()) error = "remitente"; return false; }
    QStringList bad; for (const QString &x : to) if (say("RCPT TO:<" + safe(x) + '>') / 100 != 2) { if (!error.isEmpty()) return false; bad << x; } if (!bad.isEmpty()) { said = bad.join(", "); error = "destinatario"; say("RSET"); return false; }      // o a todos, o a nadie
    if (say("DATA") != 354) { if (error.isEmpty()) error = "servidor"; return false; }
    QByteArray d = raw; if (d.startsWith('.')) d.prepend('.'); d.replace("\r\n.", "\r\n.."); if (!d.endsWith("\r\n")) d += "\r\n"; if (!link.write(d)) { error = "red"; return false; }
    if (say(".") / 100 != 2) { if (error.isEmpty()) error = "servidor"; return false; } return true;
}
void Smtp::bye() { link.write("QUIT\r\n"); link.close(); }
