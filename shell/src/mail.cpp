#include "mail.h"
#include "bclocale.h"
#include "agenda.h"
#include "htmlview.h"
#include <QClipboard>
#include <QCoreApplication>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QMimeData>
#include <QMimeDatabase>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPointer>
#include <QQuickTextDocument>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QTextBlock>
#include <QTextDocument>
#include <QTextList>
#include <QThreadPool>
#include <QUrl>
#include <QUrlQuery>

// ---- La lista ---------------------------------------------------------------------------------------------------------------------------
QVariant MailList::data(const QModelIndex &i, int role) const {
    if (i.row() < 0 || i.row() >= m_l.size()) return {}; const MailThread &t = m_l[i.row()]; if (role == Key) return double(key(t)); if (role == Id) return double(t.id);
    if (role == Row) { const auto k = m_known.constFind(key(t)); if (k != m_known.constEnd()) return *k; if (details) { const int a = std::max(0, i.row() - 10); QList<MailThread> want; for (int n = a; n < std::min<int>(a + 50, int(m_l.size())); ++n) if (!m_known.contains(key(m_l[n]))) want << m_l[n]; details(want, m_known); } return m_known.value(key(t)); }
    return {};
}
int MailList::indexOf(double k) const { for (int i = 0; i < m_l.size(); ++i) if (key(m_l[i]) == qint64(k)) return i; return -1; }
QVariantMap MailList::at(int i) const { if (i < 0 || i >= m_l.size()) return {}; QVariantMap m = data(index(i), Row).toMap(); m["key"] = double(key(m_l[i])); m["id"] = double(m_l[i].id); return m; }
void MailList::touch() { m_known.clear(); if (!m_l.isEmpty()) emit dataChanged(index(0), index(int(m_l.size()) - 1), {Row}); }
void MailList::set(const QList<MailThread> &l, bool group, bool reset) {
    const int had = int(m_l.size()); if (reset || group != m_group) { beginResetModel(); m_l = l; m_group = group; m_known.clear(); endResetModel(); if (had != m_l.size()) emit countChanged(); return; }
    QSet<qint64> now; for (const MailThread &t : l) now << key(t);
    for (int i = int(m_l.size()) - 1; i >= 0;) { if (now.contains(key(m_l[i]))) { --i; continue; } int a = i; while (a > 0 && !now.contains(key(m_l[a - 1]))) --a; beginRemoveRows({}, a, i); for (int k = a; k <= i; ++k) m_known.remove(key(m_l[k])); m_l.remove(a, i - a + 1); endRemoveRows(); i = a - 1; }
    QSet<qint64> here; for (const MailThread &t : std::as_const(m_l)) here << key(t);
    for (int i = 0; i < l.size(); ++i) {
        const qint64 k = key(l[i]);
        if (!here.contains(k)) { int z = i; while (z + 1 < l.size() && !here.contains(key(l[z + 1]))) ++z; beginInsertRows({}, i, z); m_l.insert(i, z - i + 1, MailThread()); for (int n = i; n <= z; ++n) m_l[n] = l[n]; endInsertRows(); i = z; continue; }
        if (key(m_l[i]) != k) { int j = i + 1; while (j < m_l.size() && key(m_l[j]) != k) ++j; if (j >= m_l.size()) break; beginMoveRows({}, j, j, {}, i); m_l.move(j, i); endMoveRows(); }
        const MailThread &o = m_l[i]; if (o.id != l[i].id || o.count != l[i].count || o.unseen != l[i].unseen || o.flagged != l[i].flagged || o.date != l[i].date) { m_l[i] = l[i]; m_known.remove(k); emit dataChanged(index(i), index(i)); }
    }
    if (had != m_l.size()) emit countChanged();
}

// ---- Arranque ------------------------------------------------------------------------------------------------------------------------------
static QVariantMap readJson(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(x.readAll()).object().toVariantMap() : QVariantMap(); }
static QString prefsFile() { return JsonStore::dir() + "/correo-ajustes.json"; }
QByteArray Mail::cidData(qint64 m, const QByteArray &cid) { static thread_local std::unique_ptr<MailStore> s; if (!s) s = std::make_unique<MailStore>(); return s->inlineData(m, cid); }
Mail::Mail(QObject *p) : QObject(p), m_acc(new JsonStore(JsonStore::dir() + "/cuentas.json", this)) {
    HtmlView::cid = &Mail::cidData; const QVariantMap c = readJson(prefsFile()); m_vips = c.value("vips").toStringList(); m_group = c.value("threaded", true).toBool();
    m_list.details = [this](const QList<MailThread> &l, QHash<qint64, QVariantMap> &o) { look(l, o); }; m_late.setSingleShot(true); m_late.setInterval(60); connect(&m_late, &QTimer::timeout, this, [this] { boxes(); rows(false); emit conversationChanged(); });
    m_tick.setInterval(200); connect(&m_tick, &QTimer::timeout, this, [this] { outbox(); }); connect(m_acc, &JsonStore::changed, this, [this] { boxes(); if (!m_p && m_started) start(); }); m_acc->watch();
}
bool Mail::claim(const QString &arg) {
    const QString d = qEnvironmentVariable("XDG_RUNTIME_DIR"), door = (d.isEmpty() ? QDir::tempPath() : d) + "/bc-correo-" + QString::number(qHash(MailStore::dir(), 7) & 0xffffffff, 16); QLocalSocket s; s.connectToServer(door); if (s.waitForConnected(300)) { s.write(arg.toUtf8() + '\n'); s.waitForBytesWritten(500); s.disconnectFromServer(); return false; }
    m_door = new QLocalServer(this); m_door->setSocketOptions(QLocalServer::UserAccessOption); QLocalServer::removeServer(door); m_door->listen(door); connect(m_door, &QLocalServer::newConnection, this, [this] { while (QLocalSocket *c = m_door->nextPendingConnection()) { connect(c, &QLocalSocket::readyRead, c, [this, c] { while (c->canReadLine()) emit asked(QString::fromUtf8(c->readLine()).trimmed()); }); connect(c, &QLocalSocket::disconnected, c, &QObject::deleteLater); } }); return true;
}
QVariantMap Mail::mailto(const QString &u) {
    const QUrl url(u); const QUrlQuery q(url); QVariantMap o; const auto get = [&](const char *k) { return q.queryItemValue(k, QUrl::FullyDecoded).replace("\r\n", "\n"); }; o["to"] = parse(url.path(QUrl::FullyDecoded) + (q.hasQueryItem("to") ? ',' + get("to") : QString())); o["cc"] = parse(get("cc")); o["bcc"] = parse(get("bcc")); o["subject"] = get("subject").simplified(); const QString b = get("body"); if (!b.isEmpty()) o["html"] = b.toHtmlEscaped().replace("\n", "<br>"); return o;
}
Mail::~Mail() { if (m_p) { m_p->disconnect(this); m_p->closeWriteChannel(); m_p->waitForFinished(1); m_p->setParent(nullptr); } }      // termina él solo de enviar lo que quede
void Mail::start() {
    m_started = true; if (!m_s) { m_s = std::make_unique<MailStore>(); boxes(); rows(true); outbox(); }
    if (m_p || !QFile::exists(SyncKick::helper())) return; bool any = false; for (const QVariant &v : m_acc->list()) if (v.toMap().value("mail").toBool()) any = true; if (!any) return;
    m_p = new QProcess(this); m_p->setProcessChannelMode(QProcess::ForwardedErrorChannel); connect(m_p, &QProcess::readyReadStandardOutput, this, [this] { while (m_p && m_p->canReadLine()) heard(m_p->readLine()); });
    connect(m_p, &QProcess::finished, this, [this] { m_p->deleteLater(); m_p = nullptr; m_busy.clear(); emit busyChanged(); QTimer::singleShot(5000, this, [this] { if (m_started) start(); }); }); m_p->start(SyncKick::helper(), {"correo"});
}
void Mail::tell(const QVariantMap &c) { if (m_p) m_p->write(QJsonDocument(QJsonObject::fromVariantMap(c)).toJson(QJsonDocument::Compact) + '\n'); }
void Mail::heard(const QByteArray &line) {
    const QVariantMap m = QJsonDocument::fromJson(line).object().toVariantMap(); const QString e = m.value("e").toString(), a = m.value("a").toString(); const double id = m.value("id").toDouble();
    if (e == "changed") { if (!m_late.isActive()) m_late.start(); }
    else if (e == "busy") { if (m.value("on").toBool()) m_busy << a; else { m_busy.remove(a); m_progress.clear(); } emit busyChanged(); } else if (e == "progress") { m_progress = tr("Descargando mensajes: %1 de %2").arg(m.value("done").toInt()).arg(m.value("total").toInt()); emit busyChanged(); }
    else if (e == "state") { const QString er = m.value("error").toString(); if (er.isEmpty()) m_errors.remove(a); else { m_errors[a] = er; m_busy.remove(a); emit busyChanged(); } boxes(); }
    else if (e == "body") { m_asked.remove(qint64(id)); emit bodyReady(id, m.value("ok").toBool(), m.value("error").toString()); if (!m_late.isActive()) m_late.start(); }
    else if (e == "file") { if (m.contains("done")) emit fileProgress(id, m.value("s").toString(), m.value("done").toDouble()); else emit fileReady(id, m.value("s").toString(), m.value("path").toString(), m.value("ok").toBool()); }
    else if (e == "search") { if (m.value("q").toInt() == m_q && m_searching > 0) { --m_searching; emit busyChanged(); if (m.value("found").toInt()) rows(false); emit searched(); } }
    else if (e == "sending") { if (m_outgoing.value("id").toDouble() == id) { m_outgoing["state"] = "saliendo"; emit outgoingChanged(); } }
    else if (e == "sent") { const bool ok = m.value("ok").toBool(); if (m_outgoing.value("id").toDouble() == id && ok) { m_outgoing.clear(); emit outgoingChanged(); } emit sent(ok, m.value("error").toString(), m.value("said").toString()); if (!m_late.isActive()) m_late.start(); outbox(); }
    else if (e == "refused") emit refused(m.value("said").toString());
}

// ---- Buzones ---------------------------------------------------------------------------------------------------------------------------------
static int rank(const QByteArray &u) { static const QList<QByteArray> o{"inbox", "drafts", "sent", "archive", "junk", "trash", "flagged", "all"}; const int i = int(o.indexOf(u)); return i < 0 ? 100 : i; }
void Mail::boxes() {
    if (!m_s) return; m_s->recount(QString()); m_accounts.clear(); m_mine.clear(); int unread = 0; QHash<QString, QVariantList> by;
    QHash<QString, QList<MailBox>> all; for (const MailBox &b : m_s->boxes()) all[b.account] << b;
    for (const QVariant &v : m_acc->list()) {
        const QVariantMap c = v.toMap(); if (!c.value("mail").toBool()) continue; const QString id = c.value("id").toString(), address = c.value("address").toString().isEmpty() ? c.value("user").toString() : c.value("address").toString(); m_mine << address.toLower(); for (const QVariant &x : c.value("aliases").toList()) m_mine << x.toString().toLower();
        QList<MailBox> l = all.value(id); std::stable_sort(l.begin(), l.end(), [](const MailBox &x, const MailBox &y) { return rank(x.use) < rank(y.use); }); QVariantList o; for (const MailBox &b : std::as_const(l)) { if (b.use == "outbox" || b.use == "flagged" || b.use == "important") continue; if (b.use == "inbox") unread += b.unseen; const int deep = b.sep.isEmpty() || !b.use.isEmpty() ? 0 : int(b.path.count(b.sep)) - (b.path.startsWith("INBOX" + b.sep) ? 1 : 0); o << QVariantMap{{"id", double(b.id)}, {"key", "b:" + QString::number(b.id)}, {"name", b.use == "inbox" ? tr("Entrada") : b.use == "drafts" ? tr("Borradores") : b.use == "sent" ? tr("Enviados") : b.use == "junk" ? tr("No deseado") : b.use == "trash" ? tr("Papelera") : b.use == "archive" ? tr("Archivo") : b.use == "all" ? tr("Todos") : b.name}, {"use", QString::fromLatin1(b.use)}, {"unseen", b.unseen}, {"depth", deep}, {"path", b.path}, {"pick", b.pick}, {"account", id}}; }
        m_accounts << QVariantMap{{"id", id}, {"name", c.value("name")}, {"type", c.value("type")}, {"address", address}, {"sender", c.value("sender").toString().isEmpty() ? c.value("person") : c.value("sender")}, {"signature", c.value("signature")}, {"error", m_errors.value(id)}, {"boxes", o}};
    }
    const auto num = [&](const QString &k, int must, int no, const QStringList &from = {}) { const QList<qint64> b = boxIds(k); if (b.isEmpty()) return 0; return int(m_s->threads(b, must, no, false, 0, from).size()); };
    m_unread = unread; m_totals = {{"entrada", unread}, {"marcados", num("marcados", MailStore::Flagged, 0)}, {"borradores", num("borradores", 0, 0)}, {"vip", m_vips.isEmpty() ? 0 : num("vip", 0, MailStore::Seen, m_vips)}, {"noDeseado", num("noDeseado", 0, MailStore::Seen)}, {"salida", num("salida", 0, 0)}}; emit boxesChanged();
}
QList<qint64> Mail::boxIds(const QString &k) const {
    QList<qint64> o; if (k.startsWith("b:")) return {k.mid(2).toLongLong()}; static const QHash<QString, QByteArray> use{{"entrada", "inbox"}, {"borradores", "drafts"}, {"enviados", "sent"}, {"noDeseado", "junk"}, {"papelera", "trash"}, {"archivo", "archive"}, {"salida", "outbox"}}; const QByteArray u = use.value(k);
    for (const MailBox &b : m_s->boxes()) { if (!u.isEmpty()) { if (b.use == u || (u == "archive" && b.use == "all")) o << b.id; } else if (k == "vip" || k == "hoy" || k == "sinleer") { if (b.use == "inbox") o << b.id; } else if (b.use != "trash" && b.use != "junk" && b.use != "outbox" && b.use != "all" && b.use != "drafts") o << b.id; } return o;
}
QString Mail::title(const QString &k) const {
    if (k.startsWith("b:")) { for (const QVariant &a : m_accounts) for (const QVariant &b : a.toMap().value("boxes").toList()) if (b.toMap().value("key") == k) return b.toMap().value("name").toString(); return {}; }
    static const char *colors[]{QT_TR_NOOP("Rojo"), QT_TR_NOOP("Naranja"), QT_TR_NOOP("Amarillo"), QT_TR_NOOP("Verde"), QT_TR_NOOP("Azul"), QT_TR_NOOP("Morado"), QT_TR_NOOP("Gris")}; if (k.startsWith("c:")) return tr(colors[std::clamp(k.mid(2).toInt(), 0, 6)]);
    return k == "entrada" ? (m_accounts.size() > 1 ? tr("Todos los buzones") : tr("Entrada")) : k == "vip" ? tr("VIP") : k == "marcados" ? tr("Marcados") : k == "hoy" ? tr("Hoy") : k == "sinleer" ? tr("No leídos") : k == "borradores" ? tr("Borradores") : k == "enviados" ? tr("Enviados") : k == "noDeseado" ? tr("No deseado") : k == "papelera" ? tr("Papelera") : k == "archivo" ? tr("Archivo") : k == "salida" ? tr("Bandeja de salida") : QString();
}
void Mail::open(const QString &k) { const bool same = k == m_box && m_query.isEmpty(); m_box = k; m_query.clear(); m_everywhere = false; emit boxChanged(); rows(!same); for (const qint64 b : boxIds(k)) if (k != "salida") { tell({{"c", "box"}, {"id", double(b)}}); } }
void Mail::rows(bool reset) {
    if (!m_s) return; const bool group = m_group && m_box != "borradores" && m_box != "salida" && m_box != "enviados"; const QList<qint64> b = m_query.isEmpty() || !m_everywhere ? boxIds(m_box) : boxIds("todo"); QList<MailThread> l;
    if (!m_query.isEmpty()) l = m_s->search(m_query, b, group); else if (m_box == "vip") l = m_vips.isEmpty() ? l : m_s->threads(b, 0, m_only ? MailStore::Seen : 0, group, 0, m_vips); else if (m_box == "marcados") l = m_s->threads(b, MailStore::Flagged, m_only ? MailStore::Seen : 0, group); else if (m_box == "sinleer") l = m_s->threads(b, 0, MailStore::Seen, group);
    else if (m_box.startsWith("c:")) { l = m_s->threads(b, MailStore::Flagged, 0, false); QList<qint64> ids; for (const MailThread &t : std::as_const(l)) ids << t.id; QSet<qint64> keep; for (const MailItem &i : m_s->items(ids)) if (i.color == m_box.mid(2).toInt()) keep << i.id; l.erase(std::remove_if(l.begin(), l.end(), [&](const MailThread &t) { return !keep.contains(t.id); }), l.end()); }
    else l = m_s->threads(b, 0, m_only ? MailStore::Seen : 0, group);
    if (m_box == "hoy") { const qint64 day = QDate::currentDate().startOfDay().toSecsSinceEpoch(); l.erase(std::remove_if(l.begin(), l.end(), [&](const MailThread &t) { return t.date < day; }), l.end()); } m_list.set(l, group && !m_box.startsWith("c:"), reset);
}
// Lo que se lee en cada fila: quién (los de la conversación), asunto, dos líneas, fecha y sus marcas
void Mail::look(const QList<MailThread> &l, QHash<qint64, QVariantMap> &out) {
    QList<qint64> ids; for (const MailThread &t : l) ids << t.id; QHash<qint64, MailItem> it; for (const MailItem &m : m_s->items(ids)) it[m.id] = m; const bool group = m_group && m_box != "borradores" && m_box != "salida" && m_box != "enviados" && !m_box.startsWith("c:"), sentBox = m_box == "enviados" || m_box == "borradores" || m_box == "salida";
    QHash<qint64, QStringList> people; QHash<qint64, int> count; QHash<qint64, int> files; if (group && !l.isEmpty()) { QVariantList a; QByteArray q; for (const MailThread &t : l) { a << t.thread; q += q.isEmpty() ? "?" : ",?"; } QSet<QString> seen; m_s->db.each("SELECT m.thread, m.who, m.mail, m.mid, m.id, m.files FROM msg m JOIN box b ON b.id=m.box WHERE m.thread IN (" + q + ") AND b.use NOT IN ('trash','junk','drafts') AND (m.flags&32)=0 ORDER BY m.date DESC", a, [&](const Db::Row &r) { const qint64 t = r.n(0); const QString mid = r.s(3), key = QString::number(t) + ' ' + (mid.isEmpty() ? QString::number(r.n(4)) : mid); if (seen.contains(key)) return; seen << key; ++count[t]; files[t] += int(r.n(5)); const QString who = m_mine.contains(r.s(2).toLower()) ? tr("yo") : r.s(1); if (!people[t].contains(who)) people[t] << who; }); }
    const auto names = [&](const QVariantList &v) { QStringList o; for (const MailAddress &a : MailStore::people(v)) o << a.show(); return o.join(", "); }; QHash<qint64, MailBox> bx; for (const MailBox &b : m_s->boxes()) bx[b.id] = b;
    for (const MailThread &t : l) {
        const MailItem m = it.value(t.id); const MailBox b = bx.value(m.box); const bool mine = sentBox || b.use == "sent" || b.use == "drafts" || b.use == "outbox"; QStringList p = people.value(t.thread); const int n = std::max(1, count.value(t.thread, 1)); QString who = m.who; if (group && n > 1) { p.move(std::max<qsizetype>(0, p.indexOf(m_mine.contains(m.mail.toLower()) ? tr("yo") : m.who)), 0); if (p.size() > 1) { for (qsizetype i = 0; i < p.size(); ++i) if (p[i] != tr("yo")) p[i] = p[i].contains('@') ? p[i].section('@', 0, 0) : p[i].section(' ', 0, 0); } who = p.mid(0, 4).join(", "); } else if (mine) who = names(m.to + m.cc);
        const MailAddress first = mine && !m.to.isEmpty() ? MailStore::people(m.to).first() : MailAddress{m.who, m.mail}; out[group ? t.thread : t.id] = {{"who", who.isEmpty() ? tr("(sin destinatarios)") : who}, {"name", first.show()}, {"mail", first.mail}, {"subject", m.subject}, {"text", m.snippet}, {"date", double(t.date)}, {"count", n}, {"unread", t.unseen > 0}, {"flag", t.flagged ? m.flags & MailStore::Flagged ? m.color : 0 : -1}, {"files", m.files > 0 || files.value(t.thread) > 0}, {"answered", bool(m.flags & MailStore::Answered)}, {"forwarded", bool(m.flags & MailStore::Forwarded)}, {"vip", m_vips.contains(m.mail.toLower())}, {"box", b.use.isEmpty() ? b.name : title(b.use == "inbox" ? "entrada" : b.use == "sent" ? "enviados" : b.use == "drafts" ? "borradores" : b.use == "archive" || b.use == "all" ? "archivo" : "")}, {"account", m.account}, {"mine", mine}, {"thread", double(t.thread)}, {"id", double(t.id)}};
    }
}
void Mail::setOnlyUnread(bool o) { if (o == m_only) return; m_only = o; rows(false); emit boxChanged(); }
static void savePrefs(const std::function<void(QVariantMap &)> &f) { QVariantMap c = readJson(prefsFile()); f(c); QDir().mkpath(JsonStore::dir()); QFile x(prefsFile()); if (x.open(QIODevice::WriteOnly)) { x.write(QJsonDocument(QJsonObject::fromVariantMap(c)).toJson()); x.setPermissions(QFile::ReadOwner | QFile::WriteOwner); } }
void Mail::setThreaded(bool t) { if (t == m_group) return; m_group = t; savePrefs([&](QVariantMap &c) { c["threaded"] = t; }); rows(true); emit boxChanged(); }
void Mail::search(const QString &t, bool everywhere) {
    const QString q = t.trimmed(); if (q == m_query && everywhere == m_everywhere) return; m_query = q; m_everywhere = everywhere; m_searching = 0; ++m_q; emit boxChanged(); rows(false);      // la lista se transforma: lo que no coincide se apaga y lo demás sube
   
    if (q.size() >= 3 && !q.contains(':')) { QSet<QString> who; QVariantList b; for (const qint64 i : m_everywhere ? boxIds("todo") : boxIds(m_box)) { const MailBox x = m_s->box(i); if (x.use == "outbox") continue; b << double(i); who << x.account; } m_searching = m_p ? int(who.size()) : 0; for (const QString &a : std::as_const(who)) tell({{"c", "search"}, {"a", a}, {"text", q}, {"boxes", b}, {"q", m_q}}); } emit busyChanged();
}
void Mail::more() { if (m_query.isEmpty()) for (const qint64 b : boxIds(m_box)) if (m_s->box(b).first > 1) tell({{"c", "more"}, {"id", double(b)}}); }
void Mail::check() { if (!m_p) start(); tell({{"c", "now"}}); }
void Mail::seenNew() { tell({{"c", "seen"}}); }

// ---- Un mensaje ----------------------------------------------------------------------------------------------------------------------------------
QVariantList Mail::conversation(double t, double id) { if (!m_s) return {}; QVariantList o; if (!m_group || m_box == "borradores" || m_box == "salida") return {id}; for (const qint64 i : m_s->conversation(qint64(t), qint64(id))) o << double(i); return o; }
QString Mail::kindOf(const QString &type, const QString &name) { static const QMimeDatabase db; const QString s = name.section('.', -1).toLower(); if (type.startsWith("image/")) return "image"; if (type == "application/pdf" || s == "pdf") return "pdf"; if (type.startsWith("audio/")) return "audio"; if (type.startsWith("video/")) return "video"; if (type == "message/rfc822") return "mail"; if (type == "text/calendar" || s == "ics") return "event"; if (type == "text/vcard" || type == "text/x-vcard" || s == "vcf") return "contact"; if (QStringList{"zip", "gz", "xz", "7z", "rar", "tar", "zst"}.contains(s)) return "zip"; return "file"; }
QString Mail::folder() { return MailStore::dir() + "/adjuntos"; }
static QString safeName(QString n, const QString &type) { n = n.section('/', -1).section('\\', -1).simplified(); static const QRegularExpression bad("[\\x00-\\x1f\\x7f\u202a-\u202e\u2066-\u2069]"); n.remove(bad); while (n.startsWith('.')) n.remove(0, 1); if (n.size() > 180) n = n.left(120) + n.right(50); if (n.isEmpty()) { static const QMimeDatabase db; const QString s = db.mimeTypeForName(type).preferredSuffix(); n = Mail::tr("adjunto") + (s.isEmpty() ? QString() : '.' + s); } return n; }      // el nombre lo pone quien escribe: ni rutas ni letras invisibles
QVariantMap Mail::message(double id) {
    const MailItem m = m_s ? m_s->item(qint64(id)) : MailItem(); if (!m.id) return {}; const MailBox b = m_s->box(m.box); MailBody d; const bool got = m.state == 2 && m_s->body(m.id, &d); QVariantList files; const MimePart *cal = nullptr;
    for (const MimePart &p : std::as_const(d.files)) { const QString type = QString::fromLatin1(p.type), name = safeName(p.file, type); if (p.type == "text/calendar") cal = &p; if (p.type == "application/pgp-signature" || p.type.endsWith("pkcs7-signature")) continue; files << QVariantMap{{"s", p.section}, {"name", name}, {"type", type}, {"size", double(p.encoding == "base64" ? p.size * 3 / 4 : p.size)}, {"kind", kindOf(type, name)}}; }
    QVariantMap o{{"id", double(m.id)}, {"thread", double(m.thread)}, {"account", m.account}, {"box", double(m.box)}, {"use", QString::fromLatin1(b.use)}, {"who", m.who}, {"mail", m.mail}, {"to", m.to}, {"cc", m.cc}, {"bcc", m.bcc}, {"reply", m.reply}, {"subject", m.subject}, {"date", double(m.date)}, {"unread", !(m.flags & MailStore::Seen)}, {"flag", m.flags & MailStore::Flagged ? m.color : -1}, {"answered", bool(m.flags & MailStore::Answered)}, {"forwarded", bool(m.flags & MailStore::Forwarded)}, {"text", m.snippet}, {"ready", got}, {"files", files}, {"mine", m_mine.contains(m.mail.toLower())}, {"vip", isVip(m.mail)}, {"list", bool(m.flags & MailStore::Bulk)}, {"unsubscribe", !m.unsubscribe.isEmpty()}, {"invite", cal != nullptr}, {"size", double(m.size)}, {"mid", m.mid}};
    if (got) { o["rich"] = !d.html.isEmpty(); o["html"] = d.html.isEmpty() ? Mime::html(d.plain) : d.html; } if (b.use == "outbox") for (const MailOut &x : m_s->out()) if (x.msg == m.id) { o["error"] = x.error; o["at"] = double(x.at); } return o;
}
void Mail::want(double id) { const MailItem m = m_s->item(qint64(id)); if (!m.id || m.state == 2 || m_asked.contains(m.id)) return; m_asked[m.id] = true; if (m_p) tell({{"c", "body"}, {"id", id}}); else { m_asked.remove(m.id); emit bodyReady(id, false, "red"); } }
QString Mail::file(double id, const QString &sec, const QString &name, bool forced) {
    const QString d = folder() + '/' + QString::number(qint64(id)) + (sec.isEmpty() ? QString() : '-' + QString(sec).replace('.', '_')), f = d + '/' + safeName(name, {}); if (QFile::exists(f) && !forced) return f; QDir().mkpath(d); const MailItem m = m_s->item(qint64(id));
    if (const QByteArray raw = m_s->raw(m.id); !raw.isEmpty()) { QByteArray data = raw; if (!sec.isEmpty()) { const MimePart root = Mime::parse(raw); QList<const MimePart *> l{&root}; for (qsizetype i = 0; i < l.size(); ++i) { if (l[i]->section == sec && !l[i]->multi()) data = l[i]->body; for (const MimePart &k : l[i]->kids) l << &k; } } QFile x(f); if (x.open(QIODevice::WriteOnly)) { x.write(data); x.close(); return f; } }
    tell({{"c", "file"}, {"id", id}, {"s", sec}, {"path", f}}); if (!m_p) emit fileReady(id, sec, {}, false); return {};
}
bool Mail::saveFile(const QString &path, const QString &to) { const QFileInfo i(path); QString d = to.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::DownloadLocation) : to; if (d.startsWith("file:")) d = QUrl(d).toLocalFile(); QDir().mkpath(d); QString f = d + '/' + i.fileName(); for (int n = 2; QFile::exists(f); ++n) f = d + '/' + i.completeBaseName() + ' ' + QString::number(n) + (i.suffix().isEmpty() ? QString() : '.' + i.suffix()); return QFile::copy(path, f); }
void Mail::source(double id) { const QString f = file(id, {}, "mensaje.eml"); if (!f.isEmpty()) emit fileReady(id, {}, f, true); }
void Mail::unsubscribe(double id) {
    const MailItem m = m_s->item(qint64(id)); QString web, mail; for (const QString &x : MailStore::ids(m.unsubscribe.toUtf8())) { if (x.startsWith("https:", Qt::CaseInsensitive) && web.isEmpty()) web = x; else if (x.startsWith("mailto:", Qt::CaseInsensitive) && mail.isEmpty()) mail = x; }
    if (!web.isEmpty() && (m.flags & MailStore::OneClick)) { auto *n = new QNetworkAccessManager(this); QNetworkRequest q{QUrl(web)}; q.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded"); q.setTransferTimeout(20000); QNetworkReply *r = n->post(q, "List-Unsubscribe=One-Click"); connect(r, &QNetworkReply::finished, this, [this, n, r] { const int s = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(); emit unsubscribed(s >= 200 && s < 400); n->deleteLater(); }); return; }      // RFC 8058: con un clic
    if (!mail.isEmpty()) { const QUrl u(mail); const QUrlQuery q(u); send({{"account", m.account}, {"to", QVariantList{QVariantMap{{"m", u.path()}}}}, {"subject", q.hasQueryItem("subject") ? q.queryItemValue("subject", QUrl::FullyDecoded) : QStringLiteral("unsubscribe")}, {"html", QString()}, {"delay", 0}}); emit unsubscribed(true); return; }
    if (!web.isEmpty()) QDesktopServices::openUrl(QUrl(web)); else emit unsubscribed(false);
}

// ---- Marcar y mover -------------------------------------------------------------------------------------------------------------------------------
QList<qint64> Mail::nums(const QVariantList &l) { QList<qint64> o; for (const QVariant &v : l) o << qint64(v.toDouble()); return o; }
static QVariantList asList(const QList<qint64> &l) { QVariantList o; for (const qint64 i : l) o << double(i); return o; }
QVariantList Mail::members(const QVariantList &keys) {
    QVariantList o; QSet<qint64> want; for (const QVariant &k : keys) want << qint64(k.toDouble()); const bool group = m_group && m_box != "borradores" && m_box != "salida" && m_box != "enviados" && !m_box.startsWith("c:"); const QList<qint64> b = m_everywhere && !m_query.isEmpty() ? boxIds("todo") : boxIds(m_box);
    for (const MailThread &t : m_list.rows()) { if (!want.contains(group ? t.thread : t.id)) continue; if (!group) { o << double(t.id); continue; } m_s->db.each("SELECT id, box FROM msg WHERE thread=? ORDER BY date", {t.thread}, [&](const Db::Row &r) { if (b.contains(r.n(1))) o << double(r.n(0)); }); } return o;
}
void Mail::remember(const QString &label, const QList<qint64> &ids) { Undo u; u.label = label; for (const MailItem &m : m_s->items(ids)) u.l << Was{m.id, m.box, m.flags, m.color}; m_undo << u; while (m_undo.size() > 30) m_undo.removeFirst(); emit undoChanged(); }
void Mail::changed(const QList<qint64> &ids, bool structure) { QSet<QString> who; for (const MailItem &m : m_s->items(ids)) who << m.account; for (const QString &a : std::as_const(who)) tell({{"c", "ops"}, {"a", a}}); boxes(); rows(false); if (!structure) m_list.touch(); emit conversationChanged(); }
static void perAccount(MailStore &s, const QList<qint64> &ids, const QString &kind, QVariantMap extra) { QHash<QString, QVariantList> by; for (const MailItem &m : s.items(ids)) by[m.account] << double(m.id); for (auto i = by.constBegin(); i != by.constEnd(); ++i) { extra["ids"] = i.value(); s.op(i.key(), kind, extra); } }
void Mail::setSeen(const QVariantList &l, bool on) {
    QList<qint64> ids; for (const MailItem &m : m_s->items(nums(l))) if (bool(m.flags & MailStore::Seen) != on) ids << m.id; if (ids.isEmpty()) return;
    m_s->db.whole([&] { for (const qint64 i : std::as_const(ids)) m_s->db.run(on ? "UPDATE msg SET flags=flags|1 WHERE id=?" : "UPDATE msg SET flags=flags&~1 WHERE id=?", {i}); perAccount(*m_s, ids, "flags", {{"mask", int(MailStore::Seen)}}); return true; }); changed(ids, false);
}
void Mail::flag(const QVariantList &l, int c) { const QList<qint64> ids = nums(l); if (ids.isEmpty()) return; remember(c < 0 ? tr("Quitar la marca") : tr("Marcar"), ids); m_s->db.whole([&] { for (const qint64 i : ids) if (c < 0) m_s->db.run("UPDATE msg SET flags=flags&~2, color=0 WHERE id=?", {i}); else m_s->db.run("UPDATE msg SET flags=flags|2, color=? WHERE id=?", {c, i}); perAccount(*m_s, ids, "flags", {{"mask", int(MailStore::Flagged)}, {"color", true}}); return true; }); changed(ids, false); }
void Mail::moveTo(const QString &label, const QList<qint64> &ids, const std::function<qint64(const MailItem &)> &where) {
    QList<QPair<qint64, qint64>> go; QList<qint64> moved; for (const MailItem &m : m_s->items(ids)) { const qint64 b = where(m); if (b && b != m.box) { go << QPair{m.id, b}; moved << m.id; } } if (go.isEmpty()) return; remember(label, moved);
    m_s->db.whole([&] { for (const auto &g : std::as_const(go)) m_s->db.run("UPDATE msg SET box=? WHERE id=?", {g.second, g.first}); perAccount(*m_s, moved, "move", {}); return true; }); changed(moved, true);
}
void Mail::archive(const QVariantList &l) { moveTo(tr("Archivar"), nums(l), [this](const MailItem &m) { return m_s->box(m.account, "archive").id; }); }
void Mail::junk(const QVariantList &l, bool yes) { const QList<qint64> ids = nums(l); m_s->db.whole([&] { for (const qint64 i : ids) m_s->db.run(yes ? "UPDATE msg SET flags=flags|64 WHERE id=?" : "UPDATE msg SET flags=flags&~64 WHERE id=?", {i}); perAccount(*m_s, ids, "flags", {{"mask", int(MailStore::Junk)}}); return true; }); moveTo(yes ? tr("Correo no deseado") : tr("Correo deseado"), ids, [&](const MailItem &m) { return m_s->box(m.account, yes ? "junk" : "inbox").id; }); }
void Mail::move(const QVariantList &l, double b) { const MailBox to = m_s->box(qint64(b)); moveTo(tr("Mover"), nums(l), [&](const MailItem &m) { return m.account == to.account ? to.id : 0; }); }
void Mail::trash(const QVariantList &l) {
    QList<qint64> away, gone; for (const MailItem &m : m_s->items(nums(l))) { const MailBox b = m_s->box(m.box), bin = m_s->box(m.account, "trash"); if (b.use == "trash" || b.use == "outbox" || !bin.id) gone << m.id; else away << m.id; } if (!away.isEmpty()) moveTo(tr("Eliminar"), away, [this](const MailItem &m) { return m_s->box(m.account, "trash").id; }); if (!gone.isEmpty()) erase(asList(gone));
}
void Mail::erase(const QVariantList &l) {
    const QList<qint64> ids = nums(l); QHash<QString, QHash<qint64, QVariantList>> by; for (const MailItem &m : m_s->items(ids)) { m_s->unqueue(m.id); if (m.sbox) by[m.account][m.sbox] << m.uid; }
    m_s->db.whole([&] { for (auto a = by.constBegin(); a != by.constEnd(); ++a) { QVariantList o; for (auto b = a->constBegin(); b != a->constEnd(); ++b) o << QVariant(QVariantList{double(b.key()), b.value()}); m_s->op(a.key(), "expunge", {{"l", o}}); } m_s->drop(ids); return true; });
    for (auto &u : m_undo) u.l.erase(std::remove_if(u.l.begin(), u.l.end(), [&](const Was &w) { return ids.contains(w.id); }), u.l.end()); m_undo.erase(std::remove_if(m_undo.begin(), m_undo.end(), [](const Undo &u) { return u.l.isEmpty(); }), m_undo.end()); emit undoChanged(); for (auto a = by.constBegin(); a != by.constEnd(); ++a) tell({{"c", "ops"}, {"a", a.key()}}); boxes(); rows(false); emit conversationChanged();
}
void Mail::emptyBox(const QString &use) { QList<qint64> ids; for (const qint64 b : boxIds(use)) m_s->db.each("SELECT id FROM msg WHERE box=?", {b}, [&](const Db::Row &r) { ids << r.n(0); }); if (!ids.isEmpty()) erase(asList(ids)); }
void Mail::seenAll(const QString &k) { QList<qint64> ids; for (const qint64 b : boxIds(k)) m_s->db.each("SELECT id FROM msg WHERE box=? AND (flags&1)=0", {b}, [&](const Db::Row &r) { ids << r.n(0); }); setSeen(asList(ids), true); }
void Mail::copy(const QString &t) { QGuiApplication::clipboard()->setText(t); }
void Mail::undo() {
    if (m_undo.isEmpty()) return; const Undo u = m_undo.takeLast(); QList<qint64> moved, flags; m_s->db.whole([&] { for (const Was &w : u.l) { const MailItem m = m_s->item(w.id); if (!m.id) continue; if (m.box != w.box) moved << w.id; if (m.flags != w.flags || m.color != w.color) flags << w.id; m_s->db.run("UPDATE msg SET box=?, flags=?, color=? WHERE id=?", {w.box, w.flags, w.color, w.id}); } if (!moved.isEmpty()) perAccount(*m_s, moved, "move", {}); if (!flags.isEmpty()) perAccount(*m_s, flags, "flags", {{"mask", int(MailStore::Flagged | MailStore::Seen | MailStore::Junk)}, {"color", true}}); return true; });
    emit undoChanged(); QList<qint64> all = moved + flags; if (!all.isEmpty()) changed(all, moved.size());
}
QVariantList Mail::targets(const QVariantList &l) { QStringList who; for (const MailItem &m : m_s->items(nums(l))) if (!who.contains(m.account)) who << m.account; if (who.size() != 1) return {}; for (const QVariant &a : std::as_const(m_accounts)) if (a.toMap().value("id") == who[0]) return a.toMap().value("boxes").toList(); return {}; }
void Mail::createBox(const QString &a, const QString &name) { const QString n = name.trimmed(); if (n.isEmpty()) return; QString pre; for (const MailBox &b : m_s->boxes(a)) if (b.path.startsWith("INBOX" + b.sep) && !b.sep.isEmpty() && b.path != "INBOX") pre = "INBOX" + b.sep; m_s->op(a, "mkbox", {{"path", pre + n}}); tell({{"c", "ops"}, {"a", a}}); }
void Mail::renameBox(double id, const QString &name) { const MailBox b = m_s->box(qint64(id)); const QString n = name.trimmed(); if (!b.id || n.isEmpty() || !b.use.isEmpty()) return; const QString to = b.sep.isEmpty() || !b.path.contains(b.sep) ? n : b.path.left(b.path.lastIndexOf(b.sep) + b.sep.size()) + n; m_s->op(b.account, "mvbox", {{"path", b.path}, {"to", to}}); m_s->db.run("UPDATE OR IGNORE box SET path=?, name=? WHERE id=?", {to, n, b.id}); tell({{"c", "ops"}, {"a", b.account}}); boxes(); emit boxChanged(); }
void Mail::removeBox(double id) { const MailBox b = m_s->box(qint64(id)); if (!b.id || !b.use.isEmpty()) return; m_s->op(b.account, "rmbox", {{"path", b.path}}); m_s->dropBox(b.id, true); if (m_box == "b:" + QString::number(b.id)) open("entrada"); tell({{"c", "ops"}, {"a", b.account}}); boxes(); }
void Mail::setVip(const QString &m, bool on) { const QString k = m.toLower(); if (k.isEmpty() || on == m_vips.contains(k)) return; if (on) m_vips << k; else m_vips.removeAll(k); savePrefs([&](QVariantMap &c) { c["vips"] = m_vips; }); emit vipsChanged(); boxes(); if (m_box == "vip") rows(false); m_list.touch(); }

// ---- Escribir ------------------------------------------------------------------------------------------------------------------------------------------
QVariantMap Mail::account(const QString &id) const { for (const QVariant &a : m_accounts) if (a.toMap().value("id") == id) return a.toMap(); return m_accounts.isEmpty() ? QVariantMap() : m_accounts.first().toMap(); }
static QString esc(const QString &s) { return s.toHtmlEscaped(); }
QVariantMap Mail::reply(double id, const QString &how) {
    const MailItem m = m_s->item(qint64(id)); if (!m.id) return {}; MailBody b; m_s->body(m.id, &b); const bool fw = how == "reenviar", edit = how == "editar", mineToo = m_mine.contains(m.mail.toLower()); QVariantMap o{{"account", m.account}}; const QString html = b.html.isEmpty() ? Mime::html(b.plain) : b.html;
    if (edit) { QVariantList files; for (const MimePart &p : std::as_const(b.files)) { const QString n = safeName(p.file, QString::fromLatin1(p.type)); files << QVariantMap{{"id", id}, {"s", p.section}, {"name", n}, {"size", double(p.encoding == "base64" ? p.size * 3 / 4 : p.size)}, {"kind", kindOf(QString::fromLatin1(p.type), n)}}; } o.insert({{"to", m.to}, {"cc", m.cc}, {"bcc", m.bcc}, {"subject", m.subject}, {"html", html}, {"files", files}, {"draft", id}, {"references", m.references}}); static const QRegularExpression cut("<div class=\"bc-cita\">", QRegularExpression::CaseInsensitiveOption); const auto x = cut.match(html); if (x.hasMatch()) { QString body = html.left(x.capturedStart()), q = html.mid(x.capturedEnd()); const qsizetype e = q.lastIndexOf("</div><!--/cita-->"); if (e >= 0) q = q.left(e); o["html"] = body; o["quote"] = q; o["quoteOf"] = id; } return o; }
    static const QRegularExpression re("^\\s*(re|rv|fw|fwd|rif|aw|sv|tr)\\s*(\\[\\d+\\])?\\s*:\\s*", QRegularExpression::CaseInsensitiveOption); QString subj = m.subject; if (fw) { static const QRegularExpression f("^\\s*(rv|fw|fwd)\\s*:\\s*", QRegularExpression::CaseInsensitiveOption); subj = tr("RV: ") + subj.remove(f); } else { while (re.match(subj).hasMatch()) subj.remove(re); subj = tr("Re: ") + subj; }
    if (!fw) {
        const QVariantList back = mineToo ? m.to : !m.reply.isEmpty() ? m.reply : QVariantList{QVariantMap{{"n", m.who == m.mail ? QString() : m.who}, {"m", m.mail}}}; QVariantList to = back, cc; if (how == "todos") { QStringList had; for (const QVariant &v : std::as_const(to)) had << v.toMap().value("m").toString().toLower(); for (const QVariant &v : m.to + m.cc) { const QString a = v.toMap().value("m").toString().toLower(); if (a.isEmpty() || had.contains(a) || m_mine.contains(a)) continue; had << a; if (mineToo) to << v; else cc << v; } }
        o["to"] = to; o["cc"] = cc; o["answers"] = id; const QString refs = (m.references + ' ' + m.mid).trimmed(); o["references"] = refs; o["parent"] = m.mid;
    } else { QVariantList files; for (const MimePart &p : std::as_const(b.files)) { const QString n = safeName(p.file, QString::fromLatin1(p.type)); files << QVariantMap{{"id", id}, {"s", p.section}, {"name", n}, {"size", double(p.encoding == "base64" ? p.size * 3 / 4 : p.size)}, {"kind", kindOf(QString::fromLatin1(p.type), n)}}; if (m_p) file(id, p.section, n); } o["files"] = files; o["forwards"] = id; o["to"] = QVariantList(); }
    const QLocale loc; const QDateTime t = QDateTime::fromSecsSinceEpoch(m.date); const auto names = [](const QVariantList &l) { QStringList s; for (const MailAddress &a : MailStore::people(l)) s << (a.name.isEmpty() ? esc(a.mail) : esc(a.name) + " &lt;" + esc(a.mail) + "&gt;"); return s.join(", "); };
    // La cita va tal cual llegó, dentro de su recuadro: ni se toca ni se estropea el diseño
    static const QRegularExpression inside("<body[^>]*>(.*)</body>", QRegularExpression::CaseInsensitiveOption | QRegularExpression::DotMatchesEverythingOption), styles("<style[^>]*>.*?</style>", QRegularExpression::CaseInsensitiveOption | QRegularExpression::DotMatchesEverythingOption); const auto in = inside.match(html); QString body = in.hasMatch() ? in.captured(1) : html; if (in.hasMatch()) { QString st; for (auto i = styles.globalMatch(html.left(in.capturedStart(1))); i.hasNext();) st += i.next().captured(); body = st + body; }
    if (fw) o["quote"] = "<div>" + tr("Inicio del mensaje reenviado:") + "</div><br><div><b>" + tr("De:") + "</b> " + names({QVariantMap{{"n", m.who == m.mail ? QString() : m.who}, {"m", m.mail}}}) + "</div><div><b>" + tr("Asunto:") + "</b> " + esc(m.subject) + "</div><div><b>" + tr("Fecha:") + "</b> " + esc(loc.toString(t, loc.dateTimeFormat(QLocale::LongFormat).remove(QRegularExpression("\\s*t+\\s*$")))) + "</div><div><b>" + tr("Para:") + "</b> " + names(m.to) + "</div>" + (m.cc.isEmpty() ? QString() : "<div><b>" + tr("Cc:") + "</b> " + names(m.cc) + "</div>") + "<br>" + body;
    else o["quote"] = "<div>" + tr("El %1, a las %2, %3 escribió:").arg(esc(loc.toString(t.date(), "d MMM yyyy")), bcHour(t.time()), names({QVariantMap{{"n", m.who == m.mail ? QString() : m.who}, {"m", m.mail}}})) + "</div><br><blockquote type=\"cite\">" + body + "</blockquote>";
    o["quoteOf"] = id; o["subject"] = subj; return o;
}
QVariantList Mail::parse(const QString &t) { QVariantList o; for (const MailAddress &a : Mime::addresses(QString(t).replace(';', ',').toUtf8())) if (valid(a.mail)) o << QVariantMap{{"n", a.name}, {"m", a.mail}}; return o; }
bool Mail::valid(const QString &m) { static const QRegularExpression re("^[^@\\s<>,;]+@[^@\\s<>,;.]+(\\.[^@\\s<>,;.]+)+$"); return re.match(m.trimmed()).hasMatch(); }
QVariantList Mail::suggest(const QString &t, const QVariantList &skip) {
    const QString q = t.trimmed().toLower(); QVariantList o; if (q.isEmpty() || !m_s) return o; QSet<QString> had; for (const QVariant &v : skip) had << v.toMap().value("m").toString().toLower(); const auto fold = [](const QString &s) { const QString d = s.normalized(QString::NormalizationForm_D); QString r; for (const QChar c : d) if (c.category() != QChar::Mark_NonSpacing) r += c.toLower(); return r; }; const QString fq = fold(q);
    const auto hit = [&](const QString &n, const QString &m) { const QString f = fold(n); return f.startsWith(fq) || f.contains(' ' + fq) || m.toLower().startsWith(fq); };
    // Primero los contactos; después, la gente con la que ya te has escrito
    for (const QVariant &v : JsonStore(JsonStore::dir() + "/contactos.json").list()) { const QVariantMap c = v.toMap(); const QString n = c.value("name").toString(); for (const QVariant &e : c.value("emails").toList()) { const QString m = e.toMap().value("v").toString(); if (o.size() >= 8 || had.contains(m.toLower()) || !hit(n, m)) continue; had << m.toLower(); o << QVariantMap{{"n", n}, {"m", m}, {"contact", true}}; } }
    m_s->db.each("SELECT who, mail, count(*) c, max(date) FROM msg WHERE (mail LIKE ? OR who LIKE ? OR who LIKE ?) AND (flags&192)=0 GROUP BY lower(mail) ORDER BY c DESC LIMIT 40", {q + '%', q + '%', "% " + q + '%'}, [&](const Db::Row &r) { const QString m = r.s(1); static const QRegularExpression robot("no-?reply|donotreply|mailer-daemon|notifications?@", QRegularExpression::CaseInsensitiveOption); if (o.size() >= 8 || m.isEmpty() || had.contains(m.toLower()) || m_mine.contains(m.toLower()) || robot.match(m).hasMatch()) return; had << m.toLower(); o << QVariantMap{{"n", r.s(0) == m ? QString() : r.s(0)}, {"m", m}}; });
    m_s->db.each("SELECT too, cc FROM msg WHERE box IN (SELECT id FROM box WHERE use='sent') AND (too LIKE ? OR cc LIKE ?) ORDER BY date DESC LIMIT 60", {'%' + q + '%', '%' + q + '%'}, [&](const Db::Row &r) { for (int k = 0; k < 2; ++k) for (const QJsonValue &v : QJsonDocument::fromJson(r.b(k)).array()) { const QString m = v["m"].toString(), n = v["n"].toString(); if (o.size() >= 8 || m.isEmpty() || had.contains(m.toLower()) || !hit(n, m)) continue; had << m.toLower(); o << QVariantMap{{"n", n}, {"m", m}}; } }); return o;
}
// Lo escrito en el editor (QTextDocument) → HTML corto y limpio, como el que manda Mail
QString Mail::rich(QQuickTextDocument *qd) const {
    if (!qd) return {}; const QTextDocument *d = qd->textDocument(); const QFont base = d->defaultFont(); QString o; QList<QTextList *> open; const auto close = [&](int n) { while (open.size() > n) o += open.takeLast()->format().style() <= QTextListFormat::ListDecimal ? "</ol>" : "</ul>"; };
    for (QTextBlock b = d->begin(); b.isValid(); b = b.next()) {
        QTextList *l = b.textList(); if (!l) close(0); else { const qsizetype at = open.indexOf(l); if (at >= 0) close(int(at) + 1); else { while (!open.isEmpty() && open.last()->format().indent() >= l->format().indent()) close(int(open.size()) - 1); o += l->format().style() <= QTextListFormat::ListDecimal ? "<ol>" : "<ul>"; open << l; } }
        QString line; for (auto it = b.begin(); !it.atEnd(); ++it) {
            const QTextFragment f = it.fragment(); const QTextCharFormat c = f.charFormat(); if (c.isImageFormat()) { const auto i = c.toImageFormat(); line += "<img src=\"" + esc(i.name()) + "\"" + (i.width() > 0 ? QStringLiteral(" width=\"%1\"").arg(int(i.width())) : QString()) + '>'; continue; }
            QString t = esc(f.text()); t.replace(QChar(0x2028), "<br>").replace("  ", " &nbsp;"); QString css; const QFont x = c.font(); const int px = c.hasProperty(QTextFormat::FontPixelSize) ? c.intProperty(QTextFormat::FontPixelSize) : c.hasProperty(QTextFormat::FontPointSize) ? int(std::lround(c.fontPointSize() * 96 / 72)) : 0; if (px && px != base.pixelSize()) css += QStringLiteral("font-size:%1px;").arg(px); if (c.foreground().style() != Qt::NoBrush && !c.isAnchor()) { const QColor q = c.foreground().color(); if (q.alpha() == 255 && q != QColor(Qt::black) && q != QColor(Qt::white) && c.hasProperty(QTextFormat::ForegroundBrush)) css += "color:" + q.name() + ';'; } if (c.background().style() != Qt::NoBrush) css += "background-color:" + c.background().color().name() + ';'; const QStringList fam = c.fontFamilies().toStringList(); if (!fam.isEmpty() && fam[0] != base.family()) css += "font-family:'" + fam[0] + "';";
            if (!css.isEmpty()) t = "<span style=\"" + esc(css) + "\">" + t + "</span>"; if (x.weight() >= QFont::DemiBold) t = "<b>" + t + "</b>"; if (x.italic()) t = "<i>" + t + "</i>"; if (x.underline() && !c.isAnchor()) t = "<u>" + t + "</u>"; if (x.strikeOut()) t = "<s>" + t + "</s>"; if (c.isAnchor()) t = "<a href=\"" + esc(c.anchorHref()) + "\">" + t + "</a>"; line += t; }
        const Qt::Alignment al = b.blockFormat().alignment(); const QString st = al & Qt::AlignHCenter ? " style=\"text-align:center\"" : al & Qt::AlignRight ? " style=\"text-align:right\"" : ""; if (line.isEmpty()) line = "<br>"; o += l ? "<li" + st + '>' + line + "</li>" : b.blockFormat().indent() > 0 ? "<div style=\"margin-left:" + QString::number(b.blockFormat().indent() * 40) + "px\">" + line + "</div>" : "<div" + st + '>' + line + "</div>";
    }
    close(0); static const QRegularExpression tail("(<div><br></div>)+$"); return o.remove(tail);
}
void Mail::choose(const QString &token, bool images) {
    QJsonObject r{{"mode", "open"}, {"title", images ? tr("Elige una imagen") : tr("Elige los archivos")}, {"multiple", true}, {"folder", QStandardPaths::writableLocation(images ? QStandardPaths::PicturesLocation : QStandardPaths::DocumentsLocation)}}; if (images) r["filters"] = QJsonArray{QJsonObject{{"name", tr("Imágenes")}, {"globs", QJsonArray{"*.png", "*.jpg", "*.jpeg", "*.webp", "*.gif", "*.svg"}}}};
    auto *p = new QProcess(this); connect(p, &QProcess::finished, this, [this, p, token](int code, QProcess::ExitStatus) { QStringList l; for (const QString &x : QString::fromUtf8(p->readAllStandardOutput()).split('\n')) if (x.startsWith("file://")) l << QUrl(x.trimmed()).toLocalFile(); p->deleteLater(); if (code == 0 && !l.isEmpty()) emit chosen(token, l); });
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(r).toJson(QJsonDocument::Compact))});
}
QStringList Mail::clipboardFiles() { QStringList o; const QMimeData *m = QGuiApplication::clipboard()->mimeData(); if (m) for (const QUrl &u : m->urls()) if (u.isLocalFile()) o << u.toLocalFile(); return o; }
QString Mail::clipboardText() { return QGuiApplication::clipboard()->text(); }
QVariantMap Mail::fileInfo(const QString &p) const { const QString f = p.startsWith("file:") ? QUrl(p).toLocalFile() : p; const QFileInfo i(f); if (!i.isFile() || !i.isReadable()) return {}; static const QMimeDatabase db; const QString t = db.mimeTypeForFile(i).name(); return {{"path", i.absoluteFilePath()}, {"name", i.fileName()}, {"size", double(i.size())}, {"type", t}, {"kind", kindOf(t, i.fileName())}}; }
QByteArray Mail::build(const QVariantMap &m, MailOut *out, bool draft) {
    const QVariantMap a = account(m.value("account").toString()); MailDraft d; d.from = {a.value("sender").toString(), a.value("address").toString()}; d.to = MailStore::people(m.value("to").toList()); d.cc = MailStore::people(m.value("cc").toList()); d.bcc = MailStore::people(m.value("bcc").toList()); d.subject = m.value("subject").toString().simplified(); d.date = QDateTime::currentDateTime(); d.id = Mime::newId(d.from.mail);
    const QString parent = m.value("parent").toString(); QStringList refs = m.value("references").toString().split(' ', Qt::SkipEmptyParts); if (refs.size() > 20) refs = refs.mid(0, 1) + refs.mid(refs.size() - 19); QByteArray r; for (const QString &x : std::as_const(refs)) r += (r.isEmpty() ? "<" : " <") + x.toUtf8() + '>'; d.references = r; if (!parent.isEmpty()) d.inReplyTo = '<' + parent.toUtf8() + '>'; else if (!refs.isEmpty() && draft) d.inReplyTo = '<' + refs.last().toUtf8() + '>';
    QString body = m.value("html").toString(); const QString quote = m.value("quote").toString(); static const QMimeDatabase db; const auto attach = [&](const QString &path, const QString &name, const QByteArray &cid) { QFile f(path); if (!f.open(QIODevice::ReadOnly)) return false; d.files << MailDraft::File{name.isEmpty() ? QFileInfo(path).fileName() : name, db.mimeTypeForFile(path).name().toLatin1(), f.readAll(), cid}; return true; };
    // Imágenes puestas entre el texto: viajan dentro del mensaje
    static const QRegularExpression src("src=\"(file:[^\"]+)\""); int n = 0; for (auto i = src.globalMatch(QString(body)); i.hasNext();) { const QString u = i.next().captured(1); const QByteArray cid = QByteArray::number(++n) + '.' + d.id.mid(1, d.id.size() - 2); if (body.contains(u) && attach(QUrl(u).toLocalFile(), {}, cid)) body.replace("src=\"" + u + '"', "src=\"cid:" + QString::fromLatin1(cid) + '"'); }
    QString html = body; if (!quote.isEmpty()) { html += "<br><div class=\"bc-cita\">" + quote + "</div><!--/cita-->"; static const QRegularExpression cid("cid:([^\"')>\\s]+)", QRegularExpression::CaseInsensitiveOption); QSet<QString> had; for (auto i = cid.globalMatch(quote); i.hasNext();) { const QString c = QUrl::fromPercentEncoding(i.next().captured(1).toUtf8()); if (had.contains(c)) continue; had << c; QByteArray type; MailStore s; const QByteArray data = s.inlineData(qint64(m.value("quoteOf").toDouble()), c.toUtf8(), &type); if (!data.isEmpty()) d.files << MailDraft::File{"imagen-" + QString::number(had.size()), type, data, c.toUtf8()}; } }
    for (const QVariant &v : m.value("files").toList()) { const QVariantMap f = v.toMap(); attach(f.value("path").toString(), f.value("name").toString(), {}); }
    static const QRegularExpression tag("<(b|i|u|s|a|ul|ol|span|img|blockquote|div style)\\b"); if (!quote.isEmpty() || body.contains(tag)) d.html = "<html><head><meta charset=\"utf-8\"></head><body>" + html + "</body></html>"; d.plain = Mime::plain(html);      // sin formato, va solo el texto
    if (out) { out->account = a.value("id").toString(); out->sender = d.from.mail; for (const MailAddress &x : d.to + d.cc + d.bcc) if (!out->to.contains(x.mail)) out->to << x.mail; out->answers = qint64(m.value("answers").toDouble()); out->forwards = qint64(m.value("forwards").toDouble()); out->draft = qint64(m.value("draft").toDouble()); }
    return Mime::build(d, draft);
}
void Mail::send(const QVariantMap &m) {
    const QPointer<Mail> me(this); QThreadPool::globalInstance()->start([this, me, m] {            // con adjuntos grandes tarda: fuera del hilo de la ventana
        MailOut o; const QByteArray raw = build(m, &o, false); if (!me) return; QMetaObject::invokeMethod(this, [this, raw, o, m]() mutable {
            o.at = m.contains("at") ? qint64(m.value("at").toDouble()) : QDateTime::currentMSecsSinceEpoch() + m.value("delay", 10000).toInt(); o.msg = m_s->putLocal(o.account, "outbox", raw, MailStore::Seen); if (!o.msg) { emit sent(false, "disco", {}); return; } if (o.draft) dropDraft(double(o.draft)); m_s->queue(o); QVariantMap back = m; m_outgoing = {{"id", double(o.msg)}, {"subject", m.value("subject")}, {"state", "espera"}, {"until", double(o.at)}, {"later", m.contains("at")}, {"data", back}}; emit outgoingChanged(); m_tick.start(); start(); tell({{"c", "send"}}); boxes(); if (m_box == "salida") rows(false); }, Qt::QueuedConnection); });
}
void Mail::outbox() { if (!m_s) return; if (m_outgoing.value("state") == "espera" && !m_outgoing.value("later").toBool()) { if (QDateTime::currentMSecsSinceEpoch() > m_outgoing.value("until").toDouble() - 300) { m_outgoing["state"] = "saliendo"; m_tick.stop(); emit outgoingChanged(); } } else m_tick.stop(); }
QVariantMap Mail::undoSend() { if (m_outgoing.value("state") != "espera") return {}; const qint64 id = qint64(m_outgoing.value("id").toDouble()); m_s->unqueue(id); m_s->drop({id}); QVariantMap d = m_outgoing.value("data").toMap(); d.remove("draft"); m_outgoing.clear(); m_tick.stop(); emit outgoingChanged(); boxes(); rows(false); return d; }
void Mail::retry(double id) { m_s->db.run("UPDATE out SET at=0, tries=0, error='' WHERE msg=?", {qint64(id)}); tell({{"c", "send"}}); emit conversationChanged(); }
void Mail::saveDraft(const QVariantMap &m) {
    const QPointer<Mail> me(this); QThreadPool::globalInstance()->start([this, me, m] { MailOut o; const QByteArray raw = build(m, &o, true); if (!me) return; QMetaObject::invokeMethod(this, [this, raw, o, m] { const qint64 id = m_s->putLocal(o.account, "drafts", raw, MailStore::Seen | MailStore::Draft); if (!id) { emit draftSaved(0, m.value("token").toString()); return; } if (o.draft) dropDraft(double(o.draft)); m_s->op(o.account, "append", {{"ids", QVariantList{double(id)}}}); tell({{"c", "ops"}, {"a", o.account}}); emit draftSaved(double(id), m.value("token").toString()); boxes(); if (m_box == "borradores" || m_box.startsWith("b:")) rows(false); }, Qt::QueuedConnection); });
}
void Mail::dropDraft(double id) { const MailItem m = m_s->item(qint64(id)); if (m.id && m_s->box(m.box).use == "drafts") erase({id}); }
void Mail::saveAccount(const QString &id, const QVariantMap &c) { m_acc->edit([&](QVariantList &l) { for (QVariant &v : l) { QVariantMap m = v.toMap(); if (m.value("id") != id) continue; for (auto i = c.constBegin(); i != c.constEnd(); ++i) m[i.key()] = i.value(); v = m; return true; } return false; }); boxes(); }
