#include "calsync.h"
#include "ical.h"
#include "keychain.h"
#include <QCryptographicHash>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSet>
#include <QSaveFile>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>
#include <QUrlQuery>
#include <algorithm>

static const QString kDay = QStringLiteral("yyyy-MM-dd");
static int rowOf(const QVariantList &l, const QString &id) { for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("id").toString() == id) return i; return -1; }
static void patch(JsonStore *s, const QString &id, const std::function<void(QVariantMap &)> &f) { s->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; QVariantMap m = l[i].toMap(); const QVariantMap was = m; f(m); l[i] = m; return m != was; }); }

// ---- Contraseñas --------------------------------------------------------------------------------------------------
static QJsonObject testKeys(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(x.readAll()).object() : QJsonObject(); }
QString CalSync::secret(const QString &id, QString *error) {
    if (const QString f = qEnvironmentVariable("BC_CLAVES"); !f.isEmpty()) return testKeys(f).value(id).toString();
    return Keychain::read(Keychain::account(id), error);
}
bool CalSync::saveSecret(const QString &id, const QString &label, const QString &v, QString *error) {
    if (const QString f = qEnvironmentVariable("BC_CLAVES"); !f.isEmpty()) { QJsonObject o = testKeys(f); o[id] = v; QFile x(f); return x.open(QIODevice::WriteOnly) && x.write(QJsonDocument(o).toJson()) > 0; }
    return Keychain::write(label, Keychain::account(id), v, error);
}
bool CalSync::dropSecret(const QString &id) {
    if (const QString f = qEnvironmentVariable("BC_CLAVES"); !f.isEmpty()) { QJsonObject o = testKeys(f); o.remove(id); QFile x(f); return x.open(QIODevice::WriteOnly) && x.write(QJsonDocument(o).toJson()) > 0; }
    return Keychain::remove(Keychain::account(id));
}

CalSync::CalSync(const QString &dir) : m_dir(dir.isEmpty() ? JsonStore::dir() : dir), m_ag(nullptr, m_dir), m_re(nullptr, m_dir + "/recordatorios.json"), m_acc(m_dir + "/cuentas.json"), m_state(m_dir + "/cuentas-estado.json") {}
CalSync::Kind CalSync::kind(bool todo) {
    return todo ? Kind{"VTODO", "list", m_re.store(), m_re.listStore(), Reminders::fields()} : Kind{"VEVENT", "cal", m_ag.store(), m_ag.calStore(), Agenda::fields()};
}
void CalSync::state(const QString &id, const QString &error) {
    m_state.edit([&](QVariantList &l) {
        const int i = rowOf(l, id); QVariantMap m = i < 0 ? QVariantMap{{"id", id}} : l[i].toMap();
        m["error"] = error; m["tried"] = QDateTime::currentDateTimeUtc().toString(Qt::ISODate); if (error.isEmpty()) m["last"] = m.value("tried");
        if (i < 0) l << m; else l[i] = m;
        return true;
    });
}
static QString why(const DavClient::Reply &r) {
    if (!r.error.isEmpty()) return r.error;
    if (r.status == 401) return "clave";
    if (r.status == 403) return "permiso";
    if (r.status == 404 || r.status == 405 || r.status == 410) return "sin-calendarios";
    return r.ok() ? QString() : "servidor " + QString::number(r.status);
}

// ---- Acceso -------------------------------------------------------------------------------------------------------
QVariantMap CalSync::googleClient() {
    for (const QString &f : {qEnvironmentVariable("BC_GOOGLE"), QStringLiteral("/etc/bc/google.json"), QStringLiteral("/usr/share/bc/google.json")}) {
        QFile x(f); if (f.isEmpty() || !x.open(QIODevice::ReadOnly)) continue;
        const QVariantMap o = QJsonDocument::fromJson(x.readAll()).object().toVariantMap(); if (!o.value("id").toString().isEmpty()) return o;
    }
    return {};
}
static QVariantMap form(DavClient &d, const QUrl &u, const QList<QPair<QString, QString>> &f, int *status = nullptr) {
    QUrlQuery q; for (const auto &x : f) q.addQueryItem(x.first, QString::fromUtf8(QUrl::toPercentEncoding(x.second)));
    d.user.clear(); d.password.clear(); d.bearer.clear();
    const DavClient::Reply r = d.send("POST", u, q.toString(QUrl::FullyEncoded).toUtf8(), {{"Content-Type", "application/x-www-form-urlencoded"}, {"Accept", "application/json"}});
    if (status) *status = r.status;
    return QJsonDocument::fromJson(r.body).object().toVariantMap();
}
QString CalSync::login(const QVariantMap &acc) {
    QString e; const QString s = secret(acc.value("id").toString(), &e); if (s.isEmpty()) return e.isEmpty() ? QStringLiteral("clave") : e;
    if (acc.value("oauth").toBool()) {
        const QVariantMap c = googleClient(); int st = 0;
        const QVariantMap r = form(m_dav, c.value("token", "https://oauth2.googleapis.com/token").toUrl(), {{"client_id", c.value("id").toString()}, {"client_secret", c.value("secret").toString()}, {"refresh_token", s}, {"grant_type", "refresh_token"}}, &st);
        m_dav.bearer = r.value("access_token").toString();
        return m_dav.bearer.isEmpty() ? (st == 0 ? QStringLiteral("sin-conexion") : QStringLiteral("clave")) : QString();
    }
    m_dav.bearer.clear(); m_dav.user = acc.value("user").toString(); m_dav.password = s;
    return {};
}
QVariantMap CalSync::discover(const QVariantMap &acc, const QString &secretText) {
    const QString type = acc.value("type").toString(), user = acc.value("user").toString().trimmed(); QString server = acc.value("server").toString().trimmed();
    if (!acc.value("oauth").toBool()) { m_dav.user = user; m_dav.password = secretText; m_dav.bearer.clear(); }
    const QString mail = QString::fromUtf8(QUrl::toPercentEncoding(user, "@"));
    if (type == "icloud") server = "https://caldav.icloud.com/";
    else if (type == "google") server = acc.value("oauth").toBool() ? "https://apidata.googleusercontent.com/caldav/v2/" + mail + "/user" : "https://www.google.com/calendar/dav/" + mail + "/user";
    if (const QString t = qEnvironmentVariable("BC_CALDAV_PRUEBA"); !t.isEmpty() && (type == "icloud" || type == "google")) server = t;
    if (server.isEmpty()) return {{"ok", false}, {"error", "sin-servidor"}};
    if (!server.contains("://")) server.prepend("https://");
    QUrl u(server); if (!u.isValid() || u.host().isEmpty()) return {{"ok", false}, {"error", "sin-servidor"}};
    if (u.path().isEmpty()) u.setPath("/");
    // Se prueba lo escrito y, si no es ahí, los sitios de costumbre (RFC 6764 y Nextcloud)
    QList<QUrl> tries{u}; if (type == "nextcloud") { QUrl n = u; QString p = u.path(); while (p.endsWith('/')) p.chop(1); n.setPath(p.contains("/remote.php") ? p + '/' : p + "/remote.php/dav/"); tries = {n, u}; }
    if (type != "google" && type != "icloud") { QUrl w = u; w.setPath("/.well-known/caldav"); tries << w; w.setPath("/"); if (!tries.contains(w)) tries << w; }
    QString error = "sin-calendarios"; bool authFail = false;
    for (const QUrl &t : std::as_const(tries)) {
        DavClient::Reply r; const QList<DavItem> l = m_dav.propfind(t, "<d:current-user-principal/><d:principal-URL/><d:resourcetype/><c:calendar-home-set/><d:displayname/>", 0, &r);
        if (l.isEmpty()) { const QString w = why(r); if (w == "clave") authFail = true; else if (!w.isEmpty()) error = w; if (r.status == 0) break; continue; }
        const QUrl base = r.url; QString home = l.first().hrefs.value("calendar-home-set").value(0), name = l.first().text.value("displayname").trimmed(); QUrl from = base;
        if (home.isEmpty()) {
            QString pr = l.first().hrefs.value("current-user-principal").value(0); if (pr.isEmpty()) pr = l.first().hrefs.value("principal-URL").value(0);
            if (!pr.isEmpty()) {
                from = base.resolved(QUrl(pr)); DavClient::Reply r2; const QList<DavItem> p = m_dav.propfind(from, "<c:calendar-home-set/><d:displayname/>", 0, &r2);
                if (!p.isEmpty()) { home = p.first().hrefs.value("calendar-home-set").value(0); if (const QString n = p.first().text.value("displayname").trimmed(); !n.isEmpty()) name = n; from = r2.url; } else if (why(r2) == "clave") authFail = true;
            }
        }
        // La dirección de un calendario suelto también vale: su «casa» es la carpeta que lo contiene
        if (home.isEmpty() && l.first().kids.value("resourcetype").contains("calendar")) { QString p = base.path(); while (p.endsWith('/')) p.chop(1); home = p.left(p.lastIndexOf('/') + 1); from = base; }
        if (home.isEmpty()) continue;
        return {{"ok", true}, {"home", from.resolved(QUrl(home)).toString()}, {"server", server}, {"name", name}};
    }
    return {{"ok", false}, {"error", authFail ? QStringLiteral("clave") : error}};
}
QVariantMap CalSync::addAccount(const QVariantMap &in, const QString &secretText) {
    QVariantMap a = in; const QString type = a.value("type").toString();
    if (type == "ics") {
        QString u = a.value("server").toString().trimmed(); u.replace(QRegularExpression("^webcals?://"), "https://"); if (!u.contains("://")) u.prepend("https://");
        m_dav.user.clear(); m_dav.bearer.clear(); const DavClient::Reply r = m_dav.send("GET", QUrl(u)); bool ok = false; const IcalComp c = IcalComp::parse(r.body, &ok);
        if (!r.ok() || !ok || c.name != "VCALENDAR") return {{"ok", false}, {"error", r.error.isEmpty() ? (r.status == 401 || r.status == 403 ? "permiso" : "no-es-calendario") : r.error}};
        a["server"] = u; if (a.value("name").toString().isEmpty()) a["name"] = c.text("X-WR-CALNAME").isEmpty() ? QUrl(u).host() : c.text("X-WR-CALNAME");
    } else {
        for (const QVariant &v : m_acc.list()) { const QVariantMap o = v.toMap(); if (o.value("type") == type && o.value("user").toString().compare(a.value("user").toString().trimmed(), Qt::CaseInsensitive) == 0 && (type == "icloud" || type == "google" || o.value("server") == a.value("server"))) return {{"ok", false}, {"error", "repetida"}}; }
        const QVariantMap d = discover(a, secretText); if (!d.value("ok").toBool()) return d;
        a["home"] = d.value("home"); a["server"] = d.value("server"); a["user"] = a.value("user").toString().trimmed();
        if (a.value("name").toString().isEmpty()) a["name"] = type == "icloud" ? "iCloud" : type == "google" ? "Google" : type == "nextcloud" ? "Nextcloud" : QUrl(d.value("server").toString()).host();
        a["person"] = d.value("name");
    }
    const QString id = JsonStore::newId(); a["id"] = id; a["calendars"] = a.value("calendars", true); a["reminders"] = a.value("reminders", type != "icloud" && type != "google" && type != "ics"); a.remove("password");
    if (type != "ics") { QString e; if (!saveSecret(id, "BC OS: " + a.value("name").toString() + " (" + a.value("user").toString() + ")", secretText, &e)) return {{"ok", false}, {"error", e.isEmpty() ? QStringLiteral("sin-llavero") : e}}; }
    if (!m_acc.edit([&](QVariantList &l) { l << a; return true; })) return {{"ok", false}, {"error", "disco"}};
    return {{"ok", true}, {"id", id}, {"name", a.value("name")}};
}
QString CalSync::changeSecret(const QString &id, const QString &s) {
    const int i = rowOf(m_acc.list(), id); if (i < 0) return "sin-cuenta"; const QVariantMap a = m_acc.list()[i].toMap();
    const QVariantMap d = discover(a, s); if (!d.value("ok").toBool()) return d.value("error").toString();
    QString e; if (!saveSecret(id, "BC OS: " + a.value("name").toString() + " (" + a.value("user").toString() + ")", s, &e)) return e.isEmpty() ? QStringLiteral("sin-llavero") : e;
    return {};
}
static void forget(const QString &dir, JsonStore *items, JsonStore *cols, const QString &ref, const std::function<bool(const QVariantMap &)> &which) {
    QStringList gone; cols->edit([&](QVariantList &l) { for (int i = l.size() - 1; i >= 0; --i) if (which(l[i].toMap())) { gone << l[i].toMap().value("id").toString(); l.removeAt(i); } return !gone.isEmpty(); });
    if (gone.isEmpty()) return;
    items->edit([&](QVariantList &l) { const int n = l.size(); l.erase(std::remove_if(l.begin(), l.end(), [&](const QVariant &v) { return gone.contains(v.toMap().value(ref).toString()); }), l.end()); return l.size() != n; });
    for (const QString &g : std::as_const(gone)) QDir(dir + "/calendarios/" + g).removeRecursively();
}
bool CalSync::removeAccount(const QString &id) {
    if (rowOf(m_acc.list(), id) < 0) return false;
    dropSecret(id);
    for (bool todo : {false, true}) { const Kind k = kind(todo); forget(m_dir, k.items, k.cols, k.ref, [&](const QVariantMap &m) { return m.value("account").toString() == id; }); }
    m_state.edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; });
    return m_acc.edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; });
}

// ---- Calendarios y listas -------------------------------------------------------------------------------------------
bool CalSync::collections(const QVariantMap &acc, QVariantList &cal, QVariantList &todo) {
    DavClient::Reply r; const QUrl home(acc.value("home").toString());
    const QList<DavItem> l = m_dav.propfind(home, "<d:resourcetype/><d:displayname/><a:calendar-color/><a:calendar-order/><c:supported-calendar-component-set/><d:current-user-privilege-set/><cs:getctag/><d:sync-token/>", 1, &r);
    if (!r.ok()) { m_err = why(r); return false; }
    int n = 0; static const QStringList colors{"#1D85FF", "#63DA38", "#FF9F0A", "#BF5AF2", "#FF453A", "#64D2FF", "#A2845E"};
    for (const DavItem &i : l) {
        const QStringList t = i.kids.value("resourcetype"); if (!t.contains("calendar") || t.contains("schedule-inbox") || t.contains("schedule-outbox") || t.contains("deleted-calendar") || t.contains("trash-bin")) continue;
        QString color = i.text.value("calendar-color").trimmed().left(7), name = i.text.value("displayname").trimmed();
        static const QRegularExpression hex("^#[0-9A-Fa-f]{6}$"); if (!hex.match(color).hasMatch()) color = colors[n % colors.size()];
        if (name.isEmpty()) { QString p = i.href.path(); while (p.endsWith('/')) p.chop(1); name = p.section('/', -1); }
        const QStringList pr = i.kids.value("current-user-privilege-set"); const bool ro = !pr.isEmpty() && !pr.contains("all") && !pr.contains("write") && !pr.contains("write-content") && !pr.contains("bind");
        const QVariantMap m{{"url", i.href.toString()}, {"name", name}, {"color", color.toUpper()}, {"ro", ro}, {"tag", i.text.value("getctag").isEmpty() ? i.text.value("sync-token") : i.text.value("getctag")}, {"pos", i.text.value("calendar-order").toInt()}};
        if (i.comps.isEmpty() || i.comps.contains("VEVENT")) cal << m;
        if (i.comps.isEmpty() || i.comps.contains("VTODO")) todo << m;
        ++n;
    }
    const auto byPos = [](const QVariant &a, const QVariant &b) { return a.toMap().value("pos").toInt() < b.toMap().value("pos").toInt(); }; std::stable_sort(cal.begin(), cal.end(), byPos); std::stable_sort(todo.begin(), todo.end(), byPos);
    return true;
}
static QString same(const QString &u) { QString s = QUrl::fromPercentEncoding(u.toUtf8()); while (s.endsWith('/')) s.chop(1); return s; }
void CalSync::merge(const Kind &k, const QString &account, const QVariantList &remote) {
    QStringList urls; for (const QVariant &v : remote) urls << same(v.toMap().value("url").toString());
    forget(m_dir, k.items, k.cols, k.ref, [&](const QVariantMap &m) { return m.value("account").toString() == account && m.contains("url") && !urls.contains(same(m.value("url").toString())); });
    const QVariantList basis = k.comp == "VTODO" && k.cols->list().isEmpty() ? m_re.lists() : QVariantList();
    k.cols->edit([&](QVariantList &l) {
        if (l.isEmpty() && !basis.isEmpty()) l = basis;
        const QVariantList was = l;
        for (const QVariant &v : remote) {
            QVariantMap r = v.toMap(); const QString tag = r.take("tag").toString(); r.remove("pos"); int at = -1;
            for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("account").toString() == account && l[i].toMap().contains("url") && same(l[i].toMap().value("url").toString()) == same(r.value("url").toString())) at = i;
            QVariantMap m = at < 0 ? QVariantMap{{"id", JsonStore::newId()}, {"account", account}, {"on", true}} : l[at].toMap();
            const QStringList d = m.value("dirty").toStringList();     // lo cambiado aquí y aún sin subir se respeta
            for (auto i = r.cbegin(); i != r.cend(); ++i) if (!d.contains(i.key()) && !d.contains("*")) m[i.key()] = i.value();
            if (k.comp == "VTODO" && !m.contains("icon")) m["icon"] = "view-list-symbolic";
            m["seen"] = tag; if (at < 0) l << m; else l[at] = m;
        }
        return l != was;
    });
}
void CalSync::pushCollections(const Kind &k, const QVariantMap &acc) {
    const QString account = acc.value("id").toString();
    for (const QVariant &v : k.cols->list()) {
        const QVariantMap m = v.toMap(); if (m.value("account").toString() != account) continue;
        const QString id = m.value("id").toString(), url = m.value("url").toString();
        if (m.value("dead").toBool()) {
            const DavClient::Reply r = m_dav.send("DELETE", QUrl(url)); if (r.status == 0) continue;
            if (r.ok() || r.status == 404 || r.status == 410) forget(m_dir, k.items, k.cols, k.ref, [&](const QVariantMap &x) { return x.value("id").toString() == id; });
            else patch(k.cols, id, [](QVariantMap &x) { x.remove("dead"); });     // el servidor no deja: vuelve a verse
            continue;
        }
        if (!m.contains("dirty")) continue;
        const QByteArray props = "<d:displayname>" + DavClient::xml(m.value("name").toString()) + "</d:displayname><a:calendar-color>" + DavClient::xml(m.value("color").toString()) + "</a:calendar-color>";
        static const QByteArray ns = " xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\" xmlns:a=\"http://apple.com/ns/ical/\"";
        DavClient::Reply r; QString made;
        if (url.isEmpty()) {
            made = acc.value("home").toString(); if (!made.endsWith('/')) made += '/'; made += Ical::uid().toLower() + "/";
            r = m_dav.send("MKCALENDAR", QUrl(made), "<?xml version=\"1.0\" encoding=\"utf-8\"?><c:mkcalendar" + ns + "><d:set><d:prop>" + props + "<c:supported-calendar-component-set><c:comp name=\"" + k.comp.toUtf8() + "\"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>");
        } else r = m_dav.send("PROPPATCH", QUrl(url), "<?xml version=\"1.0\" encoding=\"utf-8\"?><d:propertyupdate" + ns + "><d:set><d:prop>" + props + "</d:prop></d:set></d:propertyupdate>");
        if (r.status == 0) continue;
        const int rev = m.value("rev").toInt();
        if (!r.ok() && url.isEmpty()) { m_err = "sin-crear"; patch(k.cols, id, [](QVariantMap &x) { for (const char *n : {"account", "dirty", "rev"}) x.remove(n); }); continue; }   // se queda como calendario de este equipo
        patch(k.cols, id, [&](QVariantMap &x) { if (!made.isEmpty()) x["url"] = made; if (x.value("rev").toInt() == rev) { x.remove("dirty"); x.remove("rev"); } });
    }
}

// ---- Eventos y recordatorios ------------------------------------------------------------------------------------------
QString CalSync::rawFile(const QString &col, const QString &href) const { return m_dir + "/calendarios/" + col + "/" + QString::fromLatin1(QCryptographicHash::hash(same(href).toUtf8(), QCryptographicHash::Sha1).toHex().left(24)) + ".ics"; }
static void saveRaw(const QString &f, const QByteArray &b) { QDir().mkpath(QFileInfo(f).absolutePath()); QSaveFile x(f); if (x.open(QIODevice::WriteOnly)) { x.setPermissions(QFile::ReadOwner | QFile::WriteOwner); x.write(b); x.commit(); } }
static QString etagOf(const DavClient::Reply &r) { return QString::fromUtf8(r.headers.value("etag")); }
// El recurso tal como está en el servidor: de la copia guardada si no ha cambiado («fresh» vacío) o pidiéndolo
IcalComp CalSync::raw(const QVariantMap &col, const QString &href, const QString &etag, QString *fresh) {
    if (!fresh) { QFile f(rawFile(col.value("id").toString(), href)); bool ok = false; if (!etag.isEmpty() && f.open(QIODevice::ReadOnly)) { const IcalComp c = IcalComp::parse(f.readAll(), &ok); if (ok) return c; } return {}; }
    const DavClient::Reply r = m_dav.send("GET", QUrl(href), {}, {{"Accept", "text/calendar"}}); bool ok = false; const IcalComp c = IcalComp::parse(r.body, &ok);
    *fresh = r.ok() && ok ? etagOf(r) : r.status == 404 || r.status == 410 ? QStringLiteral("404") : QString();
    return r.ok() && ok ? c : IcalComp();
}
void CalSync::push(const Kind &k, const QVariantMap &col) {
    const QString cid = col.value("id").toString(); QString base = col.value("url").toString(); if (!base.endsWith('/')) base += '/';
    const QVariantList now = k.items->list();
    for (const QVariant &v : now) {
        const QVariantMap m = v.toMap(); if (m.value(k.ref).toString() != cid) continue;
        const QString id = m.value("id").toString(), etag = m.value("etag").toString(); QString href = m.value("href").toString();
        const int rev = m.value("rev").toInt(); QStringList dirty = m.value("dirty").toStringList();
        if (m.value("dead").toBool()) {
            if (href.isEmpty()) { k.items->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; }); continue; }
            QList<QPair<QByteArray, QByteArray>> h; if (!etag.isEmpty()) h << qMakePair(QByteArray("If-Match"), etag.toUtf8());
            const DavClient::Reply r = m_dav.send("DELETE", QUrl(href), {}, h); if (r.status == 0) { m_err = r.error; return; }
            if (r.ok() || r.status == 404 || r.status == 410) { QFile::remove(rawFile(cid, href)); k.items->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; }); }
            else if (r.status == 412 || r.status == 403) patch(k.items, id, [](QVariantMap &x) { x.remove("dead"); x.remove("etag"); });   // lo cambió otro mientras tanto, o no se puede: vuelve como está allí
            continue;
        }
        if (dirty.isEmpty() || m.value("tries").toInt() > 6) continue;
        IcalComp doc; QString tag = etag; bool fresh = false;
        if (!href.isEmpty()) { doc = raw(col, href, etag, nullptr); if (doc.comps.isEmpty()) fresh = true; }
        DavClient::Reply r; int turns = 0; bool mixed = false;
        for (; turns < 4; ++turns) {
            if (fresh && !href.isEmpty()) {
                doc = raw(col, href, {}, &tag); fresh = false; mixed = true;
                if (tag == "404") { href.clear(); doc = IcalComp(); dirty = QStringList{"*"}; tag.clear(); }      // borrado allí y cambiado aquí: gana el cambio
                else if (doc.comps.isEmpty()) break;
            }
            const bool creating = href.isEmpty(); const QString to = creating ? base + QString::fromUtf8(QUrl::toPercentEncoding(turns ? Ical::uid() : m.value("uid").toString().isEmpty() ? Ical::uid() : m.value("uid").toString())) + ".ics" : href;
            IcalComp out = doc; if (k.comp == "VTODO") Ical::applyTodo(out, m, creating ? QStringList{"*"} : dirty); else Ical::applyEvent(out, m, creating ? QStringList{"*"} : dirty);
            const QByteArray body = out.toBytes(); QList<QPair<QByteArray, QByteArray>> h{{"Content-Type", "text/calendar; charset=utf-8"}};
            if (creating) h << qMakePair(QByteArray("If-None-Match"), QByteArray("*")); else if (!tag.isEmpty()) h << qMakePair(QByteArray("If-Match"), tag.toUtf8());
            r = m_dav.send("PUT", QUrl(to), body, h);
            if (r.status == 412) { if (!creating) fresh = true; continue; }      // cambió allí: se baja y se ponen encima los campos de aquí
            if (r.status == 404 && !creating) { href.clear(); doc = IcalComp(); continue; }
            if (r.ok()) {
                // Si se ha mezclado con lo que había allí, se vuelve a bajar para ver también lo suyo
                const QString e = etagOf(r); if (!e.isEmpty()) saveRaw(rawFile(cid, to), body);
                patch(k.items, id, [&](QVariantMap &x) { x["href"] = to; if (e.isEmpty() || mixed) x.remove("etag"); else x["etag"] = e; x.remove("tries"); if (x.value("rev").toInt() == rev) { x.remove("dirty"); x.remove("rev"); } });
            }
            break;
        }
        if (r.ok()) continue;
        if (r.status == 0) { m_err = r.error; return; }
        if (r.status == 401) { m_err = "clave"; return; }
        if (r.status == 403 || r.status == 405) { if (href.isEmpty()) k.items->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; }); else patch(k.items, id, [](QVariantMap &x) { for (const char *n : {"dirty", "rev", "etag"}) x.remove(n); }); m_err = "permiso"; }
        else { patch(k.items, id, [](QVariantMap &x) { x["tries"] = x.value("tries").toInt() + 1; }); m_err = "servidor " + QString::number(r.status); }
    }
}
bool CalSync::pull(const Kind &k, const QVariantMap &col) {
    const QString cid = col.value("id").toString(); const QUrl url(col.value("url").toString());
    // Dos años atrás y todo lo que venga; de los recordatorios, todos
    const QDate since = QDate::currentDate().addYears(-2); DavClient::Reply r;
    const QByteArray range = k.comp == "VEVENT" ? "<c:time-range start=\"" + since.toString("yyyyMMdd").toUtf8() + "T000000Z\"/>" : QByteArray();
    const QList<DavItem> l = m_dav.report(url, "<c:calendar-query><d:prop><d:getetag/></d:prop><c:filter><c:comp-filter name=\"VCALENDAR\"><c:comp-filter name=\"" + k.comp.toUtf8() + "\">" + range + "</c:comp-filter></c:comp-filter></c:filter></c:calendar-query>", 1, &r);
    if (!r.ok()) { m_err = why(r); return false; }
    QHash<QString, QString> there; QHash<QString, QUrl> urls;
    for (const DavItem &i : l) { if (i.status / 100 != 2 || same(i.href.toString()) == same(url.toString())) continue; const QString h = same(i.href.toString()); there[h] = i.text.value("getetag").trimmed(); urls[h] = i.href; }
    QHash<QString, QString> here; for (const QVariant &v : k.items->list()) { const QVariantMap m = v.toMap(); if (m.value(k.ref).toString() == cid && m.contains("href")) here[same(m.value("href").toString())] = m.value("etag").toString(); }
    QList<QUrl> want; for (auto i = there.cbegin(); i != there.cend(); ++i) if (!here.contains(i.key()) || here.value(i.key()).isEmpty() || here.value(i.key()) != i.value()) want << urls.value(i.key());
    QHash<QString, QVariantMap> got; bool whole = true;
    for (int from = 0; from < want.size(); from += 40) {
        QByteArray q = "<c:calendar-multiget><d:prop><d:getetag/><c:calendar-data/></d:prop>"; for (const QUrl &u : want.mid(from, 40)) q += "<d:href>" + DavClient::xml(u.path(QUrl::FullyEncoded)) + "</d:href>"; q += "</c:calendar-multiget>";
        DavClient::Reply rr; const QList<DavItem> items = m_dav.report(url, q, 1, &rr); if (!rr.ok()) { m_err = why(rr); whole = false; break; }
        for (const DavItem &i : items) {
            const QByteArray data = i.text.value("calendar-data").toUtf8(); if (i.status / 100 != 2 || data.trimmed().isEmpty()) continue;
            const IcalComp c = IcalComp::parse(data); const QVariantList e = k.comp == "VTODO" ? Ical::todos(c) : Ical::events(c);
            QVariantMap m = e.isEmpty() ? QVariantMap{{"off", true}} : e.first().toMap(); m["href"] = i.href.toString(); m["etag"] = i.text.value("getetag").trimmed(); got[same(i.href.toString())] = m;
            saveRaw(rawFile(cid, i.href.toString()), data);
        }
    }
    const QString old = since.toString(kDay); QStringList drop;
    k.items->edit([&](QVariantList &items) {
        const QVariantList was = items; QSet<QString> done;
        for (int i = items.size() - 1; i >= 0; --i) {
            QVariantMap m = items[i].toMap(); if (m.value(k.ref).toString() != cid || !m.contains("href")) continue;
            const QString h = same(m.value("href").toString());
            if (const auto g = got.constFind(h); g != got.cend()) {
                done.insert(h); if (m.contains("dirty") || m.value("dead").toBool()) continue;       // hay algo sin subir: se resuelve al subirlo
                QVariantMap n = *g; n["id"] = m.value("id"); n[k.ref] = cid; if (!n.contains("order") && m.contains("order")) n["order"] = m.value("order"); items[i] = n;
            } else if (!there.contains(h) && !m.contains("dirty")) {
                if (k.comp == "VEVENT" && m.value("date").toString() < old && !m.contains("rrule")) continue;    // anterior a lo que se pide: no es que lo hayan borrado
                drop << m.value("href").toString(); items.removeAt(i);
            }
        }
        for (auto i = got.cbegin(); i != got.cend(); ++i) if (!done.contains(i.key())) { QVariantMap n = i.value(); n["id"] = JsonStore::newId(); n[k.ref] = cid; items << n; }
        return items != was;
    });
    for (const QString &h : std::as_const(drop)) QFile::remove(rawFile(cid, h));
    return whole;
}
bool CalSync::items(const Kind &k, const QVariantMap &col) {
    bool mine = false; const QString cid = col.value("id").toString();
    if (!col.value("ro").toBool()) for (const QVariant &v : k.items->list()) { const QVariantMap m = v.toMap(); if (m.value(k.ref).toString() == cid && (m.contains("dirty") || m.value("dead").toBool())) { mine = true; break; } }
    if (mine) push(k, col);
    const QString seen = col.value("seen").toString(); if (!mine && !seen.isEmpty() && seen == col.value("tag").toString()) return true;    // nada nuevo allí ni aquí
    if (!pull(k, col)) return false;
    // Si se ha subido algo, la marca ya es otra: se deja que la próxima vuelta la mire
    patch(k.cols, cid, [&](QVariantMap &m) { if (mine) m.remove("tag"); else m["tag"] = seen; });
    return true;
}
bool CalSync::subscription(const QVariantMap &acc) {
    const QString id = acc.value("id").toString(); const Kind k = kind(false); QVariantMap col;
    for (const QVariant &v : k.cols->list()) if (v.toMap().value("account").toString() == id) col = v.toMap();
    m_dav.user.clear(); m_dav.bearer.clear(); QList<QPair<QByteArray, QByteArray>> h; if (const QString t = col.value("tag").toString(); !t.isEmpty()) h << qMakePair(QByteArray("If-None-Match"), t.toUtf8());
    const DavClient::Reply r = m_dav.send("GET", QUrl(acc.value("server").toString()), {}, h); if (r.status == 304) return true;
    if (!r.ok()) { m_err = why(r); return false; }
    bool ok = false; const IcalComp c = IcalComp::parse(r.body, &ok); if (!ok || c.name != "VCALENDAR") { m_err = "no-es-calendario"; return false; }
    if (col.isEmpty()) {
        const QString color = c.text("X-APPLE-CALENDAR-COLOR").left(7); col = {{"id", JsonStore::newId()}, {"account", id}, {"name", acc.value("name")}, {"color", color.size() == 7 ? color : QStringLiteral("#BF5AF2")}, {"on", true}, {"ro", true}};
        k.cols->edit([&](QVariantList &l) { l << col; return true; });
    }
    const QString cid = col.value("id").toString(), old = QDate::currentDate().addYears(-2).toString(kDay); QVariantList in = Ical::events(c);
    k.items->edit([&](QVariantList &l) {
        QHash<QString, QString> ids; const QVariantList was = l; l.erase(std::remove_if(l.begin(), l.end(), [&](const QVariant &v) { const QVariantMap m = v.toMap(); if (m.value("cal").toString() != cid) return false; ids[m.value("uid").toString()] = m.value("id").toString(); return true; }), l.end());
        for (const QVariant &v : std::as_const(in)) { QVariantMap m = v.toMap(); if (m.value("off").toBool() || (m.value("date").toString() < old && !m.contains("rrule"))) continue; m["cal"] = cid; m["id"] = ids.value(m.value("uid").toString(), JsonStore::newId()); l << m; }
        return l != was;
    });
    patch(k.cols, cid, [&](QVariantMap &m) { const QString e = etagOf(r); if (e.isEmpty()) m.remove("tag"); else m["tag"] = e; });
    return true;
}
bool CalSync::all(const QString &only) {
    bool good = true; m_acc.reload(); const QVariantList list = m_acc.list();
    for (const QVariant &v : list) {
        QVariantMap a = v.toMap(); const QString id = a.value("id").toString(); if (!only.isEmpty() && id != only) continue; if (a.value("type") == "correo") continue;      // solo de correo: lo lleva «bc-cuentas correo»
        m_err.clear(); m_ag.store()->reload(); m_ag.calStore()->reload(); m_re.store()->reload(); m_re.listStore()->reload();
        if (a.value("type") == "ics") { subscription(a); state(id, m_err); good &= m_err.isEmpty(); continue; }
        if (const QString e = login(a); !e.isEmpty()) { state(id, e); good = false; continue; }
        if (a.value("home").toString().isEmpty()) { const QVariantMap d = discover(a, m_dav.password); if (d.value("ok").toBool()) { a["home"] = d.value("home"); patch(&m_acc, id, [&](QVariantMap &m) { m["home"] = d.value("home"); }); } else { state(id, d.value("error").toString()); good = false; continue; } }
        for (bool todo : {false, true}) if (a.value(todo ? "reminders" : "calendars").toBool()) pushCollections(kind(todo), a);
        QVariantList cal, todos;
        if (collections(a, cal, todos)) {
            for (bool todo : {false, true}) {
                const Kind k = kind(todo);
                if (!a.value(todo ? "reminders" : "calendars").toBool()) { forget(m_dir, k.items, k.cols, k.ref, [&](const QVariantMap &m) { return m.value("account").toString() == id; }); continue; }
                merge(k, id, todo ? todos : cal);
                for (const QVariant &c : QVariantList(k.cols->list())) { const QVariantMap m = c.toMap(); if (m.value("account").toString() == id && m.contains("url") && !m.value("dead").toBool()) items(k, m); }
            }
        }
        state(id, m_err); good &= m_err.isEmpty();
    }
    return good;
}

// ---- Iniciar sesión en el navegador -----------------------------------------------------------------------------------
QVariantMap CalSync::nextcloudLogin(const QString &server0, const std::function<void(const QString &)> &open) {
    QString server = server0.trimmed(); if (!server.contains("://")) server.prepend("https://"); while (server.endsWith('/')) server.chop(1);
    m_dav.user.clear(); m_dav.bearer.clear();
    const DavClient::Reply r = m_dav.send("POST", QUrl(server + "/index.php/login/v2"), "{}", {{"Content-Type", "application/json"}, {"User-Agent", "BC OS"}}); const QVariantMap o = QJsonDocument::fromJson(r.body).object().toVariantMap();
    const QString page = o.value("login").toString(), token = o.value("poll").toMap().value("token").toString(); const QUrl poll(o.value("poll").toMap().value("endpoint").toString());
    if (!r.ok() || token.isEmpty() || !DavClient::secure(QUrl(page)) || !DavClient::secure(poll) || !DavClient::sameSite(poll.host(), QUrl(server).host())) return {{"ok", false}, {"error", r.error.isEmpty() ? QStringLiteral("no-es-nextcloud") : r.error}};
    open(page);
    for (int i = 0; i < 600; ++i) {      // veinte minutos, lo que vale la petición
        QEventLoop l; QTimer::singleShot(2000, &l, &QEventLoop::quit); l.exec(); int st = 0; const QVariantMap a = form(m_dav, poll, {{"token", token}}, &st);
        if (st == 200 && !a.value("appPassword").toString().isEmpty()) return {{"ok", true}, {"server", a.value("server", server)}, {"user", a.value("loginName")}, {"secret", a.value("appPassword")}};
    }
    return {{"ok", false}, {"error", "caducado"}};
}
QVariantMap CalSync::googleLogin(const std::function<void(const QString &)> &open) {
    const QVariantMap c = googleClient(); if (c.isEmpty()) return {{"ok", false}, {"error", "sin-registro"}};
    // OAuth 2.0 para apps de escritorio: el navegador vuelve a este equipo con un código que solo sirve con «verifier»
    QByteArray rnd(48, 0); QRandomGenerator::system()->generate(reinterpret_cast<quint32 *>(rnd.data()), reinterpret_cast<quint32 *>(rnd.data() + 48));
    const auto b64 = [](const QByteArray &b) { return QString::fromLatin1(b.toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)); };
    const QString verifier = b64(rnd.left(32)), stateText = b64(rnd.mid(32)); QTcpServer srv; if (!srv.listen(QHostAddress::LocalHost, 0)) return {{"ok", false}, {"error", "puerto"}};
    const QString back = "http://127.0.0.1:" + QString::number(srv.serverPort()); QString code, bad; QEventLoop loop;
    QObject::connect(&srv, &QTcpServer::newConnection, &loop, [&] {
        QTcpSocket *s = srv.nextPendingConnection(); QObject::connect(s, &QTcpSocket::readyRead, &loop, [&, s] {
            if (!s->canReadLine()) return;
            const QUrlQuery q(QUrl(QString::fromUtf8(s->readLine()).section(' ', 1, 1)).query()); const bool mine = q.queryItemValue("state") == stateText; if (mine) { code = q.queryItemValue("code", QUrl::FullyDecoded); bad = q.queryItemValue("error"); }
            const QByteArray page = "<!doctype html><meta charset=utf-8><title>BC OS</title><body style=\"font:16px sans-serif;display:grid;place-items:center;height:90vh\"><p>Listo. Ya puedes cerrar esta pesta&ntilde;a y volver a BC&nbsp;OS.</p>";
            s->write("HTTP/1.1 " + QByteArray(mine ? "200 OK" : "404 Not Found") + "\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\nContent-Length: " + QByteArray::number(mine ? page.size() : 0) + "\r\n\r\n" + (mine ? page : QByteArray())); s->disconnectFromHost();
            if (mine) QTimer::singleShot(200, &loop, &QEventLoop::quit);
        });
    });
    QUrl u(c.value("auth", "https://accounts.google.com/o/oauth2/v2/auth").toString()); QUrlQuery q;
    for (const auto &x : QList<QPair<QString, QString>>{{"client_id", c.value("id").toString()}, {"redirect_uri", back}, {"response_type", "code"}, {"scope", "openid email https://www.googleapis.com/auth/calendar"}, {"code_challenge", b64(QCryptographicHash::hash(verifier.toLatin1(), QCryptographicHash::Sha256))}, {"code_challenge_method", "S256"}, {"state", stateText}, {"access_type", "offline"}, {"prompt", "consent"}}) q.addQueryItem(x.first, QString::fromUtf8(QUrl::toPercentEncoding(x.second)));
    u.setQuery(q); open(u.toString(QUrl::FullyEncoded)); QTimer::singleShot(600000, &loop, &QEventLoop::quit); loop.exec();
    if (code.isEmpty()) return {{"ok", false}, {"error", bad == "access_denied" ? "cancelado" : "caducado"}};
    const QVariantMap t = form(m_dav, c.value("token", "https://oauth2.googleapis.com/token").toUrl(), {{"client_id", c.value("id").toString()}, {"client_secret", c.value("secret").toString()}, {"code", code}, {"code_verifier", verifier}, {"grant_type", "authorization_code"}, {"redirect_uri", back}});
    const QString mail = QJsonDocument::fromJson(QByteArray::fromBase64(t.value("id_token").toString().section('.', 1, 1).toLatin1(), QByteArray::Base64UrlEncoding)).object().value("email").toString();
    if (t.value("refresh_token").toString().isEmpty() || mail.isEmpty()) return {{"ok", false}, {"error", "clave"}};
    m_dav.bearer = t.value("access_token").toString();
    return {{"ok", true}, {"user", mail}, {"secret", t.value("refresh_token")}, {"oauth", true}};
}
