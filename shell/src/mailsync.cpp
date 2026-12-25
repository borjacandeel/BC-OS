#include "mailsync.h"
#include <QDateTime>
#include <QDir>
#include <QDnsLookup>
#include <QEventLoop>
#include <QFile>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QRegularExpression>
#include <QTimer>
#include <QXmlStreamReader>
#include <QCryptographicHash>

static MailLink::Mode modeOf(const QString &m) { return m == "starttls" ? MailLink::StartTls : m == "plano" ? MailLink::Plain : MailLink::Tls; }
static MailServer server(const QVariantMap &m, const QString &user) { MailServer s; s.host = m.value("host").toString().trimmed(); s.port = m.value("port").toInt(); s.mode = modeOf(m.value("mode").toString()); s.user = m.value("user").toString().isEmpty() ? user : m.value("user").toString(); s.trust = QByteArray::fromHex(m.value("trust").toByteArray()); return s; }
MailAccount MailAccount::from(const QVariantMap &c) {
    MailAccount a; a.id = c.value("id").toString(); a.type = c.value("type").toString(); a.name = c.value("name").toString(); const QString user = c.value("user").toString().trimmed(); a.address = c.value("address").toString().isEmpty() ? user : c.value("address").toString(); a.person = c.value("sender").toString().isEmpty() ? c.value("person").toString() : c.value("sender").toString();
    if (!c.value("mail").toBool() || c.value("oauth").toBool()) return a;
    if (const QString t = qEnvironmentVariable("BC_CORREO_PRUEBA"); !t.isEmpty()) { const QStringList p = t.split(','); a.in = {p[0].section(':', 0, 0), user, p[0].section(':', 1).toInt(), modeOf(p.value(2)), QByteArray::fromHex(p.value(3).toLatin1())}; a.out = {p.value(1).section(':', 0, 0), user, p.value(1).section(':', 1).toInt(), modeOf(p.value(4)), a.in.trust}; return a; }
    if (a.type == "icloud") { a.in = {"imap.mail.me.com", a.address.section('@', 0, 0), 993, MailLink::Tls, {}}; a.out = {"smtp.mail.me.com", a.address, 587, MailLink::StartTls, {}}; }
    else if (a.type == "google") { a.in = {"imap.gmail.com", user, 993, MailLink::Tls, {}}; a.out = {"smtp.gmail.com", user, 465, MailLink::Tls, {}}; }
    else { a.in = server(c.value("imap").toMap(), user); a.out = server(c.value("smtp").toMap(), user); }
    return a;
}

// ---- Un hilo por cuenta ------------------------------------------------------------------------------------------------------------------
static constexpr int kFirst = 2000, kBatch = 100, kKeep = 400;
MailWorker::MailWorker(const MailAccount &a, const QString &s, MailTell t, bool once, QObject *p) : QThread(p), m_a(a), m_secret(s), m_tell(std::move(t)), m_once(once) {}
void MailWorker::ask(const QVariantMap &c) { QMutexLocker l(&m_lock); m_asked << c; m_wake.wakeAll(); if (m_imap) m_imap->link.poke(); }
void MailWorker::stop() { m_stop = true; QMutexLocker l(&m_lock); m_wake.wakeAll(); if (m_imap) m_imap->link.poke(); }
bool MailWorker::pending() { QMutexLocker l(&m_lock); return !m_asked.isEmpty(); }
void MailWorker::changed(qint64 box, bool fresh) { m_s->recount(m_a.id); m_tell({{"e", "changed"}, {"a", m_a.id}, {"box", box}, {"fresh", fresh}}); }
bool MailWorker::connectNow() {
    m_imap->bye(); m_imap->link.trust = m_a.in.trust; bool ok = m_imap->open(m_a.in.host, m_a.in.port, m_a.in.mode) && m_imap->login(m_a.in.user, m_secret);
    if (!ok && m_imap->error == "clave" && m_a.type == "icloud" && m_a.in.user != m_a.address) { m_a.in.user = m_a.address; ok = m_imap->open(m_a.in.host, m_a.in.port, m_a.in.mode) && m_imap->login(m_a.in.user, m_secret); }      // Apple: unas veces con el nombre y otras con la dirección entera
    const QString e = ok ? QString() : m_imap->error; if (e != m_error || ok) { m_error = e; m_tell({{"e", "state"}, {"a", m_a.id}, {"error", e}, {"said", ok ? QString() : m_imap->said}}); }
    return ok;
}
void MailWorker::run() {
    MailStore store; m_s = &store; auto imap = std::make_unique<Imap>(); { QMutexLocker l(&m_lock); m_imap = imap.get(); } imap->hurry = [this] { return m_stop && m_s->ops(m_a.id).isEmpty(); }; int fails = 0, again = 0; bool up = false;
    while (!m_stop) {
        if (!up) {
            up = connectNow();
            if (!up) {
                if (m_once) break; if (m_error == "red") ++fails; const int wait = m_error == "clave" || m_error == "certificado" ? 600000 : std::min(300000, 5000 << std::min(fails, 6));
                QMutexLocker l(&m_lock); QList<QVariantMap> keep; for (const QVariantMap &c : std::as_const(m_asked)) { const QString k = c.value("c").toString(); if (k == "body" || k == "file" || k == "search") m_tell({{"e", k}, {"a", m_a.id}, {"id", c.value("id")}, {"s", c.value("s")}, {"q", c.value("q")}, {"ok", false}, {"error", m_error}}); else if (k == "box") keep << c; } m_asked = keep;      // sin conexión no se deja a nadie esperando
                if (!m_stop) m_wake.wait(&m_lock, wait); continue;
            }
            fails = 0; m_tell({{"e", "busy"}, {"a", m_a.id}, {"on", true}}); ops(); const QList<ImapBox> l = m_imap->boxes(); if (!l.isEmpty()) { store.saveBoxes(m_a.id, l); changed(); } serve(); syncAll(true); m_tell({{"e", "busy"}, {"a", m_a.id}, {"on", false}});
        } else {
            if (m_once) break;
            // Lo pedido (abrir un mensaje, guardar un adjunto, mover…) va siempre delante
            bool down = false, news = false; const MailBox in = store.box(m_a.id, "inbox"); ImapState s; if (in.id) s = m_imap->select(in.path);
            // Lo que llegó mientras se miraban los demás buzones ya no se anuncia al esperar: se nota en los contadores
            news = s.ok && in.synced && (s.next != in.next || s.exists != in.total) && ++again < 4; if (!news) { again = 0; if (!pending()) news = m_imap->idle(300000, &down); }
            if (down) { up = false; if (m_stop) break; continue; } const bool asked = serve(); if (news) { sync(store.box(m_a.id, "inbox"), false); } else if (!asked && !m_stop) syncAll(true);
        }
        if (m_imap->error == "red") up = false;
    }
    if (up && m_imap->error != "red") ops(); { QMutexLocker l(&m_lock); m_imap = nullptr; } imap->bye();
}
bool MailWorker::serve() {
    bool any = false; while (!m_stop) {
        QVariantMap c; { QMutexLocker l(&m_lock); if (m_asked.isEmpty()) break; qsizetype i = 0; for (qsizetype k = 0; k < m_asked.size(); ++k) if (m_asked[k].value("c") == "body") i = k; c = m_asked.takeAt(i); }      // el último mensaje abierto es el que se está mirando
        any = true; const QString k = c.value("c").toString(); const qint64 id = c.value("id").toLongLong();
        if (k == "body") { const bool ok = fetchBody(id, false); m_tell({{"e", "body"}, {"id", id}, {"ok", ok}, {"error", ok ? QString() : m_imap->error}}); if (ok && fetchBody(id, true)) m_tell({{"e", "body"}, {"id", id}, {"ok", true}, {"pictures", true}}); }
        else if (k == "file") { const bool ok = fetchFile(c); if (!ok) m_tell({{"e", "file"}, {"id", id}, {"s", c.value("s")}, {"ok", false}, {"error", m_imap->error}}); }
        else if (k == "ops") ops(); else if (k == "now") { m_tell({{"e", "busy"}, {"a", m_a.id}, {"on", true}}); syncAll(true); m_tell({{"e", "busy"}, {"a", m_a.id}, {"on", false}}); }
        else if (k == "box") { m_watch = id; sync(m_s->box(id), false); } else if (k == "more") { MailBox b = m_s->box(id); b.first = b.first > 1 ? 1 : 0; m_s->saveBox(b); sync(b, true); } else if (k == "search") find(c);
        if (m_imap->error == "red") return any;
    }
    return any;
}
void MailWorker::syncAll(bool all) {
    ops(); const QList<MailBox> l = m_s->boxes(m_a.id); QList<MailBox> order; for (const QByteArray &u : {QByteArray("inbox"), QByteArray("sent"), QByteArray("drafts")}) for (const MailBox &b : l) if (b.use == u) order << b; if (m_watch) for (const MailBox &b : l) if (b.id == m_watch) order.prepend(b); if (all) for (const MailBox &b : l) if (b.pick) order << b;
    QSet<qint64> done; for (const MailBox &b : std::as_const(order)) { if (gone()) return; if (done.contains(b.id) || !b.pick) continue; done << b.id; const MailBox now = m_s->box(b.id);
        // Los demás buzones: primero se pregunta si ha cambiado algo, sin abrirlos
        if (b.use != "inbox" && now.synced) { const ImapState s = m_imap->status(b.path); if (s.ok && s.validity == now.validity && s.next == now.next && s.exists == now.total && (!s.mod || s.mod == now.mod) && (s.mod || QDateTime::currentSecsSinceEpoch() - now.synced < 900)) continue; }
        sync(now, true); }
}
bool MailWorker::sync(MailBox b, bool deep) {
    if (!b.id || !b.pick) return false; const ImapState s = m_imap->select(b.path, true); if (!s.ok) return false; bool touched = false; QList<qint64> fresh;
    if (b.validity && s.validity != b.validity) { m_s->dropBox(b.id, false); b.next = b.first = 0; b.mod = 0; b.synced = 0; touched = true; }                                      // el servidor ha vuelto a numerarlo todo
    b.validity = s.validity; const QSet<qint64> busy = m_s->busy(m_a.id); const bool first = !b.synced;
    const QList<quint32> had = m_s->uids(b.id); const bool same = s.next == b.next && s.exists == b.total && b.synced;
    if (!same || deep) {
        QList<quint32> remote = s.exists ? m_imap->uids() : QList<quint32>(); if (gone()) return false; std::sort(remote.begin(), remote.end());
        if (!b.first) b.first = remote.size() > kFirst ? remote[remote.size() - kFirst] : 1;
        const QSet<quint32> there(remote.begin(), remote.end()), here(had.begin(), had.end()); QList<qint64> lost; m_s->db.each("SELECT id, uid FROM msg WHERE sbox=?", {b.id}, [&](const Db::Row &r) { if (!there.contains(quint32(r.n(1)))) lost << r.n(0); }); if (!lost.isEmpty()) { m_s->drop(lost); touched = true; changed(b.id); }
        QList<quint32> want; for (const quint32 u : std::as_const(remote)) if (u >= b.first && !here.contains(u)) want << u; const int total = int(want.size()); int done = 0;
        while (!want.isEmpty()) {
            const qsizetype n = std::min<qsizetype>(done ? kBatch * 2 : 50, want.size()); const QList<quint32> part = want.mid(want.size() - n); want.remove(want.size() - n, n); QList<ImapMessage> got; if (!m_imap->fetch(Imap::set(part), true, [&](const ImapMessage &m) { got << m; }) && m_imap->error == "red") return false;
            m_s->db.whole([&] { for (const ImapMessage &m : std::as_const(got)) { const bool had2 = m_s->db.number("SELECT count(*) FROM msg WHERE account=? AND mid<>'' AND mid=?", {m_a.id, MailStore::ids(m.id).value(0)}) > 0; const qint64 id = m_s->put(b, m); if (!first && !had2 && id && !(MailStore::bits(m.flags, nullptr) & (MailStore::Seen | MailStore::Deleted)) && b.use == "inbox") fresh << id; } return true; });
            done += int(n); snippets(b); touched = true; changed(b.id); if (total > 300) m_tell({{"e", "progress"}, {"a", m_a.id}, {"box", b.id}, {"done", done}, {"total", total}});
            serve(); if (gone()) return false; if (!m_imap->select(b.path).ok) return false;
        }
        b.total = s.exists;
    }
    // Leídos, marcados…: solo lo que cambió desde la última vez, si el servidor sabe decirlo
    if (!first && !had.isEmpty()) {
        QHash<quint32, QStringList> f; const auto take = [&](const ImapMessage &m) { f[m.uid] = m.flags; }; if (s.mod && b.mod) { if (s.mod != b.mod) m_imap->fetch("1:*", false, take, " (CHANGEDSINCE " + QByteArray::number(b.mod) + ")"); } else m_imap->fetch(QByteArray::number(had.first()) + ":*", false, take);
        if (gone()) return false; if (!f.isEmpty()) { const qint64 c0 = m_s->db.number("SELECT total_changes()"); m_s->db.whole([&] { for (auto i = f.constBegin(); i != f.constEnd(); ++i) m_s->setFlags(b.id, i.key(), i.value(), busy); return true; }); if (m_s->db.number("SELECT total_changes()") != c0) { touched = true; changed(b.id); } }
    }
    b.next = s.next; b.mod = s.mod; b.synced = QDateTime::currentSecsSinceEpoch(); { const MailBox now = m_s->box(b.id); b.unseen = now.unseen; if (now.first && now.first < b.first) b.first = now.first; } m_s->saveBox(b);
    if (!fresh.isEmpty()) { QVariantList l; for (const qint64 i : std::as_const(fresh)) l << i; m_tell({{"e", "new"}, {"a", m_a.id}, {"ids", l}}); }
    if (b.use != "junk" && b.use != "trash" && b.use != "all") bodies(b); return touched;
}
// Qué parte de texto lleva el mensaje (para las dos líneas de la lista) y cuáles hay que traer para enseñarlo entero
static const MimePart *firstText(const MimePart &p) { if (p.multi()) { for (const MimePart &k : p.kids) if (const MimePart *t = firstText(k)) return t; return nullptr; } return p.type.startsWith("text/") && p.type != "text/calendar" && p.disposition != "attachment" ? &p : nullptr; }
static void texts(const MimePart &p, QStringList &l) { if (p.multi()) { for (const MimePart &k : p.kids) texts(k, l); return; } if ((p.type == "text/plain" || p.type == "text/html" || p.type == "text/enriched") && p.disposition != "attachment" && p.size < 6 << 20) l << p.section; }
static void fill(MimePart &p, const QHash<QString, QByteArray> &d) { if (p.multi()) { for (MimePart &k : p.kids) fill(k, d); return; } if (d.contains(p.section)) p.body = Mime::untransfer(d[p.section], p.encoding); }
static MimePart *section(MimePart &p, const QString &s) { if (p.section == s && !p.multi()) return &p; for (MimePart &k : p.kids) if (MimePart *x = section(k, s)) return x; return nullptr; }
void MailWorker::snippets(const MailBox &b) {
    struct W { qint64 id; quint32 uid; MimePart part; }; QHash<QString, QList<W>> by; QList<qint64> none; m_s->db.each("SELECT id, uid FROM msg WHERE sbox=? AND state=0 ORDER BY date DESC LIMIT 400", {b.id}, [&](const Db::Row &r) { const MimePart root = m_s->structure(r.n(0)); if (const MimePart *t = firstText(root)) { MimePart p = *t; by[p.section] << W{r.n(0), quint32(r.n(1)), p}; } else none << r.n(0); });
    for (auto i = by.constBegin(); i != by.constEnd() && !gone(); ++i) {
        QList<quint32> u; for (const W &w : i.value()) u << w.uid; const auto got = m_imap->parts(Imap::set(u), i.key(), 4096);
        m_s->db.whole([&] { for (const W &w : i.value()) { MimePart p = w.part; p.body = Mime::untransfer(got.value(w.uid), p.encoding); const QString t = p.text(); m_s->db.run("UPDATE msg SET state=1, snippet=? WHERE id=? AND state=0", {Mime::snippet(p.type == "text/html" ? Mime::plain(t) : t), w.id}); } return true; });
    }
    if (!none.isEmpty()) m_s->db.whole([&] { for (const qint64 i : std::as_const(none)) m_s->db.run("UPDATE msg SET state=1 WHERE id=?", {i}); return true; });
}
void MailWorker::bodies(const MailBox &b) {        // lo reciente se guarda entero: se abre al momento, se puede buscar y sirve sin conexión
    const qint64 since = QDateTime::currentSecsSinceEpoch() - 60 * 86400; QList<qint64> l; m_s->db.each("SELECT id FROM msg WHERE sbox=? AND state<2 AND date>? ORDER BY date DESC LIMIT " + QByteArray::number(kKeep), {b.id, since}, [&](const Db::Row &r) { l << r.n(0); });
    for (const qint64 id : std::as_const(l)) { if (gone()) return; if (pending()) serve(); if (m_s->db.number("SELECT state FROM msg WHERE id=?", {id}, 2) < 2) { fetchBody(id, false); fetchBody(id, true); } }
}
bool MailWorker::fetchBody(qint64 id, bool pictures) {
    const MailItem m = m_s->item(id); if (!m.id) return false; if (!m.sbox) return m.state == 2 && !pictures;
    if (!pictures) {
        if (m.state == 2) return true; if (const qint64 t = m_s->twin(id)) { MailBody b; if (m_s->body(t, &b)) { m_s->saveBody(id, b); m_s->db.run("INSERT OR IGNORE INTO pic SELECT ?, cid, type, data FROM pic WHERE msg=?", {id, t}); return true; } }
        const MailBox box = m_s->box(m.sbox); if (!m_imap->select(box.path).ok) return false; MimePart root = m_s->structure(id);
        if (root.type.isEmpty() || (root.multi() && root.kids.isEmpty())) { m_imap->fetch(QByteArray::number(m.uid), true, [&](const ImapMessage &x) { root = x.body; }); m_s->saveStructure(id, root); }
        QStringList want; texts(root, want); const auto got = m_imap->sections(m.uid, want); if (!m_imap->error.isEmpty() || (got.isEmpty() && !want.isEmpty())) return false; fill(root, got); m_s->saveBody(id, Mime::pick(root)); return true;
    }
    MailBody b; if (!m_s->body(id, &b) || !b.html.contains("cid:", Qt::CaseInsensitive)) return false; MimePart root = m_s->structure(id); QStringList want; qint64 sum = 0; QList<MimePart *> all{&root}; for (qsizetype i = 0; i < all.size(); ++i) for (MimePart &k : all[i]->kids) all << &k;
    for (const MimePart *p : std::as_const(all)) if (p->type.startsWith("image/") && !p->id.isEmpty() && b.html.contains("cid:" + QString::fromUtf8(p->id), Qt::CaseInsensitive) && (sum += p->size) < 24 << 20 && !m_s->db.number("SELECT count(*) FROM pic WHERE msg=? AND cid=?", {id, QString::fromUtf8(p->id)})) want << p->section;
    if (want.isEmpty()) return false; if (!m_imap->select(m_s->box(m.sbox).path).ok) return false; const auto got = m_imap->sections(m.uid, want);
    for (const MimePart *p : std::as_const(all)) if (got.contains(p->section)) m_s->saveInline(id, p->id, p->type, Mime::untransfer(got[p->section], p->encoding)); return !got.isEmpty();
}
bool MailWorker::fetchFile(const QVariantMap &c) {
    const qint64 id = c.value("id").toLongLong(); const QString sec = c.value("s").toString(), to = c.value("path").toString(); const MailItem m = m_s->item(id); if (!m.id || to.isEmpty()) return false; QFile f(to + ".parcial"); if (!f.open(QIODevice::WriteOnly)) { m_imap->error = "disco"; return false; }
    if (!m.sbox) return false; if (!m_imap->select(m_s->box(m.sbox).path).ok) { f.remove(); return false; }
    if (sec.isEmpty()) { const QByteArray d = m_imap->part(m.uid, QString()); if (d.isEmpty()) { f.remove(); return false; } f.write(d); }
    else {
        MimePart root = m_s->structure(id); const MimePart *p = section(root, sec); if (!p) { f.remove(); return false; } constexpr qint64 kPiece = 76 * 1024 * 8; QByteArray rest; qint64 at = 0;
        while (true) {                                                                          // a trozos: se ve cuánto falta y no se guarda entero en memoria
            const QByteArray d = m_imap->part(m.uid, sec, at, kPiece); if (!m_imap->error.isEmpty() || m_stop) { f.remove(); return false; } at += d.size(); const bool end = d.size() < kPiece;
            if (p->encoding == "base64") { for (const char x : d) if (x != '\r' && x != '\n' && x != ' ') rest += x; const qsizetype n = end ? rest.size() : rest.size() / 4 * 4; f.write(QByteArray::fromBase64(rest.left(n))); rest.remove(0, n); } else rest += d;
            if (p->size > kPiece) m_tell({{"e", "file"}, {"id", id}, {"s", sec}, {"done", double(std::min(at, p->size)) / double(p->size)}}); if (end) break;
        }
        if (p->encoding != "base64") f.write(p->type == "message/rfc822" ? rest : Mime::untransfer(rest, p->encoding));
    }
    f.close(); QFile::remove(to); f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); if (!f.rename(to)) return false; m_tell({{"e", "file"}, {"id", id}, {"s", sec}, {"ok", true}, {"path", to}}); return true;
}
void MailWorker::find(const QVariantMap &c) {
    const QString q = c.value("text").toString(); int n = 0; for (const QVariant &v : c.value("boxes").toList()) {
        const MailBox b = m_s->box(v.toLongLong()); if (b.account != m_a.id || !b.pick || gone() || !m_imap->select(b.path).ok) continue; QList<quint32> l = m_imap->search(q); if (m_imap->error == "red") break; const QList<quint32> had = m_s->uids(b.id); const QSet<quint32> here(had.begin(), had.end()); QList<quint32> want; for (const quint32 u : std::as_const(l)) if (!here.contains(u)) want << u; if (want.size() > 200) want = want.mid(want.size() - 200);
        QList<ImapMessage> got; m_imap->fetch(Imap::set(want), true, [&](const ImapMessage &m) { got << m; }); m_s->db.whole([&] { for (const ImapMessage &m : std::as_const(got)) m_s->put(b, m); return true; }); n += int(got.size()); if (!got.isEmpty()) snippets(b);
        // Los que coinciden solo en el servidor (texto no guardado aquí) también tienen que salir: se traen enteros
        int k = 0; for (const quint32 u : std::as_const(l)) { if (gone() || ++k > 60) break; const qint64 id = m_s->db.number("SELECT id FROM msg WHERE sbox=? AND uid=? AND state<2", {b.id, u}); if (id && fetchBody(id, false)) ++n; }
    }
    m_tell({{"e", "search"}, {"a", m_a.id}, {"q", c.value("q")}, {"ok", m_imap->error != "red"}, {"found", n}}); if (n) changed();
}
// Los cambios hechos en este equipo. No se guarda «qué se hizo», sino «qué mensajes»: al subirlos cuenta cómo están ahora, así
// que deshacer algo antes de subirlo no cuesta nada
void MailWorker::ops() {
    for (const MailOp &o : m_s->ops(m_a.id)) {
        if (m_imap->error == "red") return; bool ok = true; QList<qint64> ids; for (const QVariant &v : o.data.value("ids").toList()) ids << v.toLongLong(); const QList<MailItem> l = m_s->items(ids);
        if (o.kind == "flags") {
            const int mask = o.data.value("mask").toInt(); const bool colors = o.data.value("color").toBool(); QHash<QPair<qint64, int>, QList<quint32>> by; for (const MailItem &m : l) if (m.sbox) by[{m.sbox, (m.flags & mask) | (colors ? m.color << 16 : 0)}] << m.uid;
            for (auto i = by.constBegin(); i != by.constEnd() && ok; ++i) { if (!(ok = m_imap->select(m_s->box(i.key().first).path).ok)) break; const int on = i.key().second & 0xffff, c = i.key().second >> 16; const QByteArray set = Imap::set(i.value()), add = MailStore::names(on, colors ? c : 0), del = MailStore::names(mask & ~on, colors ? 7 & ~c : 0); if (!add.isEmpty()) ok = m_imap->store(set, add, true); if (ok && !del.isEmpty()) ok = m_imap->store(set, del, false); if (ok && (mask & MailStore::Junk)) m_imap->store(set, on & MailStore::Junk ? "$NotJunk NotJunk" : "$NotJunk", !(on & MailStore::Junk)); m_imap->error = m_imap->error == "red" ? "red" : ""; }
        } else if (o.kind == "move") {
            QHash<QPair<qint64, qint64>, QList<MailItem>> by; for (const MailItem &m : l) if (m.sbox && m.sbox != m.box) by[{m.sbox, m.box}] << m;
            for (auto i = by.constBegin(); i != by.constEnd() && ok; ++i) {
                const MailBox a = m_s->box(i.key().first), b = m_s->box(i.key().second); if (!b.id || !(ok = m_imap->select(a.path).ok)) break; QList<quint32> u; for (const MailItem &m : i.value()) u << m.uid; const auto map = m_imap->move(Imap::set(u), b.path, &ok);
                if (ok) m_s->db.whole([&] { for (const MailItem &m : i.value()) { if (map.contains(m.uid)) m_s->db.run("UPDATE OR REPLACE msg SET sbox=?, uid=? WHERE id=?", {b.id, map[m.uid], m.id}); else m_s->db.run("UPDATE msg SET sbox=NULL, uid=NULL WHERE id=?", {m.id}); } return true; });
                else if (m_imap->error != "red") m_s->db.whole([&] { for (const MailItem &m : i.value()) m_s->db.run("UPDATE msg SET box=sbox WHERE id=?", {m.id}); return true; });       // el servidor no deja: vuelve a su sitio
            }
            changed();
        } else if (o.kind == "expunge") { for (const QVariant &v : o.data.value("l").toList()) { const QVariantList p = v.toList(); const MailBox b = m_s->box(p.value(0).toLongLong()); if (b.id && m_imap->select(b.path).ok) { QList<quint32> u; for (const QVariant &x : p.value(1).toList()) u << x.toUInt(); ok = m_imap->store(Imap::set(u), "\\Deleted", true) && m_imap->expunge(Imap::set(u)); } } }
        else if (o.kind == "append") { for (const MailItem &m : l) { if (m.sbox) continue; const QByteArray raw = m_s->raw(m.id); const MailBox b = m_s->box(m.box); if (raw.isEmpty() || !b.id) continue; const quint32 u = m_imap->append(b.path, raw, MailStore::names(m.flags & 0xff, m.color), &ok); if (ok && u) { m_s->db.run("UPDATE OR REPLACE msg SET sbox=?, uid=? WHERE id=?", {b.id, u, m.id}); m_s->dropRaw(m.id); } } }
        else if (o.kind == "mkbox") ok = m_imap->create(o.data.value("path").toString()); else if (o.kind == "mvbox") ok = m_imap->rename(o.data.value("path").toString(), o.data.value("to").toString()); else if (o.kind == "rmbox") ok = m_imap->remove(o.data.value("path").toString());
        if (m_imap->error == "red") return;
        if (!ok && o.tries < 3) { m_s->failed(o.id); continue; } m_s->done(o.id); if (!ok) m_tell({{"e", "refused"}, {"a", m_a.id}, {"kind", o.kind}, {"said", m_imap->said}});
        if (o.kind.endsWith("box")) { const QList<ImapBox> b = m_imap->boxes(); if (!b.isEmpty()) m_s->saveBoxes(m_a.id, b); changed(); }
    }
}

// ---- Enviar --------------------------------------------------------------------------------------------------------------------------------
MailSender::MailSender(QList<MailAccount> l, QHash<QString, QString> s, MailTell t, QObject *p) : QThread(p), m_l(std::move(l)), m_secrets(std::move(s)), m_tell(std::move(t)) {}
void MailSender::poke() { QMutexLocker l(&m_lock); m_go = true; m_wake.wakeAll(); }
void MailSender::finish() { QMutexLocker l(&m_lock); m_end = true; m_wake.wakeAll(); }
void MailSender::setAccounts(const QList<MailAccount> &l, const QHash<QString, QString> &s) { QMutexLocker k(&m_lock); m_l = l; m_secrets = s; m_go = true; m_wake.wakeAll(); }
void MailSender::run() {
    MailStore s; while (true) {
        const qint64 now = QDateTime::currentMSecsSinceEpoch(); qint64 next = -1; bool end; QList<MailAccount> accounts; QHash<QString, QString> secrets; { QMutexLocker l(&m_lock); m_go = false; end = m_end; accounts = m_l; secrets = m_secrets; }
        for (const MailOut &o : s.out()) {
            if (o.at > now && !(end && !o.tries && o.at - now < 60000)) { if (!end) next = next < 0 ? o.at : std::min(next, o.at); continue; }       // al cerrar, lo que solo esperaba por si se deshacía sale ya
            if (end && o.tries && o.at > now) continue; MailAccount a; for (const MailAccount &x : std::as_const(accounts)) if (x.id == o.account) a = x; if (!a.valid()) continue;
            const QByteArray raw = s.raw(o.msg); if (raw.isEmpty()) { s.unqueue(o.msg); continue; } m_tell({{"e", "sending"}, {"id", o.msg}}); Smtp smtp; smtp.link.trust = a.out.trust;
            const bool ok = smtp.open(a.out.host, a.out.port, a.out.mode) && smtp.login(a.out.user, secrets.value(a.id)) && smtp.send(o.sender, o.to, raw); smtp.bye();
            if (!ok) { const bool wait = smtp.error == "red"; s.outFailed(o.msg, smtp.error, QDateTime::currentMSecsSinceEpoch() + (wait ? std::min(3600, 30 << std::min(o.tries, 7)) : 86400 * 365) * 1000ll); m_tell({{"e", "sent"}, {"id", o.msg}, {"ok", false}, {"error", smtp.error}, {"said", smtp.said}}); if (!end) next = QDateTime::currentMSecsSinceEpoch() + 1000; continue; }
            // Ya salió: a Enviados, y al original su flecha de respondido
            s.db.whole([&] {
                s.unqueue(o.msg); const MailBox sent = s.box(a.id, "sent"); if (a.keepsSent() || !sent.id) { if (sent.id) s.db.run("UPDATE msg SET box=?, flags=1 WHERE id=?", {sent.id, o.msg}); else s.drop({o.msg}); } else { s.db.run("UPDATE msg SET box=?, flags=1 WHERE id=?", {sent.id, o.msg}); s.op(a.id, "append", {{"ids", QVariantList{o.msg}}}); }
                for (const auto &[id, bit] : {std::pair{o.answers, int(MailStore::Answered)}, {o.forwards, int(MailStore::Forwarded)}}) if (id) { s.db.run("UPDATE msg SET flags=flags|? WHERE id=?", {bit, id}); s.op(s.item(id).account, "flags", {{"ids", QVariantList{id}}, {"mask", bit}}); }
                return true;
            });
            m_tell({{"e", "sent"}, {"id", o.msg}, {"a", a.id}, {"ok", true}});
        }
        QMutexLocker l(&m_lock); if (m_end) { if (end) break; continue; } if (m_go) continue; if (next < 0) m_wake.wait(&m_lock); else m_wake.wait(&m_lock, ulong(std::max<qint64>(1, next - QDateTime::currentMSecsSinceEpoch())));
    }
}

// ---- Encontrar los servidores ---------------------------------------------------------------------------------------------------------------
static QByteArray get(QNetworkAccessManager &n, const QString &url) {
    QNetworkRequest q{QUrl(url)}; q.setTransferTimeout(8000); q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy); QNetworkReply *r = n.get(q); QEventLoop l; QObject::connect(r, &QNetworkReply::finished, &l, &QEventLoop::quit); l.exec(); const QByteArray b = r->error() == QNetworkReply::NoError ? r->readAll() : QByteArray(); r->deleteLater(); return b;
}
static QVariantMap config(const QByteArray &xml, const QString &address) {          // el archivo de configuración de Mozilla
    QXmlStreamReader x(xml); QVariantMap in, out, cur; QString where; const QString local = address.section('@', 0, 0), dom = address.section('@', 1);
    while (!x.atEnd()) { const auto t = x.readNext(); if (t == QXmlStreamReader::StartElement) { const auto n = x.name(); if (n == QLatin1String("incomingServer") || n == QLatin1String("outgoingServer")) { where = x.attributes().value("type").toString(); cur.clear(); } else if (!where.isEmpty() && (n == QLatin1String("hostname") || n == QLatin1String("port") || n == QLatin1String("socketType") || n == QLatin1String("username") || n == QLatin1String("authentication"))) { const QString k = n.toString(); QString v = x.readElementText(); v.replace("%EMAILADDRESS%", address).replace("%EMAILLOCALPART%", local).replace("%EMAILDOMAIN%", dom); if (k == "authentication") cur["auth"] = cur.value("auth").toString() + ' ' + v; else cur[k == "hostname" ? "host" : k == "socketType" ? "mode" : k == "username" ? "user" : "port"] = v; } }
        else if (t == QXmlStreamReader::EndElement && (x.name() == QLatin1String("incomingServer") || x.name() == QLatin1String("outgoingServer"))) { const QString m = cur.value("mode").toString().toUpper(); cur["mode"] = m == "STARTTLS" ? "starttls" : "tls"; cur["port"] = cur.value("port").toInt(); if (m != "PLAIN") { if (where == "imap" && in.isEmpty()) in = cur; else if (where == "smtp" && out.isEmpty()) out = cur; } where.clear(); } }
    return in.isEmpty() || out.isEmpty() ? QVariantMap() : QVariantMap{{"in", in}, {"out", out}};
}
static QList<QPair<QString, int>> dns(QDnsLookup::Type t, const QString &name) { QDnsLookup d(t, name); QEventLoop l; QObject::connect(&d, &QDnsLookup::finished, &l, &QEventLoop::quit); QTimer::singleShot(5000, &l, &QEventLoop::quit); d.lookup(); l.exec(); QList<QPair<QString, int>> o; if (t == QDnsLookup::SRV) for (const auto &r : d.serviceRecords()) { if (!r.target().isEmpty() && r.target() != ".") o << QPair{r.target(), int(r.port())}; } else for (const auto &r : d.mailExchangeRecords()) o << QPair{r.exchange(), 0}; return o; }
QVariantMap MailSetup::find(const QString &address) {
    const QString dom = address.section('@', 1).toLower().trimmed(); if (dom.isEmpty() || !dom.contains('.')) return {{"error", "direccion"}}; const auto tls = [&](const QString &i, const QString &o, int op, const QString &om) { return QVariantMap{{"in", QVariantMap{{"host", i}, {"port", 993}, {"mode", "tls"}, {"user", address}}}, {"out", QVariantMap{{"host", o}, {"port", op}, {"mode", om}, {"user", address}}}}; };
    static const QStringList ms{"outlook.com", "outlook.es", "hotmail.com", "hotmail.es", "live.com", "msn.com"}; if (ms.contains(dom)) return {{"error", "microsoft"}};       // Microsoft ya solo deja entrar con su propio inicio de sesión
    if (dom == "gmail.com" || dom == "googlemail.com") return tls("imap.gmail.com", "smtp.gmail.com", 465, "tls"); if (dom == "icloud.com" || dom == "me.com" || dom == "mac.com") { QVariantMap m = tls("imap.mail.me.com", "smtp.mail.me.com", 587, "starttls"); QVariantMap i = m["in"].toMap(); i["user"] = address.section('@', 0, 0); m["in"] = i; return m; }
    // Al servidor de fuera solo se le dice el dominio, nunca la dirección
    QNetworkAccessManager n; QStringList l{"https://autoconfig." + dom + "/mail/config-v1.1.xml", "https://" + dom + "/.well-known/autoconfig/mail/config-v1.1.xml", "https://autoconfig.thunderbird.net/v1.1/" + dom}; for (const QString &u : std::as_const(l)) if (const QVariantMap c = config(get(n, u), address); !c.isEmpty()) return c;
    const auto si = dns(QDnsLookup::SRV, "_imaps._tcp." + dom), ss = dns(QDnsLookup::SRV, "_submissions._tcp." + dom), sb = dns(QDnsLookup::SRV, "_submission._tcp." + dom);
    if (!si.isEmpty() && (!ss.isEmpty() || !sb.isEmpty())) return {{"in", QVariantMap{{"host", si[0].first}, {"port", si[0].second}, {"mode", "tls"}, {"user", address}}}, {"out", QVariantMap{{"host", (ss.isEmpty() ? sb : ss)[0].first}, {"port", (ss.isEmpty() ? sb : ss)[0].second}, {"mode", ss.isEmpty() ? "starttls" : "tls"}, {"user", address}}}};
    // El dominio propio lo lleva alguien: quién, según a dónde llega su correo
    for (const auto &mx : dns(QDnsLookup::MX, dom)) { const QString h = mx.first.toLower(); if (h.endsWith("google.com") || h.endsWith("googlemail.com")) return tls("imap.gmail.com", "smtp.gmail.com", 465, "tls"); if (h.endsWith("outlook.com")) return {{"error", "microsoft"}}; if (h.endsWith("icloud.com")) return tls("imap.mail.me.com", "smtp.mail.me.com", 587, "starttls"); const QStringList p = h.split('.', Qt::SkipEmptyParts); if (p.size() >= 2) if (const QVariantMap c = config(get(n, "https://autoconfig.thunderbird.net/v1.1/" + p.mid(p.size() - 2).join('.')), address); !c.isEmpty()) return c; break; }
    for (const QString &h : {"imap." + dom, "mail." + dom, dom}) { MailLink k; if (k.open(h, 993, MailLink::Tls) || k.error == "certificado") { const QString o = h.startsWith("imap.") ? "smtp." + dom : h; MailLink q; const bool s465 = q.open(o, 465, MailLink::Tls) || q.error == "certificado"; return tls(h, o, s465 ? 465 : 587, s465 ? "tls" : "starttls"); } }
    return {{"error", "sin-servidores"}};
}
QVariantMap MailSetup::test(const MailAccount &a, const QString &secret) {
    const auto bad = [&](const QString &where, const QString &e, const QString &said, const MailLink &l) { QVariantMap m{{"ok", false}, {"where", where}, {"error", e}, {"said", said}}; if (!l.certificate.isEmpty()) { m["cert"] = QString::fromLatin1(QCryptographicHash::hash(l.certificate, QCryptographicHash::Sha256).toHex()); } return m; };
    Imap i; i.link.trust = a.in.trust; bool ok = i.open(a.in.host, a.in.port, a.in.mode) && i.login(a.in.user, secret); if (!ok && i.error == "clave" && a.type == "icloud") { ok = i.open(a.in.host, a.in.port, a.in.mode) && i.login(a.address, secret); } if (!ok) return bad("imap", i.error, i.said, i.link); i.bye();
    Smtp s; s.link.trust = a.out.trust; if (!s.open(a.out.host, a.out.port, a.out.mode) || !s.login(a.out.user, secret)) return bad("smtp", s.error, s.said, s.link); s.bye(); return {{"ok", true}};
}
