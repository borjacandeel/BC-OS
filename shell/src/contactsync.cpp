#include "contactsync.h"
#include "ical.h"
#include "syncutil.h"
#include "vcard.h"
#include <QBuffer>
#include <QCryptographicHash>
#include <QImage>
#include <QImageReader>
#include <QSet>
using namespace SyncUtil;

ContactSync::ContactSync(const QString &dir, DavClient &dav) : m_dir(dir), m_dav(dav), m_items(dir + "/contactos.json"), m_books(dir + "/libretas.json") {}
QString ContactSync::rawFile(const QString &book, const QString &href) const { return m_dir + "/contactos/tarjetas/" + book + "/" + QString::fromLatin1(QCryptographicHash::hash(same(href).toUtf8(), QCryptographicHash::Sha1).toHex().left(24)) + ".vcf"; }
QString ContactSync::keepPhoto(const QString &dir, const QByteArray &data) {
    const QString name = QString::fromLatin1(QCryptographicHash::hash(data, QCryptographicHash::Sha1).toHex().left(24)) + ".jpg", file = dir + "/contactos/fotos/" + name; if (QFile::exists(file)) return name;
    QByteArray d = data; QBuffer b(&d); b.open(QIODevice::ReadOnly); QImageReader r(&b); r.setAutoTransform(true); const QSize s = r.size(); if (s.isValid() && qint64(s.width()) * s.height() > 80000000) return {}; QImage i = r.read(); if (i.isNull()) return {};
    if (i.width() > 512 || i.height() > 512) i = i.scaled(512, 512, Qt::KeepAspectRatio, Qt::SmoothTransformation); QByteArray out; QBuffer o(&out); o.open(QIODevice::WriteOnly); if (!i.convertToFormat(QImage::Format_RGB32).save(&o, "JPG", 90)) return {}; saveRaw(file, out); return name;
}
QString ContactSync::why(const DavClient::Reply &r) const {
    if (!r.error.isEmpty()) return r.error; if (r.status == 401) return "clave"; if (r.status == 403) return "permiso"; if (r.status == 404 || r.status == 405 || r.status == 410) return "sin-contactos"; return r.ok() ? QString() : "servidor " + QString::number(r.status);
}
QVariantMap ContactSync::take(const IcalComp &c) {
    QString remote; QVariantMap m = VCard::read(c, [this](const QByteArray &b) { return keepPhoto(m_dir, b); }, &remote);
    // iCloud da a veces la foto como dirección: solo se pide a la misma casa y con conexión segura
    if (!remote.isEmpty()) { const QUrl u(remote); if (DavClient::secure(u) && DavClient::sameSite(u.host(), m_home.host())) { const DavClient::Reply r = m_dav.send("GET", u, {}, {}, 20000); if (r.ok() && r.body.size() < 8000000) if (const QString p = keepPhoto(m_dir, r.body); !p.isEmpty()) m["photo"] = p; } }
    return m;
}

// ---- Dónde están las libretas ------------------------------------------------------------------------------------------
QString ContactSync::find(const QVariantMap &acc) {
    const QString type = acc.value("type").toString(), user = acc.value("user").toString(); QList<QUrl> tries; const QUrl server(acc.value("server").toString());
    if (const QString t = qEnvironmentVariable("BC_CALDAV_PRUEBA"); !t.isEmpty() && (type == "icloud" || type == "google")) tries << QUrl(t);
    else if (type == "icloud") tries << QUrl("https://contacts.icloud.com/");
    else if (type == "google") tries << QUrl("https://www.googleapis.com/carddav/v1/principals/" + QString::fromUtf8(QUrl::toPercentEncoding(user, "@")) + "/") << QUrl("https://www.googleapis.com/.well-known/carddav");
    else { tries << server; QUrl w = server; w.setPath("/.well-known/carddav"); tries << w; w.setPath("/"); if (!tries.contains(w)) tries << w; }
    QString error = "sin-contactos"; static const QByteArray ask = "<d:current-user-principal/><d:principal-URL/><d:resourcetype/><r:addressbook-home-set/>";
    for (const QUrl &t : std::as_const(tries)) {
        DavClient::Reply r; const QList<DavItem> l = m_dav.propfind(t, ask, 0, &r); if (l.isEmpty()) { if (const QString w = why(r); !w.isEmpty() && w != "sin-contactos") error = w; if (!r.status) break; continue; }
        QUrl from = r.url; QString home = l.first().hrefs.value("addressbook-home-set").value(0);
        if (home.isEmpty()) { QString p = l.first().hrefs.value("current-user-principal").value(0); if (p.isEmpty()) p = l.first().hrefs.value("principal-URL").value(0); if (!p.isEmpty()) { from = r.url.resolved(QUrl(p)); DavClient::Reply r2; const QList<DavItem> x = m_dav.propfind(from, ask, 0, &r2); if (!x.isEmpty()) { home = x.first().hrefs.value("addressbook-home-set").value(0); from = r2.url; } } }
        if (home.isEmpty() && l.first().kids.value("resourcetype").contains("addressbook")) { QString p = r.url.path(); while (p.endsWith('/')) p.chop(1); home = p.left(p.lastIndexOf('/') + 1); from = r.url; }
        if (!home.isEmpty()) return from.resolved(QUrl(home)).toString();
    }
    m_err = error; return {};
}
bool ContactSync::books(const QString &home, QVariantList &out) {
    DavClient::Reply r; const QList<DavItem> l = m_dav.propfind(QUrl(home), "<d:resourcetype/><d:displayname/><d:current-user-privilege-set/><cs:getctag/><d:sync-token/>", 1, &r); if (!r.ok()) { m_err = why(r); return false; }
    for (const DavItem &i : l) {
        if (!i.kids.value("resourcetype").contains("addressbook")) continue; const QString u = i.href.toString(); if (u.contains("z-app-generated") || u.contains("z-server-generated")) continue;      // las que fabrica Nextcloud
        QString name = i.text.value("displayname").trimmed(); if (name.isEmpty()) { QString p = i.href.path(); while (p.endsWith('/')) p.chop(1); name = p.section('/', -1); } const QStringList pr = i.kids.value("current-user-privilege-set");
        out << QVariantMap{{"url", u}, {"name", name}, {"ro", !pr.isEmpty() && !pr.contains("all") && !pr.contains("write") && !pr.contains("write-content") && !pr.contains("bind")}, {"tag", i.text.value("getctag").isEmpty() ? i.text.value("sync-token") : i.text.value("getctag")}};
    }
    return true;
}
void ContactSync::drop(const std::function<bool(const QVariantMap &)> &which) {
    QStringList gone; m_books.edit([&](QVariantList &l) { for (int i = int(l.size()) - 1; i >= 0; --i) if (which(l[i].toMap())) { gone << l[i].toMap().value("id").toString(); l.removeAt(i); } return !gone.isEmpty(); }); if (gone.isEmpty()) return;
    m_items.edit([&](QVariantList &l) { const auto n = l.size(); l.removeIf([&](const QVariant &v) { return gone.contains(v.toMap().value("book").toString()); }); return l.size() != n; }); for (const QString &g : std::as_const(gone)) QDir(m_dir + "/contactos/tarjetas/" + g).removeRecursively();
}
void ContactSync::forget(const QString &account) { drop([&](const QVariantMap &b) { return b.value("account").toString() == account; }); }
void ContactSync::merge(const QString &account, const QVariantList &remote) {
    QStringList urls; for (const QVariant &v : remote) urls << same(v.toMap().value("url").toString()); drop([&](const QVariantMap &b) { return b.value("account").toString() == account && !urls.contains(same(b.value("url").toString())); });
    m_books.edit([&](QVariantList &l) {
        const QVariantList was = l; for (const QVariant &v : remote) {
            QVariantMap r = v.toMap(); const QString tag = r.take("tag").toString(); int at = -1; for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("account").toString() == account && same(l[i].toMap().value("url").toString()) == same(r.value("url").toString())) at = i;
            QVariantMap m = at < 0 ? QVariantMap{{"id", JsonStore::newId()}, {"account", account}} : l[at].toMap(); for (auto i = r.cbegin(); i != r.cend(); ++i) m[i.key()] = i.value(); m["seen"] = tag; if (at < 0) l << m; else l[at] = m;
        }
        return l != was;
    });
}

// ---- Tarjetas ------------------------------------------------------------------------------------------------------------
void ContactSync::push(const QVariantMap &book) {
    const QString bid = book.value("id").toString(); QString base = book.value("url").toString(); if (!base.endsWith('/')) base += '/'; const QVariantList now = m_items.list();
    const auto photo = [this](const QString &n) { QFile f(m_dir + "/contactos/fotos/" + QFileInfo(n).fileName()); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); };
    const auto read = [&](const QByteArray &b) { const QList<IcalComp> l = VCard::split(b); return l.isEmpty() ? IcalComp() : l.first(); };
    for (const QVariant &v : now) {
        const QVariantMap m = v.toMap(); if (m.value("book").toString() != bid) continue; const QString id = m.value("id").toString(), etag = m.value("etag").toString(); QString href = m.value("href").toString(); const int rev = m.value("rev").toInt(); QStringList dirty = m.value("dirty").toStringList();
        if (m.value("dead").toBool()) {
            if (href.isEmpty()) { dropRow(&m_items, id); continue; } QList<QPair<QByteArray, QByteArray>> h; if (!etag.isEmpty()) h << qMakePair(QByteArray("If-Match"), etag.toUtf8()); const DavClient::Reply r = m_dav.send("DELETE", QUrl(href), {}, h); if (!r.status) { m_err = r.error; return; }
            if (r.ok() || r.status == 404 || r.status == 410) { QFile::remove(rawFile(bid, href)); dropRow(&m_items, id); } else if (r.status == 412 || r.status == 403) patch(&m_items, id, [](QVariantMap &x) { x.remove("dead"); x.remove("etag"); }); continue;
        }
        if (dirty.isEmpty() || m.value("tries").toInt() > 6) continue; IcalComp doc; QString tag = etag; bool fresh = false, mixed = false; DavClient::Reply r;
        if (!href.isEmpty()) { QFile f(rawFile(bid, href)); if (!etag.isEmpty() && f.open(QIODevice::ReadOnly)) doc = read(f.readAll()); if (doc.props.isEmpty()) fresh = true; }
        for (int turn = 0; turn < 4; ++turn) {
            if (fresh && !href.isEmpty()) {
                const DavClient::Reply g = m_dav.send("GET", QUrl(href), {}, {{"Accept", "text/vcard"}}); fresh = false; mixed = true; doc = g.ok() ? read(g.body) : IcalComp(); tag = etagOf(g);
                if (g.status == 404 || g.status == 410) { href.clear(); dirty = QStringList{"*"}; tag.clear(); } else if (doc.props.isEmpty()) { r = g; break; }
            }
            const bool creating = href.isEmpty(); const QString uid = m.value("uid").toString().isEmpty() || turn ? Ical::uid() : m.value("uid").toString(), to = creating ? base + QString::fromUtf8(QUrl::toPercentEncoding(uid)) + ".vcf" : href;
            IcalComp out = doc; VCard::apply(out, m, creating ? QStringList{"*"} : dirty, photo); const QByteArray body = out.toBytes(); QList<QPair<QByteArray, QByteArray>> h{{"Content-Type", "text/vcard; charset=utf-8"}};
            if (creating) h << qMakePair(QByteArray("If-None-Match"), QByteArray("*")); else if (!tag.isEmpty()) h << qMakePair(QByteArray("If-Match"), tag.toUtf8()); r = m_dav.send("PUT", QUrl(to), body, h);
            if (r.status == 412) { if (!creating) fresh = true; continue; } if (r.status == 404 && !creating) { href.clear(); doc = IcalComp(); continue; }
            if (r.ok()) { const QString e = etagOf(r); if (!e.isEmpty()) saveRaw(rawFile(bid, to), body); patch(&m_items, id, [&](QVariantMap &x) { x["href"] = to; if (e.isEmpty() || mixed) x.remove("etag"); else x["etag"] = e; x.remove("tries"); if (x.value("rev").toInt() == rev) { x.remove("dirty"); x.remove("rev"); } }); }
            break;
        }
        if (r.ok()) continue; if (!r.status) { m_err = r.error; return; } if (r.status == 401) { m_err = "clave"; return; }
        if (r.status == 403 || r.status == 405) { if (href.isEmpty()) patch(&m_items, id, [](QVariantMap &x) { x["book"] = QString(); for (const char *n : {"dirty", "rev"}) x.remove(n); }); else patch(&m_items, id, [](QVariantMap &x) { for (const char *n : {"dirty", "rev", "etag"}) x.remove(n); }); m_err = "permiso"; }   // no deja crear: se queda en este equipo
        else { patch(&m_items, id, [](QVariantMap &x) { x["tries"] = x.value("tries").toInt() + 1; }); m_err = "servidor " + QString::number(r.status); }
    }
}
bool ContactSync::pull(const QVariantMap &book) {
    const QString bid = book.value("id").toString(); const QUrl url(book.value("url").toString()); DavClient::Reply r; const QList<DavItem> l = m_dav.propfind(url, "<d:getetag/><d:resourcetype/>", 1, &r); if (!r.ok()) { m_err = why(r); return false; }
    QHash<QString, QString> there, here; QHash<QString, QUrl> urls; for (const DavItem &i : l) { const QString h = same(i.href.toString()); if (h == same(url.toString()) || i.kids.value("resourcetype").contains("collection") || (i.status && i.status / 100 != 2)) continue; there[h] = i.text.value("getetag").trimmed(); urls[h] = i.href; }
    for (const QVariant &v : m_items.list()) { const QVariantMap m = v.toMap(); if (m.value("book").toString() == bid && m.contains("href")) here[same(m.value("href").toString())] = m.value("etag").toString(); }
    QList<QUrl> want; for (auto i = there.cbegin(); i != there.cend(); ++i) if (here.value(i.key()).isEmpty() || here.value(i.key()) != i.value()) want << urls.value(i.key());
    QHash<QString, QVariantMap> got; bool whole = true; for (int from = 0; from < want.size(); from += 50) {
        QByteArray q = "<r:addressbook-multiget><d:prop><d:getetag/><r:address-data/></d:prop>"; for (const QUrl &u : want.mid(from, 50)) q += "<d:href>" + DavClient::xml(u.path(QUrl::FullyEncoded)) + "</d:href>"; q += "</r:addressbook-multiget>"; DavClient::Reply rr; const QList<DavItem> items = m_dav.report(url, q, 1, &rr); if (!rr.ok()) { m_err = why(rr); whole = false; break; }
        for (const DavItem &i : items) { const QByteArray data = i.text.value("address-data").toUtf8(); const QList<IcalComp> c = VCard::split(data); if (i.status / 100 != 2 && i.status) continue; if (c.isEmpty()) continue; QVariantMap m = take(c.first()); m["href"] = i.href.toString(); m["etag"] = i.text.value("getetag").trimmed(); got[same(i.href.toString())] = m; saveRaw(rawFile(bid, i.href.toString()), data); }
    }
    QStringList gone; m_items.edit([&](QVariantList &items) {
        const QVariantList was = items; QSet<QString> done; for (int i = int(items.size()) - 1; i >= 0; --i) {
            const QVariantMap m = items[i].toMap(); if (m.value("book").toString() != bid || !m.contains("href")) continue; const QString h = same(m.value("href").toString());
            if (const auto g = got.constFind(h); g != got.cend()) { done.insert(h); if (m.contains("dirty") || m.value("dead").toBool()) continue; QVariantMap n = *g; n["id"] = m.value("id"); n["book"] = bid; items[i] = n; } else if (!there.contains(h) && !m.contains("dirty")) { gone << m.value("href").toString(); items.removeAt(i); }
        }
        for (auto i = got.cbegin(); i != got.cend(); ++i) if (!done.contains(i.key())) { QVariantMap n = i.value(); n["id"] = JsonStore::newId(); n["book"] = bid; items << n; } return items != was;
    });
    for (const QString &h : std::as_const(gone)) QFile::remove(rawFile(bid, h)); return whole;
}
bool ContactSync::sync(const QVariantMap &book) {
    bool mine = false; const QString bid = book.value("id").toString(); if (!book.value("ro").toBool()) for (const QVariant &v : m_items.list()) { const QVariantMap m = v.toMap(); if (m.value("book").toString() == bid && (m.contains("dirty") || m.value("dead").toBool())) { mine = true; break; } } if (mine) push(book);
    const QString seen = book.value("seen").toString(); if (!mine && !seen.isEmpty() && seen == book.value("tag").toString()) return true; if (!pull(book)) return false; patch(&m_books, bid, [&](QVariantMap &m) { if (mine) m.remove("tag"); else m["tag"] = seen; }); return true;
}
QString ContactSync::run(const QVariantMap &acc, JsonStore *accounts) {
    m_err.clear(); m_items.reload(); m_books.reload(); const QString id = acc.value("id").toString(); QString home = acc.value("bookHome").toString();
    if (home.isEmpty()) { home = find(acc); if (home.isEmpty()) return m_err; patch(accounts, id, [&](QVariantMap &m) { m["bookHome"] = home; }); } m_home = QUrl(home);
    QVariantList l; if (!books(home, l)) return m_err; merge(id, l); const QVariantList all = m_books.list(); for (const QVariant &v : all) if (v.toMap().value("account").toString() == id) sync(v.toMap()); return m_err;
}
