#include "mailstore.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>

QString MailStore::dir() { if (const QString d = qEnvironmentVariable("BC_CORREO"); !d.isEmpty()) return d; return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/correo"; }
static QString made(const QString &d0) { const QString d = d0.isEmpty() ? MailStore::dir() : d0; if (!QFile::exists(d)) { QDir().mkpath(d); QFile::setPermissions(d, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); } return d; }      // solo para su dueño
MailStore::MailStore(const QString &d) : db(made(d) + "/correo.db"), m_dir(made(d)) {
    if (db.number("PRAGMA user_version") >= 1) return;
    db.script(R"(BEGIN IMMEDIATE;
CREATE TABLE IF NOT EXISTS box(id INTEGER PRIMARY KEY, account TEXT NOT NULL, path TEXT NOT NULL, name TEXT, sep TEXT, use TEXT, pick INT DEFAULT 1, validity INT DEFAULT 0, next INT DEFAULT 0, first INT DEFAULT 0, mod INT DEFAULT 0, total INT DEFAULT 0, unseen INT DEFAULT 0, synced INT DEFAULT 0, UNIQUE(account, path));
CREATE TABLE IF NOT EXISTS msg(id INTEGER PRIMARY KEY, account TEXT NOT NULL, box INT NOT NULL, sbox INT, uid INT, mid TEXT, thread INT, subject TEXT, who TEXT, mail TEXT, too TEXT, cc TEXT, bcc TEXT, reply TEXT, date INT, size INT, flags INT DEFAULT 0, color INT DEFAULT 0, files INT DEFAULT 0, snippet TEXT, state INT DEFAULT 0, refs TEXT, unsub TEXT, struct BLOB, UNIQUE(sbox, uid));
CREATE INDEX IF NOT EXISTS msg_box ON msg(box, date); CREATE INDEX IF NOT EXISTS msg_thread ON msg(thread); CREATE INDEX IF NOT EXISTS msg_unseen ON msg(box) WHERE (flags&33)=0; CREATE INDEX IF NOT EXISTS msg_mid ON msg(account, mid);
CREATE TABLE IF NOT EXISTS body(msg INTEGER PRIMARY KEY REFERENCES msg(id) ON DELETE CASCADE, html TEXT, plain TEXT, files TEXT);
CREATE TABLE IF NOT EXISTS pic(msg INT REFERENCES msg(id) ON DELETE CASCADE, cid TEXT, type TEXT, data BLOB, PRIMARY KEY(msg, cid)) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS ref(account TEXT, mid TEXT, thread INT, PRIMARY KEY(account, mid)) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS op(id INTEGER PRIMARY KEY, account TEXT, kind TEXT, data TEXT, tries INT DEFAULT 0, time INT);
CREATE TABLE IF NOT EXISTS raw(msg INTEGER PRIMARY KEY REFERENCES msg(id) ON DELETE CASCADE, data BLOB);
CREATE TABLE IF NOT EXISTS out(msg INTEGER PRIMARY KEY REFERENCES msg(id) ON DELETE CASCADE, account TEXT, sender TEXT, rcpt TEXT, at INT, tries INT DEFAULT 0, error TEXT, answers INT DEFAULT 0, forwards INT DEFAULT 0, draft INT DEFAULT 0);
CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT) WITHOUT ROWID;
CREATE VIRTUAL TABLE IF NOT EXISTS fts USING fts5(subject, who, people, body, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
CREATE TRIGGER IF NOT EXISTS msg_gone AFTER DELETE ON msg BEGIN DELETE FROM fts WHERE rowid = old.id; END;
PRAGMA user_version=1; COMMIT;)");
    for (const char *f : {"/correo.db", "/correo.db-wal", "/correo.db-shm"}) QFile::setPermissions(m_dir + f, QFile::ReadOwner | QFile::WriteOwner);
}
QByteArray MailStore::json(const QVariantList &l) { return l.isEmpty() ? QByteArray() : QJsonDocument(QJsonArray::fromVariantList(l)).toJson(QJsonDocument::Compact); }
QVariantList MailStore::list(const QByteArray &b) { return b.isEmpty() ? QVariantList() : QJsonDocument::fromJson(b).array().toVariantList(); }
QByteArray MailStore::in(qsizetype n) { QByteArray o = "("; for (qsizetype i = 0; i < n; ++i) o += i ? ",?" : "?"; return o + ')'; }
QVariantList MailStore::people(const QList<MailAddress> &l) { QVariantList o; for (const MailAddress &a : l) o << QVariantMap{{"n", a.name}, {"m", a.mail}}; return o; }
QList<MailAddress> MailStore::people(const QVariantList &l) { QList<MailAddress> o; for (const QVariant &v : l) { const QVariantMap m = v.toMap(); o << MailAddress{m.value("n").toString(), m.value("m").toString()}; } return o; }
QStringList MailStore::ids(const QByteArray &h) { QStringList l; for (qsizetype i = 0; (i = h.indexOf('<', i)) >= 0;) { const qsizetype e = h.indexOf('>', i); if (e < 0) break; const QString s = QString::fromUtf8(h.mid(i + 1, e - i - 1)).trimmed(); if (!s.isEmpty() && !l.contains(s)) l << s; i = e; } return l; }

// ---- Marcas: las de siempre y los siete colores de Mail ($MailFlagBit0-2) -------------------------------------------------------
int MailStore::bits(const QStringList &l, int *color) {
    int b = 0, c = 0; for (const QString &f0 : l) { const QString f = f0.toLower(); if (f == "\\seen") b |= Seen; else if (f == "\\flagged") b |= Flagged; else if (f == "\\answered") b |= Answered; else if (f == "\\draft") b |= Draft; else if (f == "\\deleted") b |= Deleted; else if (f == "$forwarded" || f == "forwarded") b |= Forwarded; else if (f == "$junk" || f == "junk") b |= Junk; else if (f == "$mailflagbit0") c |= 1; else if (f == "$mailflagbit1") c |= 2; else if (f == "$mailflagbit2") c |= 4; }
    if (color) *color = c; return b;
}
QByteArray MailStore::names(int f, int c) {
    QByteArrayList l; if (f & Seen) l << "\\Seen"; if (f & Flagged) l << "\\Flagged"; if (f & Answered) l << "\\Answered"; if (f & Draft) l << "\\Draft"; if (f & Deleted) l << "\\Deleted"; if (f & Forwarded) l << "$Forwarded"; if (f & Junk) l << "$Junk"; if (c & 1) l << "$MailFlagBit0"; if (c & 2) l << "$MailFlagBit1"; if (c & 4) l << "$MailFlagBit2"; return l.join(' ');
}

// ---- Buzones -----------------------------------------------------------------------------------------------------------------------
static MailBox boxOf(const Db::Row &r) { MailBox b; b.id = r.n(0); b.account = r.s(1); b.path = r.s(2); b.name = r.s(3); b.sep = r.s(4); b.use = r.s(5).toLatin1(); b.pick = r.n(6); b.validity = quint32(r.n(7)); b.next = quint32(r.n(8)); b.first = quint32(r.n(9)); b.mod = quint64(r.n(10)); b.total = int(r.n(11)); b.unseen = int(r.n(12)); b.synced = r.n(13); return b; }
#define BOX "SELECT id, account, path, name, sep, use, pick, validity, next, first, mod, total, unseen, synced FROM box "
QList<MailBox> MailStore::boxes(const QString &a) { QList<MailBox> l; db.each(a.isEmpty() ? BOX "ORDER BY account, path COLLATE NOCASE" : BOX "WHERE account=? ORDER BY path COLLATE NOCASE", a.isEmpty() ? QVariantList() : QVariantList{a}, [&](const Db::Row &r) { l << boxOf(r); }); return l; }
MailBox MailStore::box(qint64 id) { MailBox b; db.each(BOX "WHERE id=?", {id}, [&](const Db::Row &r) { b = boxOf(r); }); return b; }
MailBox MailStore::box(const QString &a, const QByteArray &use) { MailBox b; db.each(BOX "WHERE account=? AND use=? LIMIT 1", {a, QString::fromLatin1(use)}, [&](const Db::Row &r) { b = boxOf(r); }); if (!b.id && use == "archive") return box(a, "all"); return b; }
void MailStore::saveBoxes(const QString &a, const QList<ImapBox> &l) {
    if (l.isEmpty()) return;
    db.whole([&] {
        QStringList keep; for (const ImapBox &b : l) { keep << b.path; db.run("INSERT INTO box(account, path, name, sep, use, pick) VALUES(?,?,?,?,?,?) ON CONFLICT(account, path) DO UPDATE SET name=excluded.name, sep=excluded.sep, use=excluded.use, pick=excluded.pick", {a, b.path, b.name, QString::fromLatin1(b.sep), QString::fromLatin1(b.use), int(b.pick)}); }
        for (const MailBox &b : boxes(a)) if (!keep.contains(b.path) && b.use != "outbox") dropBox(b.id, true);
        return true;
    });
}
void MailStore::saveBox(const MailBox &b) { db.run("UPDATE box SET validity=?, next=?, first=?, mod=?, total=?, unseen=?, synced=? WHERE id=?", {b.validity, b.next, b.first, qint64(b.mod), b.total, b.unseen, b.synced, b.id}); }
void MailStore::dropBox(qint64 id, bool andBox) { db.run("DELETE FROM msg WHERE sbox=? OR (box=? AND sbox IS NULL)", {id, id}); if (andBox) db.run("DELETE FROM box WHERE id=?", {id}); }
void MailStore::forget(const QString &a) { db.whole([&] { for (const char *q : {"DELETE FROM msg WHERE account=?", "DELETE FROM box WHERE account=?", "DELETE FROM ref WHERE account=?", "DELETE FROM op WHERE account=?", "DELETE FROM out WHERE account=?"}) db.run(q, {a}); return true; }); db.script("VACUUM"); }

// ---- Mensajes -----------------------------------------------------------------------------------------------------------------------
qint64 MailStore::thread(const QString &a, const QStringList &ids) {
    if (ids.isEmpty()) return 0; QVariantList args{a}; for (const QString &i : ids) args << i; QList<qint64> t; db.each("SELECT DISTINCT thread FROM ref WHERE account=? AND mid IN " + in(ids.size()) + " ORDER BY thread", args, [&](const Db::Row &r) { t << r.n(0); });
    qint64 k = t.value(0); if (!k) { k = db.number("SELECT v FROM kv WHERE k='hilo'") + 1; db.run("INSERT OR REPLACE INTO kv VALUES('hilo', ?)", {QString::number(k)}); }
    for (qsizetype i = 1; i < t.size(); ++i) { db.run("UPDATE msg SET thread=? WHERE thread=?", {k, t[i]}); db.run("UPDATE ref SET thread=? WHERE account=? AND thread=?", {k, a, t[i]}); }          // llegó el mensaje que las unía
    for (const QString &i : ids) db.run("INSERT OR IGNORE INTO ref VALUES(?,?,?)", {a, i, k}); return k;
}
static void shape(const MimePart &p, QJsonObject &o) {
    o["t"] = QString::fromLatin1(p.type); if (!p.section.isEmpty()) o["s"] = p.section; if (!p.encoding.isEmpty()) o["e"] = QString::fromLatin1(p.encoding); if (!p.id.isEmpty()) o["i"] = QString::fromUtf8(p.id); if (!p.disposition.isEmpty()) o["d"] = QString::fromLatin1(p.disposition); if (!p.charset.isEmpty()) o["c"] = QString::fromLatin1(p.charset); if (!p.file.isEmpty()) o["f"] = p.file; if (p.size) o["n"] = double(p.size); if (p.flowed) o["w"] = p.delsp ? 2 : 1;
    if (!p.kids.isEmpty()) { QJsonArray k; for (const MimePart &x : p.kids) { QJsonObject y; shape(x, y); k << y; } o["k"] = k; }
}
static MimePart unshape(const QJsonObject &o) {
    MimePart p; p.type = o["t"].toString().toLatin1(); p.section = o["s"].toString(); p.encoding = o["e"].toString().toLatin1(); p.id = o["i"].toString().toUtf8(); p.disposition = o["d"].toString().toLatin1(); p.charset = o["c"].toString().toLatin1(); p.file = o["f"].toString(); p.size = qint64(o["n"].toDouble()); p.flowed = o["w"].toInt(); p.delsp = o["w"].toInt() == 2; for (const QJsonValue &k : o["k"].toArray()) p.kids << unshape(k.toObject()); return p;
}
MimePart MailStore::structure(qint64 id) { QByteArray b; db.each("SELECT struct FROM msg WHERE id=?", {id}, [&](const Db::Row &r) { b = r.b(0); }); return unshape(QJsonDocument::fromJson(b).object()); }
void MailStore::saveStructure(qint64 id, const MimePart &p) { QJsonObject s; shape(p, s); db.run("UPDATE msg SET struct=?, files=? WHERE id=?", {QJsonDocument(s).toJson(QJsonDocument::Compact), int(Mime::pick(p).files.size()), id}); }
static int attached(const MimePart &p) {          // clips de la lista: los adjuntos, no las imágenes del propio diseño
    if (p.multi()) { int n = 0; for (const MimePart &k : p.kids) n += attached(k); return n; }
    if (p.type == "application/pgp-signature" || p.type == "application/pkcs7-signature" || p.type == "application/x-pkcs7-signature" || p.type == "text/calendar") return 0;
    return p.disposition == "attachment" || (!p.file.isEmpty() && !p.type.startsWith("text/") && p.id.isEmpty());
}
qint64 MailStore::put(const MailBox &b, const ImapMessage &m) {
    int color = 0, f = bits(m.flags, &color); if (m.bulk) f |= Bulk; if (m.oneClick) f |= OneClick; const QStringList own = ids(m.id); QStringList all = own; for (const QString &i : ids(m.references) + ids(m.inReplyTo)) if (!all.contains(i)) all << i; if (all.size() > 40) all = all.mid(0, 1) + all.mid(all.size() - 39);
    const qint64 now = QDateTime::currentSecsSinceEpoch(); qint64 date = m.date.isValid() ? m.date.toSecsSinceEpoch() : 0; const qint64 got = m.received.isValid() ? m.received.toSecsSinceEpoch() : 0; if (!date || date > now + 86400) date = got ? got : now;      // fechas del futuro (correo basura) no se quedan arriba
    const MailAddress from = m.from.value(0); QJsonObject s; shape(m.body, s); QByteArray unsub = m.unsubscribe.left(2000);
    const QVariantList v{b.account, b.id, b.id, m.uid, own.value(0), thread(b.account, all), m.subject, from.show(), from.mail, json(people(m.to)), json(people(m.cc)), json(people(m.bcc)), m.replyTo == m.from ? QByteArray() : json(people(m.replyTo)), date, m.size, f, color, attached(m.body), all.mid(1).join(' '), QString::fromUtf8(unsub), QJsonDocument(s).toJson(QJsonDocument::Compact)};
    const qint64 had = db.number("SELECT id FROM msg WHERE sbox=? AND uid=?", {b.id, m.uid});
    if (had) { db.run("UPDATE msg SET flags=?, color=? WHERE id=?", {f, color, had}); return had; }
    // Ya estaba aquí (enviado, guardado o movido desde este equipo): solo le faltaba su número en el servidor
    if (!own.isEmpty()) if (const qint64 mine = db.number("SELECT id FROM msg WHERE box=? AND sbox IS NULL AND mid=? LIMIT 1", {b.id, own[0]})) { db.run("UPDATE msg SET sbox=?, uid=?, flags=?, color=?, size=?, struct=? WHERE id=?", {b.id, m.uid, f, color, m.size, v.last(), mine}); dropRaw(mine); return mine; }
    if (!db.run("INSERT INTO msg(account, box, sbox, uid, mid, thread, subject, who, mail, too, cc, bcc, reply, date, size, flags, color, files, refs, unsub, struct) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", v)) return 0;
    const qint64 id = db.last(); if (!v[5].toLongLong()) { const qint64 t = db.number("SELECT v FROM kv WHERE k='hilo'") + 1; db.run("INSERT OR REPLACE INTO kv VALUES('hilo', ?)", {QString::number(t)}); db.run("UPDATE msg SET thread=? WHERE id=?", {t, id}); }
    QString who; for (const MailAddress &a : m.to + m.cc) who += a.name + ' ' + a.mail + ' '; db.run("INSERT INTO fts(rowid, subject, who, people, body) VALUES(?,?,?,?,'')", {id, m.subject, from.name + ' ' + from.mail, who}); return id;
}
void MailStore::setFlags(qint64 box, quint32 uid, const QStringList &l, const QSet<qint64> &skip) {
    qint64 id = 0; int had = 0, hc = 0; db.each("SELECT id, flags, color FROM msg WHERE sbox=? AND uid=?", {box, uid}, [&](const Db::Row &r) { id = r.n(0); had = int(r.n(1)); hc = int(r.n(2)); }); if (!id || skip.contains(id)) return;
    int c = 0; const int f = bits(l, &c) | (had & (Bulk | OneClick)); if (f != had || c != hc) db.run("UPDATE msg SET flags=?, color=? WHERE id=?", {f, c, id});
}
#define ITEM "SELECT id, box, sbox, uid, account, mid, thread, subject, who, mail, too, cc, bcc, reply, date, size, flags, color, files, snippet, state, refs, unsub FROM msg "
QList<MailItem> MailStore::items(const QList<qint64> &want) {
    QHash<qint64, MailItem> h; for (qsizetype i = 0; i < want.size(); i += 200) {
        QVariantList a; for (const qint64 w : want.mid(i, 200)) a << w;
        db.each(ITEM "WHERE id IN " + in(a.size()), a, [&](const Db::Row &r) { MailItem m; m.id = r.n(0); m.box = r.n(1); m.sbox = r.n(2); m.uid = quint32(r.n(3)); m.account = r.s(4); m.mid = r.s(5); m.thread = r.n(6); m.subject = r.s(7); m.who = r.s(8); m.mail = r.s(9); m.to = list(r.b(10)); m.cc = list(r.b(11)); m.bcc = list(r.b(12)); m.reply = list(r.b(13)); m.date = r.n(14); m.size = r.n(15); m.flags = int(r.n(16)); m.color = int(r.n(17)); m.files = int(r.n(18)); m.snippet = r.s(19); m.state = int(r.n(20)); m.references = r.s(21); m.unsubscribe = r.s(22); h[m.id] = m; });
    }
    QList<MailItem> l; for (const qint64 w : want) if (h.contains(w)) l << h[w]; return l;
}
MailItem MailStore::item(qint64 id) { return items({id}).value(0); }
void MailStore::drop(const QList<qint64> &l) { db.whole([&] { for (const qint64 i : l) db.run("DELETE FROM msg WHERE id=?", {i}); return true; }); }
QList<quint32> MailStore::uids(qint64 box) { QList<quint32> l; db.each("SELECT uid FROM msg WHERE sbox=? AND uid IS NOT NULL ORDER BY uid", {box}, [&](const Db::Row &r) { l << quint32(r.n(0)); }); return l; }

void MailStore::saveBody(qint64 id, const MailBody &b) {
    QJsonArray files; for (const MimePart &p : b.files) { QJsonObject o; shape(p, o); files << o; }
    db.whole([&] {
        const MailItem m = item(id); if (!m.id) return false; db.run("INSERT OR REPLACE INTO body VALUES(?,?,?,?)", {id, b.html, b.plain, QJsonDocument(files).toJson(QJsonDocument::Compact)});
        db.run("UPDATE msg SET state=2, snippet=? WHERE id=?", {Mime::snippet(b.plain), id}); for (const MimePart &p : b.inlined) if (!p.body.isEmpty()) saveInline(id, p.id, p.type, p.body);
        QString who; for (const MailAddress &a : people(m.to) + people(m.cc)) who += a.name + ' ' + a.mail + ' ';
        db.run("DELETE FROM fts WHERE rowid=?", {id}); db.run("INSERT INTO fts(rowid, subject, who, people, body) VALUES(?,?,?,?,?)", {id, m.subject, m.who + ' ' + m.mail, who, b.plain.left(200000)}); return true;
    });
}
bool MailStore::body(qint64 id, MailBody *b) { bool ok = false; db.each("SELECT html, plain, files FROM body WHERE msg=?", {id}, [&](const Db::Row &r) { ok = true; b->html = r.s(0); b->plain = r.s(1); for (const QJsonValue &v : QJsonDocument::fromJson(r.b(2)).array()) b->files << unshape(v.toObject()); }); return ok; }
QByteArray MailStore::inlineData(qint64 id, const QByteArray &cid, QByteArray *type) { QByteArray d; db.each("SELECT data, type FROM pic WHERE msg=? AND cid=?", {id, QString::fromUtf8(cid)}, [&](const Db::Row &r) { d = r.b(0); if (type) *type = r.b(1); }); return d; }
void MailStore::saveInline(qint64 id, const QByteArray &cid, const QByteArray &type, const QByteArray &data) { db.run("INSERT OR REPLACE INTO pic VALUES(?,?,?,?)", {id, QString::fromUtf8(cid), QString::fromLatin1(type), data}); }

qint64 MailStore::twin(qint64 id) { return db.number("SELECT o.id FROM msg m JOIN msg o ON o.account=m.account AND o.mid=m.mid AND o.id<>m.id AND o.state=2 WHERE m.id=? AND m.mid<>'' LIMIT 1", {id}); }

// ---- Escritos aquí ----------------------------------------------------------------------------------------------------------------------
MailBox MailStore::outbox(const QString &a) { MailBox b = box(a, "outbox"); if (b.id) return b; db.run("INSERT OR IGNORE INTO box(account, path, name, sep, use, pick) VALUES(?,' salida','','','outbox',0)", {a}); return box(a, "outbox"); }
qint64 MailStore::putLocal(const QString &a, const QByteArray &use, const QByteArray &raw, int flags) {
    const MailBox b = use == "outbox" ? outbox(a) : box(a, use); if (!b.id) return 0; const MimePart root = Mime::parse(raw); const auto h = [&](const char *n) { return Mime::header(raw, n); }; qint64 id = 0;
    db.whole([&] {
        ImapMessage m; m.subject = Mime::words(h("subject")); m.date = Mime::date(h("date")); m.from = Mime::addresses(h("from")); m.replyTo = m.from; m.to = Mime::addresses(h("to")); m.cc = Mime::addresses(h("cc")); m.bcc = Mime::addresses(h("bcc")); m.id = h("message-id"); m.inReplyTo = h("in-reply-to"); m.references = h("references"); m.size = raw.size();
        const QStringList own = ids(m.id); QStringList all = own; for (const QString &i : ids(m.references) + ids(m.inReplyTo)) if (!all.contains(i)) all << i; const MailAddress from = m.from.value(0); QJsonObject s; shape(root, s);
        if (!db.run("INSERT INTO msg(account, box, mid, thread, subject, who, mail, too, cc, bcc, date, size, flags, files, refs, struct) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", {a, b.id, own.value(0), thread(a, all), m.subject, from.show(), from.mail, json(people(m.to)), json(people(m.cc)), json(people(m.bcc)), m.date.isValid() ? m.date.toSecsSinceEpoch() : QDateTime::currentSecsSinceEpoch(), m.size, flags, attached(root), all.mid(1).join(' '), QJsonDocument(s).toJson(QJsonDocument::Compact)})) return false;
        id = db.last(); saveBody(id, Mime::pick(root)); return db.run("INSERT INTO raw VALUES(?,?)", {id, raw});
    });
    return id;
}
QByteArray MailStore::raw(qint64 id) { QByteArray b; db.each("SELECT data FROM raw WHERE msg=?", {id}, [&](const Db::Row &r) { b = r.b(0); }); return b; }
void MailStore::dropRaw(qint64 id) { db.run("DELETE FROM raw WHERE msg=?", {id}); }
void MailStore::queue(const MailOut &o) { db.run("INSERT OR REPLACE INTO out(msg, account, sender, rcpt, at, answers, forwards, draft) VALUES(?,?,?,?,?,?,?,?)", {o.msg, o.account, o.sender, o.to.join('\n'), o.at, o.answers, o.forwards, o.draft}); }
QList<MailOut> MailStore::out() { QList<MailOut> l; db.each("SELECT msg, account, sender, rcpt, at, tries, error, answers, forwards, draft FROM out ORDER BY at", {}, [&](const Db::Row &r) { MailOut o; o.msg = r.n(0); o.account = r.s(1); o.sender = r.s(2); o.to = r.s(3).split('\n', Qt::SkipEmptyParts); o.at = r.n(4); o.tries = int(r.n(5)); o.error = r.s(6); o.answers = r.n(7); o.forwards = r.n(8); o.draft = r.n(9); l << o; }); return l; }
void MailStore::unqueue(qint64 m) { db.run("DELETE FROM out WHERE msg=?", {m}); }
void MailStore::outFailed(qint64 m, const QString &e, qint64 again) { db.run("UPDATE out SET tries=tries+1, error=?, at=? WHERE msg=?", {e, again, m}); }

// ---- Conversaciones ------------------------------------------------------------------------------------------------------------------
QList<MailThread> MailStore::threads(const QList<qint64> &boxes, int must, int mustNot, bool group, int limit, const QStringList &from) {
    QList<MailThread> l; if (boxes.isEmpty()) return l; QVariantList a; for (const qint64 b : boxes) a << b;
    QByteArray q = "SELECT thread, id, " + QByteArray(group ? "max(date), count(*), sum((flags&1)=0), sum((flags&2)=2)" : "date, 1, (flags&1)=0, flags&2") + " FROM msg WHERE box IN " + in(boxes.size()) + " AND (flags&32)=0";
    if (must) q += " AND (flags&" + QByteArray::number(must) + ")=" + QByteArray::number(must); if (mustNot) q += " AND (flags&" + QByteArray::number(mustNot) + ")=0"; if (!from.isEmpty()) { q += " AND mail COLLATE NOCASE IN " + in(from.size()); for (const QString &f : from) a << f; }
    q += group ? " GROUP BY thread ORDER BY max(date) DESC, id DESC" : " ORDER BY date DESC, id DESC"; if (limit) q += " LIMIT " + QByteArray::number(limit);
    db.each(q, a, [&](const Db::Row &r) { MailThread t; t.thread = r.n(0); t.id = r.n(1); t.date = r.n(2); t.count = int(r.n(3)); t.unseen = int(r.n(4)); t.flagged = int(r.n(5)); l << t; }); return l;
}
QList<MailThread> MailStore::search(const QString &text, const QList<qint64> &boxes, bool group, int limit) {
    // «de:», «para:», «asunto:», «con:adjunto», «sin:leer»; lo demás, en todo el mensaje
    QStringList words; int must = 0, mustNot = 0; bool files = false; QString cur; bool quote = false; const auto put = [&] {
        QString w = cur.trimmed(); cur.clear(); if (w.isEmpty()) return; const QString lw = w.toLower(); QString col; if (lw == "con:adjunto" || lw == "has:attachment") { files = true; return; } if (lw == "sin:leer" || lw == "is:unread") { mustNot |= Seen; return; } if (lw == "es:marcado" || lw == "is:flagged") { must |= Flagged; return; }
        for (const auto &k : {std::pair{"de:", "who"}, {"from:", "who"}, {"para:", "people"}, {"to:", "people"}, {"asunto:", "subject"}, {"subject:", "subject"}}) if (lw.startsWith(QLatin1String(k.first))) { col = QLatin1String(k.second); w = w.mid(int(qstrlen(k.first))); }
        w.remove('"'); if (!w.isEmpty()) words << (col.isEmpty() ? QString() : col + " : ") + '"' + w + "\"*"; };
    for (const QChar c : text) { if (c == '"') { quote = !quote; continue; } if (c.isSpace() && !quote) put(); else cur += c; } put();
    QList<MailThread> l; if (boxes.isEmpty() || (words.isEmpty() && !must && !mustNot && !files)) return l; QVariantList a; QByteArray q = "SELECT thread, id, " + QByteArray(group ? "max(date), count(*), sum((flags&1)=0), sum((flags&2)=2)" : "date, 1, (flags&1)=0, flags&2") + " FROM msg WHERE (flags&32)=0";
    if (!words.isEmpty()) { q += " AND id IN (SELECT rowid FROM fts WHERE fts MATCH ?)"; a << words.join(" AND "); } if (files) q += " AND files>0"; if (must) q += " AND (flags&" + QByteArray::number(must) + ")=" + QByteArray::number(must); if (mustNot) q += " AND (flags&" + QByteArray::number(mustNot) + ")=0";
    q += " AND box IN " + in(boxes.size()); for (const qint64 b : boxes) a << b; q += group ? " GROUP BY thread ORDER BY max(date) DESC" : " ORDER BY date DESC"; q += " LIMIT " + QByteArray::number(limit);
    db.each(q, a, [&](const Db::Row &r) { MailThread t; t.thread = r.n(0); t.id = r.n(1); t.date = r.n(2); t.count = int(r.n(3)); t.unseen = int(r.n(4)); t.flagged = int(r.n(5)); l << t; }); return l;
}
QList<qint64> MailStore::conversation(qint64 thread, qint64 around) {
    const qint64 here = db.number("SELECT box FROM msg WHERE id=?", {around}); struct M { qint64 id, box; QString mid; }; QList<M> l; db.each("SELECT msg.id, msg.box, msg.mid, box.use FROM msg LEFT JOIN box ON box.id=msg.box WHERE thread=? AND (flags&32)=0 ORDER BY date, msg.id", {thread}, [&](const Db::Row &r) { const QString u = r.s(3); if ((u == "trash" || u == "junk") && r.n(1) != here) return; l << M{r.n(0), r.n(1), r.s(2)}; });
    QList<qint64> o; QHash<QString, qsizetype> seen; for (const M &m : std::as_const(l)) { if (!m.mid.isEmpty() && seen.contains(m.mid)) { if (m.box == here || m.id == around) o[seen[m.mid]] = m.id; continue; } if (!m.mid.isEmpty()) seen[m.mid] = o.size(); o << m.id; } return o;
}
int MailStore::recount(const QString &a) {       // solo se escribe si ha cambiado algo
    QList<QPair<qint64, qint64>> l; db.each("SELECT b.id, b.unseen, (SELECT count(*) FROM msg WHERE box=b.id AND (flags&33)=0) FROM box b" + QByteArray(a.isEmpty() ? "" : " WHERE account=?"), a.isEmpty() ? QVariantList() : QVariantList{a}, [&](const Db::Row &r) { if (r.n(1) != r.n(2)) l << qMakePair(r.n(0), r.n(2)); });
    for (const auto &p : std::as_const(l)) db.run("UPDATE box SET unseen=? WHERE id=?", {p.second, p.first}); return int(l.size());
}

// ---- Por hacer ------------------------------------------------------------------------------------------------------------------------
void MailStore::op(const QString &a, const QString &k, const QVariantMap &d) { db.run("INSERT INTO op(account, kind, data, time) VALUES(?,?,?,?)", {a, k, QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(d)).toJson(QJsonDocument::Compact)), QDateTime::currentSecsSinceEpoch()}); }
QList<MailOp> MailStore::ops(const QString &a) { QList<MailOp> l; db.each("SELECT id, kind, data, tries FROM op WHERE account=? ORDER BY id", {a}, [&](const Db::Row &r) { MailOp o; o.id = r.n(0); o.kind = r.s(1); o.data = QJsonDocument::fromJson(r.b(2)).object().toVariantMap(); o.tries = int(r.n(3)); l << o; }); return l; }
void MailStore::done(qint64 o) { db.run("DELETE FROM op WHERE id=?", {o}); }
void MailStore::failed(qint64 o) { db.run("UPDATE op SET tries=tries+1 WHERE id=?", {o}); }
QSet<qint64> MailStore::busy(const QString &a) { QSet<qint64> s; for (const MailOp &o : ops(a)) for (const QVariant &v : o.data.value("ids").toList()) s << v.toLongLong(); return s; }
