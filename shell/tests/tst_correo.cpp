#include "../src/mailsync.h"
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>

// Un servidor IMAP pequeño, en memoria, con lo que usa Correo
class FakeImap : public QTcpServer {
public:
    struct Msg { quint32 uid; QByteArray raw; QByteArrayList flags; quint64 mod; }; struct Box { QByteArray use; quint32 next = 1; QList<Msg> l; };
    QMap<QByteArray, Box> boxes; quint64 mod = 1; QByteArrayList log; bool move = true, condstore = true, uidplus = true; int validity = 7;
    FakeImap() { boxes["INBOX"]; boxes["Enviados"].use = "\\Sent"; boxes["Papelera"].use = "\\Trash"; boxes["Borradores"].use = "\\Drafts"; boxes["Archivo"].use = "\\Archive"; boxes["Trabajo.Facturas"]; listen(QHostAddress::LocalHost); connect(this, &QTcpServer::newConnection, this, [this] { while (auto *s = nextPendingConnection()) { auto *c = new Con{s, {}, {}, {}, 0, {}, false}; m_cons << c; s->write("* OK listo\r\n"); connect(s, &QTcpSocket::readyRead, this, [this, c] { c->in += c->s->readAll(); pump(c); }); connect(s, &QTcpSocket::disconnected, this, [this, c] { m_cons.removeAll(c); c->s->deleteLater(); delete c; }); } }); }
    void add(const QByteArray &box, const QByteArray &raw, QByteArrayList flags = {}) { Box &b = boxes[box]; b.l << Msg{b.next++, raw, flags, ++mod}; for (Con *c : std::as_const(m_cons)) if (c->idle && c->box == box) { c->known = b.l.size(); c->s->write("* " + QByteArray::number(c->known) + " EXISTS\r\n"); } }
    std::function<void(const QByteArray &)> opened;     // para que pase algo justo al abrir un buzón
    void drop() { for (Con *c : QList<Con *>(m_cons)) c->s->abort(); }
    Msg *find(const QByteArray &box, const QByteArray &text) { for (Msg &m : boxes[box].l) if (m.raw.contains(text)) return &m; return nullptr; }
private:
    struct Con { QTcpSocket *s; QByteArray in, box, idleTag; qint64 need; QByteArray cmd; bool idle; qsizetype known = 0; }; QList<Con *> m_cons;
    static QByteArray str(const QByteArray &s) { return s.isNull() ? "NIL" : s.contains('"') || s.contains('\\') || s.contains('\n') ? '{' + QByteArray::number(s.size()) + "}\r\n" + s : '"' + s + '"'; }
    static QByteArray people(const QByteArray &h) { const auto l = Mime::addresses(h); if (l.isEmpty()) return "NIL"; QByteArray o = "("; for (const auto &a : l) o += '(' + (a.name.isEmpty() ? "NIL" : str(Mime::word(a.name))) + " NIL " + str(a.mail.section('@', 0, 0).toUtf8()) + ' ' + str(a.mail.section('@', 1).toUtf8()) + ')'; return o + ')'; }
    struct Part { QByteArray head, body; QList<Part> kids; QByteArray type; QHash<QByteArray, QString> f; };
    static Part split(const QByteArray &raw) { Part p; qsizetype e = 0; Mime::headers(raw, &e); p.head = raw.left(e); p.body = raw.mid(e); Mime::fields(Mime::header(raw, "content-type"), p.type, p.f); p.type = p.type.isEmpty() ? QByteArray("text/plain") : p.type.toLower(); if (p.type.startsWith("multipart/")) { const QByteArray b = "--" + p.f["boundary"].toUtf8(); QList<QByteArray> k; qsizetype i = p.body.indexOf(b); while (i >= 0) { const qsizetype s = p.body.indexOf("\r\n", i) + 2, n = p.body.indexOf("\r\n" + b, s - 2); if (n < 0 || p.body.mid(i + b.size(), 2) == "--") break; p.kids << split(p.body.mid(s, n - s)); i = n + 2; } } return p; }
    static QByteArray params(const QHash<QByteArray, QString> &f) { if (f.isEmpty()) return "NIL"; QByteArrayList l; for (auto i = f.begin(); i != f.end(); ++i) l << str(i.key()) + ' ' + str(Mime::word(i.value())); return '(' + l.join(' ') + ')'; }
    static QByteArray structure(const Part &p) { if (!p.kids.isEmpty()) { QByteArray o = "("; for (const Part &k : p.kids) o += structure(k); return o + ' ' + str(p.type.mid(10)) + " NIL NIL NIL)"; } const QByteArray enc = Mime::header(p.head, "content-transfer-encoding"), id = Mime::header(p.head, "content-id"); QByteArray d; QHash<QByteArray, QString> df; Mime::fields(Mime::header(p.head, "content-disposition"), d, df); const bool t = p.type.startsWith("text/"); return '(' + str(p.type.left(p.type.indexOf('/'))) + ' ' + str(p.type.mid(p.type.indexOf('/') + 1)) + ' ' + params(p.f) + ' ' + (id.isEmpty() ? "NIL" : str(id)) + " NIL " + str(enc.isEmpty() ? QByteArray("7BIT") : enc) + ' ' + QByteArray::number(p.body.size()) + (t ? " 1" : "") + " NIL " + (d.isEmpty() ? QByteArray("NIL") : '(' + str(d) + ' ' + params(df) + ')') + " NIL NIL)"; }
    static QByteArray section(const Part &p, const QByteArray &s) { const Part *x = &p; for (const QByteArray &n : s.split('.')) { const int i = n.toInt(); if (x->kids.isEmpty()) return i == 1 ? x->body : QByteArray(); if (i < 1 || i > x->kids.size()) return {}; x = &x->kids[i - 1]; } return x->body; }
    static bool in(quint32 u, const QByteArray &set) { for (const QByteArray &r : set.split(',')) { const auto b = r.split(':'); const quint32 a = b[0].toUInt(), z = b.last() == "*" ? 0xffffffff : b.last().toUInt(); if (u >= std::min(a, z) && u <= std::max(a, z)) return true; } return false; }
    void pump(Con *c) {
        while (true) {
            if (c->need) { if (c->in.size() < c->need) return; c->cmd += "\r\n" + c->in.left(c->need); c->in.remove(0, c->need); c->need = 0; }
            const qsizetype e = c->in.indexOf("\r\n"); if (e < 0) return; const QByteArray l = c->in.left(e); c->in.remove(0, e + 2); c->cmd += l;
            if (c->idle) { if (c->cmd == "DONE") { c->idle = false; c->s->write(c->idleTag + " OK\r\n"); } c->cmd.clear(); continue; }
            if (l.endsWith('}')) { c->need = l.mid(l.lastIndexOf('{') + 1, l.size() - l.lastIndexOf('{') - 2).toLongLong(); c->s->write("+ sigue\r\n"); continue; }
            const QByteArray cmd = c->cmd; c->cmd.clear(); run(c, cmd);
        }
    }
    void run(Con *c, const QByteArray &line) {
        const qsizetype sp = line.indexOf(' '); const QByteArray tag = line.left(sp), rest = line.mid(sp + 1); log << rest; const ImapValue v = ImapValue::line(rest); QByteArray k = v.at(0).s.toUpper(); const auto say = [&](const QByteArray &d) { c->s->write("* " + d + "\r\n"); }; const auto ok = [&](const QByteArray &d = "hecho") { c->s->write(tag + " OK " + d + "\r\n"); }; int a = 1; const bool uid = k == "UID"; if (uid) { k = v.at(1).s.toUpper(); a = 2; }
        if (k == "CAPABILITY") { say(QByteArray("CAPABILITY IMAP4rev1 IDLE SPECIAL-USE AUTH=PLAIN SASL-IR") + (move ? " MOVE" : "") + (condstore ? " CONDSTORE" : "") + (uidplus ? " UIDPLUS" : "")); return ok(); }
        if (k == "AUTHENTICATE") { const auto p = QByteArray::fromBase64(v.at(2).s).split('\0'); if (p.value(2) != "clave-ñ") { c->s->write(tag + " NO [AUTHENTICATIONFAILED] no\r\n"); return; } return ok(); }
        if (k == "LIST") { for (auto i = boxes.begin(); i != boxes.end(); ++i) say("LIST (" + i->use + ") \".\" \"" + i.key() + '"'); return ok(); }
        if (k == "STATUS") { const Box &b = boxes[v.at(1).s]; int un = 0; for (const Msg &m : b.l) if (!m.flags.contains("\\Seen")) ++un; say("STATUS \"" + v.at(1).s + "\" (MESSAGES " + QByteArray::number(b.l.size()) + " UIDNEXT " + QByteArray::number(b.next) + " UIDVALIDITY " + QByteArray::number(validity) + " UNSEEN " + QByteArray::number(un) + (condstore ? " HIGHESTMODSEQ " + QByteArray::number(mod) : "") + ")"); return ok(); }
        if (k == "SELECT") { if (!boxes.contains(v.at(1).s)) { c->s->write(tag + " NO no existe\r\n"); return; } c->box = v.at(1).s; if (opened) opened(c->box); const Box &b = boxes[c->box]; c->known = b.l.size(); say(QByteArray::number(b.l.size()) + " EXISTS"); say("OK [UIDVALIDITY " + QByteArray::number(validity) + "] x"); say("OK [UIDNEXT " + QByteArray::number(b.next) + "] x"); if (condstore) say("OK [HIGHESTMODSEQ " + QByteArray::number(mod) + "] x"); return ok("[READ-WRITE] abierto"); }
        if (k == "IDLE") { c->idle = true; c->idleTag = tag; c->s->write("+ esperando\r\n"); if (const qsizetype n = boxes[c->box].l.size(); n > c->known) { c->known = n; say(QByteArray::number(n) + " EXISTS"); } return; }
        if (k == "CREATE") { boxes[v.at(1).s]; return ok(); } if (k == "RENAME") { boxes[v.at(2).s] = boxes.take(v.at(1).s); return ok(); } if (k == "DELETE") { boxes.remove(v.at(1).s); return ok(); }
        if (k == "APPEND") { Box &b = boxes[v.at(1).s]; QByteArrayList f; for (const auto &x : v.at(2).l) f << x.s; b.l << Msg{b.next++, v.at(3).s, f, ++mod}; return ok(uidplus ? "[APPENDUID " + QByteArray::number(validity) + ' ' + QByteArray::number(b.next - 1) + "] hecho" : QByteArray("hecho")); }
        Box &b = boxes[c->box];
        if (k == "SEARCH") { QByteArray o = "SEARCH"; const QByteArray t = v.at(a).s.toUpper() == "CHARSET" ? v.at(a + 3).s.toLower() : QByteArray(); for (const Msg &m : b.l) if (t.isEmpty() || QString::fromUtf8(m.raw).toLower().contains(QString::fromUtf8(t))) o += ' ' + QByteArray::number(m.uid); say(o); return ok(); }
        const QByteArray set = v.at(a).s;
        if (k == "FETCH") {
            quint64 since = 0; if (v.at(a + 2).at(0).s.toUpper() == "CHANGEDSINCE") since = v.at(a + 2).at(1).s.toULongLong();
            for (qsizetype i = 0; i < b.l.size(); ++i) { const Msg &m = b.l[i]; if (!in(m.uid, set) || (since && m.mod <= since)) continue; QByteArrayList o; const Part p = split(m.raw);
                for (const ImapValue &x : v.at(a + 1).l) { const QByteArray n = x.s.toUpper(); if (n == "UID") o << "UID " + QByteArray::number(m.uid); else if (n == "FLAGS") o << "FLAGS (" + m.flags.join(' ') + ')'; else if (n == "INTERNALDATE") o << "INTERNALDATE \"24-Dec-2026 10:00:00 +0100\""; else if (n == "RFC822.SIZE") o << "RFC822.SIZE " + QByteArray::number(m.raw.size()); else if (n == "BODYSTRUCTURE") o << "BODYSTRUCTURE " + structure(p);
                    else if (n == "ENVELOPE") { const auto h = [&](const char *q) { return Mime::header(m.raw, q); }; o << "ENVELOPE (" + str(h("date")) + ' ' + str(h("subject")) + ' ' + people(h("from")) + ' ' + people(h("from")) + ' ' + people(h("reply-to").isEmpty() ? h("from") : h("reply-to")) + ' ' + people(h("to")) + ' ' + people(h("cc")) + " NIL " + (h("in-reply-to").isEmpty() ? "NIL" : str(h("in-reply-to"))) + ' ' + str(h("message-id")) + ')'; }
                    else if (n.startsWith("BODY.PEEK[HEADER.FIELDS")) { QByteArray d; for (const char *q : {"References", "List-Unsubscribe", "List-Id"}) if (const QByteArray w = Mime::header(m.raw, QByteArray(q).toLower()); !w.isEmpty()) d += QByteArray(q) + ": " + w + "\r\n"; d += "\r\n"; o << "BODY[HEADER.FIELDS (REFERENCES)] {" + QByteArray::number(d.size()) + "}\r\n" + d; }
                    else if (n.startsWith("BODY.PEEK[")) { const qsizetype e = n.indexOf(']'); const QByteArray s = n.mid(10, e - 10); QByteArray d = s.isEmpty() ? m.raw : section(p, s); QByteArray at; if (n.mid(e + 1).startsWith('<')) { const auto r = n.mid(e + 2, n.size() - e - 3).split('.'); d = d.mid(r[0].toInt(), r[1].toInt()); at = '<' + r[0] + '>'; } o << "BODY[" + s + ']' + at + " {" + QByteArray::number(d.size()) + "}\r\n" + d; } }
                say(QByteArray::number(i + 1) + " FETCH (" + o.join(' ') + ')'); } return ok(); }
        if (k == "STORE") { const bool on = v.at(a + 1).s.startsWith('+'); for (Msg &m : b.l) if (in(m.uid, set)) { for (const auto &x : v.at(a + 2).l) { m.flags.removeAll(x.s); if (on) m.flags << x.s; } m.mod = ++mod; } return ok(); }
        if (k == "MOVE" || k == "COPY") { Box &t = boxes[v.at(a + 1).s]; QByteArrayList from, to; for (qsizetype i = 0; i < b.l.size();) { Msg m = b.l[i]; if (!in(m.uid, set)) { ++i; continue; } from << QByteArray::number(m.uid); m.uid = t.next++; m.mod = ++mod; to << QByteArray::number(m.uid); t.l << m; if (k == "MOVE") b.l.removeAt(i); else ++i; } const QByteArray cu = "[COPYUID " + QByteArray::number(validity) + ' ' + from.join(',') + ' ' + to.join(',') + ']'; if (k == "MOVE" && uidplus) say("OK " + cu + " movidos"); return ok(k == "COPY" && uidplus ? cu + " hecho" : QByteArray("hecho")); }
        if (k == "EXPUNGE") { for (qsizetype i = b.l.size() - 1; i >= 0; --i) if (b.l[i].flags.contains("\\Deleted") && (!uid || in(b.l[i].uid, set))) b.l.removeAt(i); return ok(); }
        ok();
    }
};
class FakeSmtp : public QTcpServer {
public:
    QByteArrayList got, rcpt; bool refuse = false; QByteArray from;
    FakeSmtp() { listen(QHostAddress::LocalHost); connect(this, &QTcpServer::newConnection, this, [this] { auto *s = nextPendingConnection(); s->write("220 hola\r\n"); auto *in = new QByteArray; auto *data = new bool(false); connect(s, &QTcpSocket::readyRead, this, [this, s, in, data] { *in += s->readAll(); while (true) {
        if (*data) { const qsizetype e = in->indexOf("\r\n.\r\n"); if (e < 0) return; QByteArray m = in->left(e + 2); m.replace("\r\n..", "\r\n."); got << m; in->remove(0, e + 5); *data = false; s->write("250 aceptado\r\n"); continue; }
        const qsizetype e = in->indexOf("\r\n"); if (e < 0) return; const QByteArray l = in->left(e); in->remove(0, e + 2); if (l.startsWith("EHLO")) s->write("250-yo\r\n250-AUTH PLAIN LOGIN\r\n250 SIZE 10000000\r\n"); else if (l.startsWith("AUTH")) s->write("235 dentro\r\n"); else if (l.startsWith("MAIL")) { from = l.mid(10); s->write("250 ok\r\n"); } else if (l.startsWith("RCPT")) { if (refuse) s->write("550 no existe\r\n"); else { rcpt << l.mid(9, l.size() - 10); s->write("250 ok\r\n"); } } else if (l == "DATA") { *data = true; s->write("354 dale\r\n"); } else s->write("250 ok\r\n"); } }); connect(s, &QTcpSocket::disconnected, this, [s, in, data] { delete in; delete data; s->deleteLater(); }); }); }
};
static QByteArray letter(const char *from, const char *subject, const QByteArray &body, const char *id, const char *refs = nullptr, const char *extra = "") {
    return QByteArray("From: ") + from + "\r\nTo: Ana <ana@ejemplo.es>\r\nSubject: " + Mime::word(QString::fromUtf8(subject)) + "\r\nDate: Thu, 24 Dec 2026 09:00:00 +0100\r\nMessage-ID: <" + id + ">\r\n" + (refs ? QByteArray("References: <") + refs + ">\r\nIn-Reply-To: <" + refs + ">\r\n" : QByteArray()) + extra + "MIME-Version: 1.0\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n" + body;
}
class TstCorreo : public QObject {
    Q_OBJECT
    MailAccount account(FakeImap *i, FakeSmtp *s = nullptr) { MailAccount a; a.id = "uno"; a.type = "correo"; a.address = "ana@ejemplo.es"; a.in = {"127.0.0.1", "ana@ejemplo.es", i->serverPort(), MailLink::Plain, {}}; if (s) a.out = {"127.0.0.1", "ana@ejemplo.es", s->serverPort(), MailLink::Plain, {}}; return a; }
private slots:
    void cabeceras() {
        QCOMPARE(Mime::words("=?ISO-8859-1?Q?A=F1o?= =?ISO-8859-1?Q?_nuevo?="), QString("Año nuevo")); QCOMPARE(Mime::words("=?utf-8?B?8J+OhCBOYXZpZGFk?= en casa"), QString::fromUtf8("🎄 Navidad en casa"));
        const auto l = Mime::addresses("\"Pérez, Ana\" <ana@a.es>, =?utf-8?Q?Jos=C3=A9?= <jose@b.es>, solo@c.es"); QCOMPARE(l.size(), 3); QCOMPARE(l[0].name, QString("Pérez, Ana")); QCOMPARE(l[1].name, QString("José")); QCOMPARE(l[2].mail, QString("solo@c.es"));
        for (const QString &t : {QString("Hola"), QString("Reunión del día 8 · presupuesto añadido y muchas cosas más que contar en un asunto larguísimo"), QString::fromUtf8("🎄🎁 Feliz Navidad")}) QCOMPARE(Mime::words(Mime::word(t)), t);
        QCOMPARE(Mime::date("Thu, 24 Dec 2026 09:30:00 +0100"), QDateTime(QDate(2026, 12, 24), QTime(8, 30), Qt::UTC)); QCOMPARE(Mime::date(Mime::date(QDateTime(QDate(2026, 6, 1), QTime(8, 30), Qt::UTC))), QDateTime(QDate(2026, 6, 1), QTime(8, 30), Qt::UTC));
        QByteArray v; QHash<QByteArray, QString> p; Mime::fields("attachment; filename*0*=utf-8''Informe%20; filename*1*=a%C3%B1o.pdf", v, p); QCOMPARE(v, QByteArray("attachment")); QCOMPARE(p["filename"], QString("Informe año.pdf"));
    }
    void idaYvuelta() {
        MailDraft d; d.from = {"Ana Pérez", "ana@ejemplo.es"}; d.to = {{"José", "jose@b.es"}}; d.bcc = {{"", "oculto@b.es"}}; d.subject = "Año nuevo"; d.html = "<p>Hola, <b>José</b></p><img src=\"cid:foto1\">\n.punto"; d.files = {{"informe año.pdf", "application/pdf", QByteArray(5000, 'x'), {}}, {"foto.png", "image/png", "PNG!", "foto1"}}; d.id = Mime::newId("ana@ejemplo.es"); d.date = QDateTime::currentDateTime();
        const QByteArray raw = Mime::build(d); QVERIFY(!raw.contains("oculto@b.es")); for (const QByteArray &l : raw.split('\n')) QVERIFY2(l.size() <= 999, "línea demasiado larga");
        const MailBody b = Mime::pick(Mime::parse(raw)); QVERIFY(b.html.contains("<b>José</b>")); QVERIFY(b.plain.contains("Hola")); QCOMPARE(b.files.size(), 1); QCOMPARE(b.files[0].file, QString("informe año.pdf")); QCOMPARE(b.files[0].body.size(), 5000); QCOMPARE(b.inlined.size(), 1); QCOMPARE(b.inlined[0].body, QByteArray("PNG!"));
    }
    void textos() {
        QCOMPARE(Mime::plain("<style>p{color:red}</style><div style='display:none'>oculto</div><p>Uno&nbsp;y <b>dos</b></p><p>Tres<br>cuatro &amp; cinco</p>").simplified(), QString("Uno y dos Tres cuatro & cinco"));
        const QString h = Mime::html("Mira https://bc.es/a?b=1&c=2.\n> citado\n>> más\n<script>"); QVERIFY(h.contains("href=\"https://bc.es/a?b=1&amp;c=2\"")); QCOMPARE(h.count("<blockquote"), 2); QVERIFY(!h.contains("<script>"));
        QCOMPARE(Mime::subjectKey("Re: RV: Fwd: Presupuesto"), Mime::subjectKey("Presupuesto"));
    }
    void trocear() {
        const ImapValue v = ImapValue::line("1 FETCH (UID 5 FLAGS (\\Seen $x) BODY[HEADER.FIELDS (A B)] {4}\r\na)b( X NIL Y \"q\\\"w\")"); QCOMPARE(v.at(0).num(), 1); const ImapValue &f = v.at(2); QCOMPARE(f.at(1).num(), 5); QCOMPARE(f.at(3).l.size(), 2); QCOMPARE(f.at(4).s, QByteArray("BODY[HEADER.FIELDS (A B)]")); QCOMPARE(f.at(5).s, QByteArray("a)b(")); QCOMPARE(f.at(7).kind, ImapValue::Nil); QCOMPARE(f.at(9).s, QByteArray("q\"w"));
        QCOMPARE(Imap::fromUtf7(Imap::toUtf7("Año & más/日本")), QString("Año & más/日本")); QCOMPARE(Imap::toUtf7("A&B"), QByteArray("A&-B")); QCOMPARE(Imap::set({5, 1, 2, 3, 9}), QByteArray("1:3,5,9"));
    }
    void mientrasTanto() {         // llega un mensaje cuando la entrada ya se ha mirado y se está con otro buzón: no espera a la ronda siguiente
        FakeImap s; QTemporaryDir d; qputenv("BC_CORREO", d.path().toUtf8()); s.add("INBOX", letter("José <jose@b.es>", "Uno", "uno", "m1@b")); bool sent = false;
        s.opened = [&](const QByteArray &box) { if (box != "Papelera" || sent) return; sent = true; s.add("INBOX", letter("Eva <eva@b.es>", "Dos", "dos", "m2@b")); };
        QMutex k; int fresh = 0; MailStore st; MailWorker w(account(&s), "clave-ñ", [&](const QVariantMap &m) { QMutexLocker l(&k); if (m.value("e") == "new") ++fresh; }, false); w.start(); QTRY_VERIFY_WITH_TIMEOUT([&] { QMutexLocker l(&k); return fresh; }() == 1, 15000);
        QTest::qWait(300); QCOMPARE(s.log.count("SELECT INBOX") + s.log.count("SELECT INBOX (CONDSTORE)") + s.log.count("SELECT \"INBOX\" (CONDSTORE)") < 8, true); w.stop(); QTRY_VERIFY_WITH_TIMEOUT(w.isFinished(), 8000);
    }
    void recibir_data() { QTest::addColumn<bool>("moderno"); QTest::newRow("con todo") << true; QTest::newRow("servidor antiguo") << false; }
    void recibir() {
        QFETCH(bool, moderno); FakeImap s; s.move = s.condstore = s.uidplus = moderno; QTemporaryDir d; qputenv("BC_CORREO", d.path().toUtf8());
        s.add("INBOX", letter("José <jose@b.es>", "Cena de Navidad", "¿Quedamos a las nueve?\r\nUn abrazo", "a1@b")); s.add("INBOX", letter("Eva <eva@b.es>", "Re: Cena de Navidad", "Yo llevo el postre", "a2@b", "a1@b"), {"\\Seen"}); s.add("INBOX", letter("Boletín <hola@tienda.es>", "Ofertas", "Todo al 50 %", "a3@b", nullptr, "List-Id: <tienda>\r\nList-Unsubscribe: <https://tienda.es/baja>\r\n"));
        MailDraft m; m.from = {"Luis", "luis@b.es"}; m.to = {{"Ana", "ana@ejemplo.es"}}; m.subject = "Fotos del viaje"; m.html = "<p>Aquí van</p><img src=\"cid:f1\">"; const QByteArray big = QByteArray("0123456789abcdef").repeated(90000); m.files = {{"viaje.zip", "application/zip", big, {}}, {"foto.png", "image/png", "PNGDATOS", "f1"}}; m.id = "<a4@b>"; m.date = QDateTime::currentDateTime(); s.add("INBOX", Mime::build(m));
        QMutex k; QVariantList told; const auto count = [&](const QString &e) { QMutexLocker l(&k); int n = 0; for (const QVariant &v : std::as_const(told)) if (v.toMap().value("e") == e) ++n; return n; }; const auto last = [&](const QString &e) { QMutexLocker l(&k); for (qsizetype i = told.size() - 1; i >= 0; --i) if (told[i].toMap().value("e") == e) return told[i].toMap(); return QVariantMap(); };
        MailStore st; MailWorker w(account(&s), "clave-ñ", [&](const QVariantMap &m) { QMutexLocker l(&k); told << m; }, false); w.start(); QTRY_COMPARE_WITH_TIMEOUT(count("busy"), 2, 15000);
        const MailBox in = st.box("uno", "inbox"); QVERIFY(in.id); QCOMPARE(in.unseen, 3); QCOMPARE(st.boxes("uno").size(), 6); QCOMPARE(st.box("uno", "trash").path, QString("Papelera"));
        auto t = st.threads({in.id}); QCOMPARE(t.size(), 3); int two = 0; qint64 cena = 0; for (const MailThread &x : t) if (x.count == 2) { ++two; cena = x.thread; QCOMPARE(x.unseen, 1); } QCOMPARE(two, 1); const auto con = st.items(st.conversation(cena, 0)); QCOMPARE(con.size(), 2); QCOMPARE(con[0].subject, QString("Cena de Navidad")); QCOMPARE(con[0].snippet, QString("¿Quedamos a las nueve? Un abrazo"));
        // El texto y las imágenes del mensaje ya están aquí; el adjunto se trae al pedirlo
        qint64 fotos = 0; st.db.each("SELECT id FROM msg WHERE subject='Fotos del viaje'", {}, [&](const Db::Row &r) { fotos = r.n(0); }); MailBody b; QVERIFY(st.body(fotos, &b)); QVERIFY(b.html.contains("Aquí van")); QCOMPARE(st.inlineData(fotos, "f1"), QByteArray("PNGDATOS")); QCOMPARE(b.files.size(), 1); QCOMPARE(st.item(fotos).files, 1);
        w.ask({{"c", "file"}, {"id", fotos}, {"s", b.files[0].section}, {"path", d.filePath("viaje.zip")}}); QTRY_VERIFY_WITH_TIMEOUT(last("file").value("ok").toBool(), 10000); QFile f(d.filePath("viaje.zip")); QVERIFY(f.open(QIODevice::ReadOnly)); QCOMPARE(f.readAll(), big);
        // Búsqueda sin acentos ni mayúsculas, por palabras empezadas y por campo
        QCOMPARE(st.search("navid postr", {in.id}).size(), 1); QCOMPARE(st.search("de:jose", {in.id}).size(), 1); QCOMPARE(st.search("con:adjunto", {in.id}).size(), 1); QCOMPARE(st.search("nada", {in.id}).size(), 0);
        // Llega uno mientras se espera
        s.add("INBOX", letter("José <jose@b.es>", "Re: Cena de Navidad", "¡Genial!", "a5@b", "a2@b")); QTRY_COMPARE_WITH_TIMEOUT(count("new"), 1, 10000); QCOMPARE(st.conversation(cena, 0).size(), 3); QCOMPARE(last("new").value("ids").toList().size(), 1);
        // Leído en otro equipo
        s.find("INBOX", "a3@b")->flags << "\\Seen"; s.find("INBOX", "a3@b")->mod = ++s.mod; w.ask({{"c", "now"}}); QTRY_VERIFY_WITH_TIMEOUT(st.db.number("SELECT flags&1 FROM msg WHERE mid='a3@b'") == 1, 10000);
        // Cambios de este equipo: marcar, mover y deshacer antes de subirlo
        const qint64 a1 = st.db.number("SELECT id FROM msg WHERE mid='a1@b'"), a2 = st.db.number("SELECT id FROM msg WHERE mid='a2@b'"); const MailBox bin = st.box("uno", "trash"), arch = st.box("uno", "archive");
        st.db.run("UPDATE msg SET flags=flags|3, color=5 WHERE id=?", {a1}); st.op("uno", "flags", {{"ids", QVariantList{a1}}, {"mask", 3}, {"color", true}}); st.db.run("UPDATE msg SET box=? WHERE id=?", {arch.id, a1}); st.op("uno", "move", {{"ids", QVariantList{a1}}}); st.db.run("UPDATE msg SET box=? WHERE id=?", {bin.id, a2}); st.op("uno", "move", {{"ids", QVariantList{a2}}}); st.db.run("UPDATE msg SET box=sbox WHERE id=?", {a2}); st.op("uno", "move", {{"ids", QVariantList{a2}}}); w.ask({{"c", "ops"}});
        QTRY_VERIFY_WITH_TIMEOUT(s.find("Archivo", "a1@b"), 10000); QVERIFY(s.find("INBOX", "Message-ID: <a2@b>")); QTRY_VERIFY_WITH_TIMEOUT(!s.find("INBOX", "Message-ID: <a1@b>"), 5000); const auto fl = s.find("Archivo", "a1@b")->flags; QVERIFY(fl.contains("\\Seen") && fl.contains("\\Flagged") && fl.contains("$MailFlagBit0") && fl.contains("$MailFlagBit2") && !fl.contains("$MailFlagBit1")); QTRY_COMPARE_WITH_TIMEOUT(st.ops("uno").size(), 0, 10000);
        w.ask({{"c", "now"}}); QTRY_COMPARE_WITH_TIMEOUT(count("busy"), 6, 10000); QCOMPARE(st.db.number("SELECT count(*) FROM msg WHERE mid='a1@b'"), 1); QCOMPARE(st.db.number("SELECT id FROM msg WHERE mid='a1@b' AND sbox=?", {arch.id}), a1); QVERIFY(st.body(a1, &b));         // el mismo mensaje, con su texto, en su sitio nuevo
        // Borrado en otro equipo y caída de la conexión
        { auto &l = s.boxes["INBOX"].l; for (qsizetype i = 0; i < l.size(); ++i) if (l[i].raw.contains("a3@b")) l.removeAt(i); } s.drop(); s.add("INBOX", letter("Eva <eva@b.es>", "Tras la caída", "sigo aquí", "a6@b")); w.ask({{"c", "now"}}); QTRY_COMPARE_WITH_TIMEOUT(st.db.number("SELECT count(*) FROM msg WHERE mid='a6@b'"), 1, 20000); QTRY_COMPARE_WITH_TIMEOUT(st.db.number("SELECT count(*) FROM msg WHERE mid='a3@b'"), 0, 10000);
        // Un buzón nuevo
        st.op("uno", "mkbox", {{"path", "Trabajo.Año"}}); w.ask({{"c", "ops"}}); QTRY_VERIFY_WITH_TIMEOUT(st.db.number("SELECT count(*) FROM box WHERE path='Trabajo.Año'") == 1, 10000); QVERIFY(s.boxes.contains("Trabajo.A&APE-o"));
        w.stop(); QTRY_VERIFY_WITH_TIMEOUT(w.isFinished(), 8000);
    }
    void clave() { FakeImap s; QTemporaryDir d; qputenv("BC_CORREO", d.path().toUtf8()); QMutex k; QString e; MailWorker w(account(&s), "mala", [&](const QVariantMap &m) { QMutexLocker l(&k); if (m.value("e") == "state") e = m.value("error").toString(); }, false); w.start(); const auto err = [&] { QMutexLocker l(&k); return e; }; QTRY_COMPARE_WITH_TIMEOUT(err(), QString("clave"), 10000); w.stop(); QTRY_VERIFY_WITH_TIMEOUT(w.isFinished(), 8000); }
    void enviar() {
        FakeImap s; FakeSmtp o; QTemporaryDir d; qputenv("BC_CORREO", d.path().toUtf8()); s.add("INBOX", letter("José <jose@b.es>", "Pregunta", "¿Sí o no?", "p1@b")); QMutex k; QVariantList told; const MailTell tell = [&](const QVariantMap &m) { QMutexLocker l(&k); told << m; }; const auto count = [&](const QString &e) { QMutexLocker l(&k); int n = 0; for (const QVariant &v : std::as_const(told)) if (v.toMap().value("e") == e) ++n; return n; };
        const MailAccount a = account(&s, &o); MailStore st; MailWorker w(a, "clave-ñ", tell, false); w.start(); QTRY_COMPARE_WITH_TIMEOUT(count("busy"), 2, 10000); MailSender out({a}, {{"uno", "clave-ñ"}}, tell); out.start();
        const qint64 q = st.db.number("SELECT id FROM msg WHERE mid='p1@b'"); MailDraft m; m.from = {"Ana", "ana@ejemplo.es"}; m.to = {{"José", "jose@b.es"}}; m.bcc = {{"", "jefa@b.es"}}; m.subject = "Re: Pregunta"; m.html = "<p>Sí</p>"; m.id = "<r1@ana>"; m.inReplyTo = m.references = "<p1@b>"; m.date = QDateTime::currentDateTime();
        const auto put = [&](int ms) { const qint64 id = st.putLocal("uno", "outbox", Mime::build(m), MailStore::Seen); MailOut x; x.msg = id; x.account = "uno"; x.sender = "ana@ejemplo.es"; x.to = {"jose@b.es", "jefa@b.es"}; x.at = QDateTime::currentMSecsSinceEpoch() + ms; x.answers = q; st.queue(x); out.poke(); return id; };
        // Deshacer: se quita antes de que salga
        const qint64 no = put(1500); QTest::qWait(300); st.unqueue(no); st.drop({no}); QTest::qWait(1600); QCOMPARE(o.got.size(), 0);
        const qint64 id = put(500); QTRY_COMPARE_WITH_TIMEOUT(o.got.size(), 1, 10000); QCOMPARE(o.rcpt, (QByteArrayList{"jose@b.es", "jefa@b.es"})); QVERIFY(!o.got[0].contains("jefa@b.es")); QTRY_COMPARE_WITH_TIMEOUT(count("sent"), 1, 5000);
        const MailBox sent = st.box("uno", "sent"); QCOMPARE(st.item(id).box, sent.id); w.ask({{"c", "ops"}}); QTRY_VERIFY_WITH_TIMEOUT(s.find("Enviados", "r1@ana"), 10000); QTRY_VERIFY_WITH_TIMEOUT(s.find("INBOX", "p1@b")->flags.contains("\\Answered"), 5000); w.ask({{"c", "now"}}); QTRY_COMPARE_WITH_TIMEOUT(count("busy"), 4, 10000); QCOMPARE(st.db.number("SELECT count(*) FROM msg WHERE mid='r1@ana'"), 1); QCOMPARE(st.conversation(st.item(q).thread, q).size(), 2);
        o.refuse = true; m.id = "<r2@ana>"; const qint64 bad = put(0); QTRY_COMPARE_WITH_TIMEOUT(count("sent"), 2, 10000); QCOMPARE(st.out().value(0).msg, bad); QCOMPARE(st.out().value(0).error, QString("destinatario"));
        o.refuse = false; m.id = "<r3@ana>"; put(30000); out.finish(); QTRY_VERIFY_WITH_TIMEOUT(out.isFinished(), 8000); QTRY_COMPARE_WITH_TIMEOUT(o.got.size(), 2, 2000);          // al cerrar no se espera a que pase el plazo de deshacer
        w.stop(); QTRY_VERIFY_WITH_TIMEOUT(w.isFinished(), 8000);
    }
    // Con un servidor de verdad: BC_IMAP_REAL=usuario:clave@servidor:puerto,huella
    void real() {
        const QString r = qEnvironmentVariable("BC_IMAP_REAL"); if (r.isEmpty()) QSKIP("sin BC_IMAP_REAL"); QTemporaryDir d; qputenv("BC_CORREO", d.path().toUtf8()); MailAccount a; a.id = "real"; const QString who = r.section('@', 0, 0), where = r.section('@', 1).section(',', 0, 0); a.in = {where.section(':', 0, 0), who.section(':', 0, 0), where.section(':', 1).toInt(), MailLink::Tls, QByteArray::fromHex(r.section(',', 1).toLatin1())};
        Imap i; i.link.trust = a.in.trust; QVERIFY2(i.open(a.in.host, a.in.port, a.in.mode), qPrintable(i.error)); QVERIFY(i.login(a.in.user, who.section(':', 1))); for (const ImapBox &b : i.boxes()) qInfo() << b.path << b.use; bool ok = false; MailDraft m; m.from = {"José Ñu", "jose@b.es"}; m.to = {{"Ana \"la jefa\"", "ana@b.es"}}; m.subject = "Prueba \"real\" con ñ"; m.html = "<p>Hola</p><img src=\"cid:x\">"; m.files = {{"año (1).pdf", "application/pdf", QByteArray(300000, 'z'), {}}, {"x.png", "image/png", "PNG", "x"}}; m.id = "<real1@b>"; m.date = QDateTime::currentDateTime();
        for (int n = 0; n < 3; ++n) { m.id = "<real" + QByteArray::number(n) + "@b>"; QVERIFY(i.append("INBOX", Mime::build(m), "", &ok)); QVERIFY(ok); }
        QMutex k; QVariantList told; const auto count = [&](const QString &e) { QMutexLocker l(&k); int n = 0; for (const QVariant &v : std::as_const(told)) if (v.toMap().value("e") == e) ++n; return n; }; MailStore st; MailWorker w(a, who.section(':', 1), [&](const QVariantMap &m) { QMutexLocker l(&k); told << m; }, false); w.start(); QTRY_COMPARE_WITH_TIMEOUT(count("busy"), 2, 20000); const MailBox in = st.box("real", "inbox"); const auto l = st.threads({in.id}, 0, 0, false); QVERIFY(l.size() >= 3); MailBody b; QVERIFY(st.body(l[0].id, &b)); const MailItem it = st.item(l[0].id); QCOMPARE(it.subject, m.subject); QCOMPARE(it.who, QString("José Ñu")); QCOMPARE(b.files.value(0).file, QString("año (1).pdf")); QCOMPARE(st.inlineData(l[0].id, "x"), QByteArray("PNG"));
        QElapsedTimer t; t.start(); m.id = "<vivo@b>"; i.append("INBOX", Mime::build(m), "", &ok); QTRY_COMPARE_WITH_TIMEOUT(count("new"), 1, 10000); qInfo() << "aviso de correo nuevo en" << t.elapsed() << "ms";
        const MailBox bin = st.box("real", "trash"); QVERIFY(bin.id); QVariantList ids; for (const auto &x : st.threads({in.id}, 0, 0, false)) { ids << x.id; st.db.run("UPDATE msg SET box=? WHERE id=?", {bin.id, x.id}); } st.op("real", "move", {{"ids", ids}}); w.ask({{"c", "ops"}}); const auto left = [&] { return i.select("INBOX", true).exists; }; QTRY_COMPARE_WITH_TIMEOUT(left(), 0, 10000); QTRY_COMPARE_WITH_TIMEOUT(st.ops("real").size(), 0, 5000);
        QVariantList u; for (const quint32 x : st.uids(bin.id)) u << x; st.op("real", "expunge", {{"l", QVariantList{QVariant(QVariantList{bin.id, u})}}}); w.ask({{"c", "ops"}}); QTRY_COMPARE_WITH_TIMEOUT(i.select(bin.path, true).exists, 0, 10000); w.stop(); QTRY_VERIFY_WITH_TIMEOUT(w.isFinished(), 8000);
    }
};
QTEST_GUILESS_MAIN(TstCorreo)
#include "tst_correo.moc"
