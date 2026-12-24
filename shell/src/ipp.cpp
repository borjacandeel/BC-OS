#include "ipp.h"
#include <QFile>
#include <QLocalSocket>
#include <QtEndian>

namespace Ipp {
static void put16(QByteArray &b, int v) { b += char(v >> 8); b += char(v); }
static void put32(QByteArray &b, quint32 v) { put16(b, int(v >> 16)); put16(b, int(v & 0xffff)); }

Request::Request(int op, const QString &user) {
    body += char(2); body += char(0);          // IPP 2.0
    put16(body, op); put32(body, 1);
    body += char(0x01);                        // atributos de la operación
    attr(0x47, "attributes-charset", "utf-8");
    attr(0x48, "attributes-natural-language", "es");
    if (!user.isEmpty()) attr(0x42, "requesting-user-name", user.toUtf8());
}
void Request::attr(char tag, const QByteArray &name, const QByteArray &v) {
    body += tag; put16(body, int(name.size())); body += name; put16(body, int(v.size())); body += v;
}
void Request::keywords(const QByteArray &name, const QList<QByteArray> &v) {
    for (int i = 0; i < v.size(); ++i) attr(0x44, i ? QByteArray() : name, v[i]);
}

static QVariant value(uchar tag, const QByteArray &v) {
    const auto *p = reinterpret_cast<const uchar *>(v.constData());
    switch (tag) {
    case 0x21: case 0x23: return v.size() == 4 ? QVariant(qFromBigEndian<qint32>(p)) : QVariant();
    case 0x22: return v.size() == 1 ? QVariant(v[0] != 0) : QVariant();
    case 0x33: return v.size() == 8 ? QVariant(QVariantMap{{"min", qFromBigEndian<qint32>(p)}, {"max", qFromBigEndian<qint32>(p + 4)}}) : QVariant();
    case 0x35: case 0x36: { if (v.size() < 4) return {}; const int n = qFromBigEndian<quint16>(p); const int at = 2 + n + 2; return at <= v.size() ? QString::fromUtf8(v.mid(at)) : QString(); }
    default: return tag >= 0x40 && tag < 0x4a ? QVariant(QString::fromUtf8(v)) : QVariant();
    }
}

Response parse(const QByteArray &d) {
    Response r;
    if (d.size() < 9) return r;
    const auto *p = reinterpret_cast<const uchar *>(d.constData());
    r.status = qFromBigEndian<quint16>(p + 2);
    r.ok = r.status < 0x100;
    qsizetype i = 8; int group = 0; QString last; int depth = 0;
    QVariantMap cur;
    auto flush = [&] { if (!cur.isEmpty()) { if (group == 0x04) r.printers << cur; else if (group == 0x02) r.jobs << cur; } cur.clear(); };
    while (i < d.size()) {
        const uchar tag = p[i++];
        if (tag < 0x10) { flush(); group = tag; last.clear(); if (tag == 0x03) break; continue; }
        if (i + 2 > d.size()) break;
        const int nl = qFromBigEndian<quint16>(p + i); i += 2;
        if (i + nl + 2 > d.size()) break;
        const QString name = QString::fromLatin1(d.mid(i, nl)); i += nl;
        const int vl = qFromBigEndian<quint16>(p + i); i += 2;
        if (i + vl > d.size()) break;
        const QByteArray v = d.mid(i, vl); i += vl;
        if (tag == 0x34) { ++depth; continue; }        // colecciones: no se usan
        if (tag == 0x37) { depth = qMax(0, depth - 1); continue; }
        if (depth > 0) continue;
        const QVariant x = value(tag, v);
        if (!name.isEmpty()) { last = name; cur[name] = x; }
        else if (!last.isEmpty()) { QVariant &o = cur[last]; QVariantList l = o.typeId() == QMetaType::QVariantList ? o.toList() : QVariantList{o}; l << x; o = l; }
    }
    flush();
    return r;
}

QString socketPath() {
    const QString own = qEnvironmentVariable("BC_CUPS_SOCKET");
    if (!own.isEmpty()) return own;
    for (const char *s : {"/run/cups/cups.sock", "/var/run/cups/cups.sock"}) if (QFile::exists(s)) return s;
    return {};
}

Response send(const Request &rq, const QString &path, int timeoutMs) {
    const QString sock = socketPath();
    if (sock.isEmpty()) return {};
    QLocalSocket s;
    s.connectToServer(sock);
    if (!s.waitForConnected(1500)) return {};
    const QByteArray body = rq.data();
    s.write("POST " + path.toUtf8() + " HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/ipp\r\nConnection: close\r\nContent-Length: " + QByteArray::number(body.size()) + "\r\n\r\n" + body);
    QByteArray in;
    // Hasta que cierre o llegue todo lo anunciado
    auto complete = [&in] {
        const qsizetype h = in.indexOf("\r\n\r\n"); if (h < 0) return false;
        const QByteArray head = in.left(h).toLower(); const qsizetype c = head.indexOf("content-length:");
        if (c >= 0) return in.size() - h - 4 >= head.mid(c + 15).split('\r').first().trimmed().toLongLong();
        return in.endsWith("0\r\n\r\n");
    };
    while (!complete() && s.waitForReadyRead(timeoutMs)) in += s.readAll();
    in += s.readAll();
    const qsizetype h = in.indexOf("\r\n\r\n");
    if (h < 0) return {};
    const QByteArray head = in.left(h).toLower();
    QByteArray out = in.mid(h + 4);
    if (head.contains("transfer-encoding: chunked")) {
        QByteArray plain; qsizetype i = 0;
        while (i < out.size()) {
            const qsizetype e = out.indexOf("\r\n", i); if (e < 0) break;
            const int n = out.mid(i, e - i).split(';').first().trimmed().toInt(nullptr, 16);
            if (n <= 0 || e + 2 + n > out.size()) break;
            plain += out.mid(e + 2, n); i = e + 2 + n + 2;
        }
        out = plain;
    }
    return parse(out);
}
}
