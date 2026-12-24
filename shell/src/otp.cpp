#include "otp.h"
#include <QMessageAuthenticationCode>
#include <QUrl>
#include <QUrlQuery>
#include <QtEndian>

static const QByteArray kB32 = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

QByteArray Otp::base32(const QString &text, bool *ok) {
    QByteArray out; quint32 acc = 0; int bits = 0; bool good = true;
    for (const QChar c : text) {
        if (c.isSpace() || c == '-' || c == '=') continue;
        const int v = c.unicode() < 128 ? kB32.indexOf(char(c.toUpper().unicode())) : -1;
        if (v < 0) { good = false; break; }
        acc = (acc << 5) | quint32(v); bits += 5;
        if (bits >= 8) { bits -= 8; out.append(char((acc >> bits) & 0xff)); acc &= (1u << bits) - 1; }
    }
    if (ok) *ok = good && !out.isEmpty();
    return good ? out : QByteArray();
}
QString Otp::toBase32(const QByteArray &data) {
    QByteArray out; quint32 acc = 0; int bits = 0;
    for (const char c : data) { acc = (acc << 8) | quint8(c); bits += 8; while (bits >= 5) { bits -= 5; out.append(kB32.at(int((acc >> bits) & 31))); } acc &= (1u << bits) - 1; }
    if (bits) out.append(kB32.at(int((acc << (5 - bits)) & 31)));
    return QString::fromLatin1(out);
}
Otp Otp::parse(const QString &text) {
    Otp o; const QString t = text.trimmed();
    if (!t.startsWith(QLatin1String("otpauth:"), Qt::CaseInsensitive)) {
        bool ok; const QByteArray s = base32(t, &ok);
        if (ok && s.size() >= 5) o.secret = s;             // menos de 40 bits no es una clave de nadie
        return o;
    }
    const QUrl u(t); const QUrlQuery q(u);
    if (u.host().compare(QLatin1String("totp"), Qt::CaseInsensitive) != 0) return o;    // los de contador (hotp) no los usa casi nadie
    const auto item = [&q](const char *k) { return q.queryItemValue(QString::fromLatin1(k), QUrl::FullyDecoded).replace('+', ' ').trimmed(); };
    bool ok; const QByteArray s = base32(item("secret"), &ok); if (!ok) return o;
    QString label = u.path(QUrl::FullyDecoded); if (label.startsWith('/')) label.remove(0, 1);
    const int colon = label.indexOf(':');
    o.account = (colon >= 0 ? label.mid(colon + 1) : label).trimmed(); o.issuer = item("issuer"); if (o.issuer.isEmpty() && colon > 0) o.issuer = label.left(colon).trimmed();
    const QString a = item("algorithm").toUpper().remove('-'); if (a == "SHA256" || a == "SHA512") o.algorithm = a; else if (!a.isEmpty() && a != "SHA1") return Otp();
    if (const int d = item("digits").toInt(); d >= 6 && d <= 8) o.digits = d;
    if (const int p = item("period").toInt(); p >= 5 && p <= 300) o.period = p;
    o.secret = s; return o;
}
QString Otp::url() const {
    if (!ok()) return {};
    const auto e = [](const QString &s) { return QString::fromLatin1(QUrl::toPercentEncoding(s)); };
    QString u = "otpauth://totp/" + (issuer.isEmpty() ? QString() : e(issuer) + ":") + e(account) + "?secret=" + toBase32(secret);
    if (!issuer.isEmpty()) u += "&issuer=" + e(issuer);
    if (algorithm != "SHA1") u += "&algorithm=" + algorithm;
    if (digits != 6) u += "&digits=" + QString::number(digits);
    if (period != 30) u += "&period=" + QString::number(period);
    return u;
}
QString Otp::code(qint64 now) const {
    if (!ok()) return {};
    const quint64 step = qToBigEndian(quint64(now / period));
    const QByteArray h = QMessageAuthenticationCode::hash(QByteArray(reinterpret_cast<const char *>(&step), 8), secret,
        algorithm == "SHA512" ? QCryptographicHash::Sha512 : algorithm == "SHA256" ? QCryptographicHash::Sha256 : QCryptographicHash::Sha1);
    const int o = h.back() & 0x0f;
    const quint32 v = (quint32(quint8(h[o])) & 0x7f) << 24 | quint32(quint8(h[o + 1])) << 16 | quint32(quint8(h[o + 2])) << 8 | quint8(h[o + 3]);
    quint32 mod = 1; for (int i = 0; i < digits; ++i) mod *= 10;
    return QString::number(v % mod).rightJustified(digits, '0');
}
