#include "davclient.h"
#include <QEventLoop>
#include <QHostAddress>
#include <QNetworkReply>
#include <QTimer>
#include <QXmlStreamReader>

bool DavClient::secure(const QUrl &u) {
    if (u.scheme() == "https") return true;
    return u.scheme() == "http" && (u.host() == "localhost" || QHostAddress(u.host()).isLoopback());
}
bool DavClient::sameSite(const QString &a0, const QString &b0) {
    const QString a = a0.toLower(), b = b0.toLower(); if (a == b) return true;
    if (!QHostAddress(a).isNull() || !QHostAddress(b).isNull()) return false;
    const auto site = [](const QString &h) { const QStringList p = h.split('.'); if (p.size() < 2) return h; const bool twice = p.size() > 2 && p.last().size() == 2 && p[p.size() - 2].size() <= 3; return QStringList(p.mid(p.size() - (twice ? 3 : 2))).join('.'); };
    return a.contains('.') && site(a) == site(b);
}
QByteArray DavClient::xml(const QString &t) { return t.toHtmlEscaped().toUtf8(); }
DavClient::Reply DavClient::send(const QByteArray &verb, const QUrl &url0, const QByteArray &body, const QList<QPair<QByteArray, QByteArray>> &headers, int ms) {
    Reply out; QUrl url = url0; const QString home = url0.host();
    for (int hop = 0; hop < 6; ++hop) {
        if (!secure(url)) { out.error = "sin-cifrar"; out.status = 0; return out; }
        QNetworkRequest q(url); q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy); q.setAttribute(QNetworkRequest::CookieSaveControlAttribute, QNetworkRequest::Manual);
        q.setTransferTimeout(ms); q.setRawHeader("User-Agent", "BC-OS-Calendario/1.0"); q.setRawHeader("Accept-Language", "es");
        if (!body.isEmpty()) q.setRawHeader("Content-Type", "application/xml; charset=utf-8");
        for (const auto &h : headers) q.setRawHeader(h.first, h.second);
        if (sameSite(home, url.host())) {
            if (!bearer.isEmpty()) q.setRawHeader("Authorization", "Bearer " + bearer.toUtf8());
            else if (!user.isEmpty()) q.setRawHeader("Authorization", "Basic " + (user + ':' + password).toUtf8().toBase64());
        }
        QNetworkReply *r = m_net.sendCustomRequest(q, verb, body); QEventLoop l; QObject::connect(r, &QNetworkReply::finished, &l, &QEventLoop::quit); l.exec();
        out.status = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(); out.url = url; out.body = r->readAll(); out.headers.clear();
        for (const auto &h : r->rawHeaderPairs()) out.headers.insert(h.first.toLower(), h.second);
        out.error = out.status ? QString() : r->error() == QNetworkReply::HostNotFoundError ? QStringLiteral("no-existe") : r->error() == QNetworkReply::SslHandshakeFailedError ? QStringLiteral("certificado") : QStringLiteral("sin-conexion");
        const QUrl to = r->attribute(QNetworkRequest::RedirectionTargetAttribute).toUrl(); r->deleteLater();
        if (out.status >= 300 && out.status < 400 && !to.isEmpty()) { url = url.resolved(to); continue; }
        return out;
    }
    out.error = "vueltas"; return out;
}
QList<DavItem> DavClient::parse(const QByteArray &body, const QUrl &base) {
    QList<DavItem> out; QXmlStreamReader x(body); DavItem it; QStringList path; QString prop; bool inProp = false; int propStatus = 200; QHash<QString, QString> t; QHash<QString, QStringList> k, h; QStringList c;
    while (!x.atEnd()) {
        x.readNext();
        if (x.isStartElement()) {
            const QString n = x.name().toString(); path << n;
            if (n == "response") { it = DavItem(); }
            else if (n == "propstat") { t.clear(); k.clear(); h.clear(); c.clear(); propStatus = 200; }
            else if (n == "prop") inProp = true;
            else if (inProp && path.value(path.size() - 2) == "prop") { prop = n; t[prop]; k[prop]; }
            else if (inProp) { k[prop] << n; if (n == "comp") c << x.attributes().value("name").toString().toUpper(); }
        } else if (x.isCharacters() && !path.isEmpty()) {
            const QString v = x.text().toString();
            if (inProp) { t[prop] += v; if (path.last() == "href" && !v.trimmed().isEmpty()) h[prop] << v.trimmed(); }
            else if (path.last() == "href" && path.value(path.size() - 2) == "response") it.href = base.resolved(QUrl(v.trimmed()));
            else if (path.last() == "status") { const int s = v.section(' ', 1, 1).toInt(); if (path.value(path.size() - 2) == "propstat") propStatus = s; else it.status = s; }
        } else if (x.isEndElement()) {
            const QString n = x.name().toString(); if (!path.isEmpty()) path.removeLast();
            if (n == "prop") inProp = false;
            else if (n == "propstat" && propStatus / 100 == 2) { for (auto i = t.cbegin(); i != t.cend(); ++i) it.text[i.key()] = i.value(); for (auto i = k.cbegin(); i != k.cend(); ++i) it.kids[i.key()] = i.value(); for (auto i = h.cbegin(); i != h.cend(); ++i) it.hrefs[i.key()] = i.value(); if (!c.isEmpty()) it.comps = c; }
            else if (n == "response") out << it;
        }
    }
    return out;
}
static const QByteArray kNs = " xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\" xmlns:r=\"urn:ietf:params:xml:ns:carddav\" xmlns:cs=\"http://calendarserver.org/ns/\" xmlns:a=\"http://apple.com/ns/ical/\"";
QList<DavItem> DavClient::propfind(const QUrl &u, const QByteArray &props, int depth, Reply *r) {
    const Reply x = send("PROPFIND", u, "<?xml version=\"1.0\" encoding=\"utf-8\"?><d:propfind" + kNs + "><d:prop>" + props + "</d:prop></d:propfind>", {{"Depth", QByteArray::number(depth)}});
    if (r) *r = x;
    return x.status == 207 || x.status == 200 ? parse(x.body, x.url) : QList<DavItem>();
}
QList<DavItem> DavClient::report(const QUrl &u, const QByteArray &xml, int depth, Reply *r) {
    QByteArray b = xml; const int i = b.indexOf('>'); b.insert(i, kNs);
    const Reply x = send("REPORT", u, "<?xml version=\"1.0\" encoding=\"utf-8\"?>" + b, {{"Depth", QByteArray::number(depth)}}, 90000);
    if (r) *r = x;
    return x.status == 207 || x.status == 200 ? parse(x.body, x.url) : QList<DavItem>();
}
