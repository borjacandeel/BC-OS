#include "vcard.h"
#include "ical.h"
#include <QRegularExpression>
#include <QSet>
#include <QUrl>

const QStringList &VCard::fields() { static const QStringList l{"name", "first", "middle", "last", "prefix", "suffix", "nick", "org", "dept", "job", "company", "phones", "emails", "urls", "dates", "related", "social", "addresses", "bday", "note", "photo", "members"}; return l; }
QString VCard::displayName(const QVariantMap &m) {
    QStringList l; for (const char *k : {"prefix", "first", "middle", "last", "suffix"}) if (const QString s = m.value(k).toString().trimmed(); !s.isEmpty()) l << s;
    if (m.value("company").toBool() && !m.value("org").toString().trimmed().isEmpty()) return m.value("org").toString().trimmed(); if (!l.isEmpty()) return l.join(' ');
    for (const char *k : {"nick", "org"}) if (const QString s = m.value(k).toString().trimmed(); !s.isEmpty()) return s;
    for (const char *k : {"emails", "phones"}) if (const QString s = m.value(k).toList().value(0).toMap().value("v").toString(); !s.isEmpty()) return s;
    return {};
}
// Partes separadas por «;» (o «,»), respetando las que llevan la barra delante
static QStringList parts(const QString &v, QChar sep = ';') {
    QStringList o; QString cur; for (int i = 0; i < v.size(); ++i) { if (v[i] == '\\' && i + 1 < v.size()) { const QChar c = v[++i]; cur += c == 'n' || c == 'N' ? QChar('\n') : c; } else if (v[i] == sep) { o << cur; cur.clear(); } else cur += v[i]; } o << cur; return o;
}
// vCard 2.1: «=C3=B1» y las líneas que acaban en «=»; y letras de Windows si no dice otra cosa
static QByteArray modern(const QByteArray &in) {
    if (!in.toUpper().contains("QUOTED-PRINTABLE") && !in.contains("VERSION:2.1")) return in;
    QByteArray out; const QList<QByteArray> lines = QByteArray(in).replace("\r\n", "\n").split('\n');
    for (int i = 0; i < lines.size(); ++i) {
        QByteArray l = lines[i]; const int at = l.indexOf(':'); QByteArray head = l.left(at < 0 ? 0 : at), up = head.toUpper();
        if (at > 0 && up.contains("QUOTED-PRINTABLE")) {
            QByteArray v = l.mid(at + 1); while (v.endsWith('=') && i + 1 < lines.size()) { v.chop(1); v += lines[++i]; }
            QByteArray d; for (int k = 0; k < v.size(); ++k) { if (v[k] == '=' && k + 2 < v.size()) { d += char(v.mid(k + 1, 2).toInt(nullptr, 16)); k += 2; } else d += v[k]; }
            QString s = QString::fromUtf8(d); if (s.contains(QChar::ReplacementCharacter)) s = QString::fromLatin1(d); s.replace("\r\n", "\n").replace('\n', "\\n");
            QByteArrayList keep; for (const QByteArray &p : head.split(';')) if (const QByteArray u = p.toUpper(); !u.contains("QUOTED-PRINTABLE") && !u.startsWith("CHARSET")) keep << p; out += keep.join(';') + ':' + s.toUtf8() + '\n';
        } else out += l + '\n';
    }
    return out;
}
QList<IcalComp> VCard::split(const QByteArray &data) {
    QList<IcalComp> o; QByteArray d = modern(data); d.replace("\r\n", "\n"); d.replace('\r', '\n'); if (d.startsWith("\xEF\xBB\xBF")) d.remove(0, 3); int from = 0; const QByteArray low = d.toUpper();
    while (true) { const int a = low.indexOf("BEGIN:VCARD", from); if (a < 0) break; const int e = low.indexOf("END:VCARD", a); if (e < 0) break; bool ok = false; const IcalComp c = IcalComp::parse(d.mid(a, e - a) + "END:VCARD\n", &ok); if (ok && c.name == "VCARD") o << c; from = e + 9; }
    return o;
}
static QStringList types(const IcalProp &p) {
    QStringList t; for (auto i = p.params.cbegin(); i != p.params.cend(); ++i) { if (i.key() == "TYPE") t << i.value().toUpper().split(','); else if (i.value().isEmpty()) t << i.key(); } return t;      // «TEL;CELL:» de vCard 2.1
}
static QString label(const IcalComp &c, const IcalProp &p, const QString &def) {
    if (!p.group.isEmpty()) for (const IcalProp &q : c.props) if (q.name == "X-ABLABEL" && q.group.compare(p.group, Qt::CaseInsensitive) == 0) {
        const QString s = q.text().trimmed(); static const QRegularExpression known("^_\\$!<(.+)>!\\$_$"); const auto m = known.match(s); if (!m.hasMatch()) { if (s.isEmpty()) break; return s; }
        static const QHash<QString, QString> k{{"home", "casa"}, {"work", "trabajo"}, {"mobile", "movil"}, {"main", "principal"}, {"homefax", "fax-casa"}, {"workfax", "fax-trabajo"}, {"pager", "buscapersonas"}, {"homepage", "web"}, {"anniversary", "aniversario"}, {"other", "otro"},
            {"mother", "madre"}, {"father", "padre"}, {"parent", "progenitor"}, {"brother", "hermano"}, {"sister", "hermana"}, {"son", "hijo"}, {"daughter", "hija"}, {"child", "descendiente"}, {"friend", "amistad"}, {"spouse", "conyuge"}, {"partner", "pareja"}, {"assistant", "asistente"}, {"manager", "responsable"}};
        const QString key = m.captured(1).toLower(); return k.value(key, m.captured(1));
    }
    const QStringList t = types(p); if (t.contains("FAX")) return t.contains("HOME") ? "fax-casa" : "fax-trabajo"; if (t.contains("IPHONE")) return "iphone"; if (t.contains("CELL")) return "movil"; if (t.contains("MAIN")) return "principal"; if (t.contains("PAGER")) return "buscapersonas";
    if (t.contains("HOME")) return "casa"; if (t.contains("WORK")) return "trabajo"; if (t.contains("OTHER")) return "otro"; return def;
}
static bool preferred(const IcalProp &p) { return types(p).contains("PREF") || p.params.value("PREF") == "1"; }
static QString day(const QString &v0, bool omitYear) {
    static const QRegularExpression full("^(\\d{4})-?(\\d{2})-?(\\d{2})"), part("^--(\\d{2})-?(\\d{2})"); const QString v = v0.trimmed();
    if (const auto m = full.match(v); m.hasMatch()) return (omitYear || m.captured(1) == "1604" ? QStringLiteral("-") : m.captured(1)) + '-' + m.captured(2) + '-' + m.captured(3);
    if (const auto m = part.match(v); m.hasMatch()) return "--" + m.captured(1) + '-' + m.captured(2); return {};
}
QVariantMap VCard::read(const IcalComp &c, const std::function<QString(const QByteArray &)> &photo, QString *remote) {
    QVariantMap m; QVariantList tel, mail, url, dates, rel, soc, adr; const auto put = [](QVariantList &l, const IcalProp &p, const QVariantMap &x) { if (preferred(p)) l.prepend(x); else l << x; };
    QStringList members;
    for (const IcalProp &p : c.props) {
        const QString &n = p.name; const QString v = p.text().trimmed();
        if (n == "UID") m["uid"] = v.startsWith("urn:uuid:") ? v.mid(9) : v;
        else if (n == "FN") m["fn"] = v;
        else if (n == "N") { const QStringList x = parts(p.value); const char *k[] = {"last", "first", "middle", "prefix", "suffix"}; for (int i = 0; i < 5; ++i) if (const QString s = x.value(i).trimmed(); !s.isEmpty()) m[k[i]] = s; }
        else if (n == "NICKNAME") m["nick"] = v; else if (n == "TITLE") m["job"] = v; else if (n == "NOTE") m["note"] = p.text();
        else if (n == "ORG") { const QStringList x = parts(p.value); m["org"] = x.value(0).trimmed(); if (const QString s = x.value(1).trimmed(); !s.isEmpty()) m["dept"] = s; }
        else if (v.isEmpty()) continue;
        else if (n == "TEL") put(tel, p, {{"t", label(c, p, "otro")}, {"v", v.startsWith("tel:", Qt::CaseInsensitive) ? v.mid(4) : v}});
        else if (n == "EMAIL") put(mail, p, {{"t", label(c, p, "casa")}, {"v", v}});
        else if (n == "URL") put(url, p, {{"t", label(c, p, "web")}, {"v", v}});
        else if (n == "X-ABDATE" || n == "ANNIVERSARY") { if (const QString d = day(v, p.params.contains("X-APPLE-OMIT-YEAR")); !d.isEmpty()) dates << QVariantMap{{"t", label(c, p, "aniversario")}, {"v", d}}; }
        else if (n == "X-ABRELATEDNAMES" || n == "RELATED") rel << QVariantMap{{"t", label(c, p, "otro")}, {"v", v}};
        else if (n == "X-SOCIALPROFILE" || n == "IMPP") { QString u = p.params.value("X-USER"); if (u.isEmpty()) { u = v; if (n == "IMPP") u = u.section(':', -1); } QString t = types(p).value(0).toLower(); if (t.isEmpty() || t == "pref" || t == "home" || t == "work") t = p.params.value("X-SERVICE-TYPE").toLower(); soc << QVariantMap{{"t", t.isEmpty() ? label(c, p, "otro") : t}, {"v", u}, {"url", v}}; }
        else if (n == "ADR") { const QStringList x = parts(p.value); QVariantMap a{{"t", label(c, p, "casa")}}; QStringList st; for (int i : {2, 1, 0}) if (const QString s = x.value(i).trimmed(); !s.isEmpty()) st << s; const char *k[] = {"city", "state", "zip", "country"}; if (!st.isEmpty()) a["street"] = st.join('\n'); for (int i = 0; i < 4; ++i) if (const QString s = x.value(3 + i).trimmed(); !s.isEmpty()) a[k[i]] = s; if (a.size() > 1) put(adr, p, a); }
        else if (n == "BDAY") { if (const QString d = day(v, p.params.contains("X-APPLE-OMIT-YEAR")); !d.isEmpty()) m["bday"] = d; }
        else if (n == "X-ABSHOWAS") { if (v.compare("COMPANY", Qt::CaseInsensitive) == 0) m["company"] = true; }
        else if (n == "PHOTO") {
            QByteArray b; if (p.value.startsWith("data:")) b = QByteArray::fromBase64(p.value.section(',', 1).toLatin1()); else if (p.value.startsWith("http") || p.params.value("VALUE").compare("uri", Qt::CaseInsensitive) == 0) { if (remote) *remote = v; } else b = QByteArray::fromBase64(p.value.toLatin1());
            if (!b.isEmpty() && photo) if (const QString f = photo(b); !f.isEmpty()) m["photo"] = f;
        }
        else if (n == "X-ADDRESSBOOKSERVER-KIND" || n == "KIND") { if (v.compare("group", Qt::CaseInsensitive) == 0) m["group"] = true; else if (v.compare("org", Qt::CaseInsensitive) == 0) m["company"] = true; }
        else if (n == "X-ADDRESSBOOKSERVER-MEMBER" || n == "MEMBER") members << (v.startsWith("urn:uuid:") ? v.mid(9) : v);
    }
    for (const auto &x : QList<QPair<const char *, QVariantList *>>{{"phones", &tel}, {"emails", &mail}, {"urls", &url}, {"dates", &dates}, {"related", &rel}, {"social", &soc}, {"addresses", &adr}}) if (!x.second->isEmpty()) m[x.first] = *x.second;
    const QString fn = m.take("fn").toString(); if (m.value("group").toBool()) { m["name"] = fn.isEmpty() ? m.value("last").toString() : fn; m["members"] = members; for (const char *k : {"last", "first"}) m.remove(k); return m; }
    // Solo el nombre completo: la última palabra, el apellido
    if (!m.contains("first") && !m.contains("last") && !fn.isEmpty() && !m.value("company").toBool() && fn != m.value("org").toString()) { const QStringList w = fn.split(' ', Qt::SkipEmptyParts); m["first"] = w.value(0); if (w.size() > 1) m["last"] = QStringList(w.mid(1)).join(' '); }
    m["name"] = displayName(m); if (m.value("name").toString().isEmpty()) m["name"] = fn; return m;
}

static void dropGroup(IcalComp &c, const QString &g) { if (g.isEmpty()) return; for (const IcalProp &p : c.props) if (p.group == g && p.name != "X-ABLABEL" && p.name != "X-ABADR") return; for (int i = int(c.props.size()) - 1; i >= 0; --i) if (c.props[i].group == g) c.props.removeAt(i); }
static QString freshGroup(const IcalComp &c) { QSet<QString> had; for (const IcalProp &p : c.props) had << p.group; for (int i = 1;; ++i) if (const QString g = "item" + QString::number(i); !had.contains(g)) return g; }
static void put(IcalComp &c, IcalProp p, const QString &t, const QString &def) {
    static const QHash<QString, QString> plain{{"casa", "HOME"}, {"trabajo", "WORK"}, {"movil", "CELL"}, {"iphone", "IPHONE,CELL"}, {"principal", "MAIN"}, {"fax-casa", "HOME,FAX"}, {"fax-trabajo", "WORK,FAX"}, {"buscapersonas", "PAGER"}, {"otro", "OTHER"}};
    static const QHash<QString, QString> named{{"web", "HomePage"}, {"aniversario", "Anniversary"}, {"madre", "Mother"}, {"padre", "Father"}, {"progenitor", "Parent"}, {"hermano", "Brother"}, {"hermana", "Sister"}, {"hijo", "Son"}, {"hija", "Daughter"}, {"descendiente", "Child"}, {"amistad", "Friend"}, {"conyuge", "Spouse"}, {"pareja", "Partner"}, {"asistente", "Assistant"}, {"responsable", "Manager"}, {"otro", "Other"}};
    const QString old = p.group; p.group.clear(); p.params.remove("TYPE"); const bool typed = p.name == "TEL" || p.name == "EMAIL" || p.name == "ADR" || p.name == "URL";
    if (typed && plain.contains(t) && !(p.name == "URL" && t == "otro")) p.params["TYPE"] = plain.value(t); else if (t != def || !typed) { p.group = old.isEmpty() ? freshGroup(c) : old; c.props.append(p); c.props.append({"X-ABLABEL", {}, named.contains(t) ? "_$!<" + named.value(t) + ">!$_" : IcalComp::escape(t), p.group}); return; }
    c.props.append(p);
}
// Una lista de valores con etiqueta: lo que sigue igual conserva sus parámetros; lo demás se escribe de nuevo
static void putList(IcalComp &c, const QStringList &names, const QVariantList &l, const QString &def, const std::function<QString(const QVariantMap &)> &text) {
    const IcalComp was = c; QStringList groups; for (int i = int(c.props.size()) - 1; i >= 0; --i) if (names.contains(c.props[i].name)) { const QString g = c.props[i].group; c.props.removeAt(i); if (!g.isEmpty()) groups << g; } for (const QString &g : std::as_const(groups)) dropGroup(c, g);
    for (const QVariant &v : l) {
        const QVariantMap m = v.toMap(); const QString t = m.value("t").toString(), val = text(m); if (val.isEmpty()) continue; const IcalProp *old = nullptr; for (const IcalProp &p : was.props) if (names.contains(p.name) && p.value == val) { old = &p; break; }
        if (old && label(was, *old, def) == t) { c.props.append(*old); if (!old->group.isEmpty()) for (const IcalProp &p : was.props) if (p.group == old->group && !names.contains(p.name)) c.props.append(p); continue; }
        IcalProp p{names.first(), {}, val, {}}; if (old) p.params = old->params; if (names.first() == "X-ABDATE" || names.first() == "BDAY") if (val.startsWith("1604-")) p.params["X-APPLE-OMIT-YEAR"] = "1604"; put(c, p, t, def);
    }
}
static QString dayOut(const QString &d) { return d.startsWith("--") ? "1604" + d.mid(1) : d; }
void VCard::apply(IcalComp &c, const QVariantMap &m, const QStringList &f, const std::function<QByteArray(const QString &)> &photo) {
    const bool all = f.contains("*"); const auto has = [&](const char *k) { return all || f.contains(QLatin1String(k)); }; const auto s = [&](const char *k) { return m.value(k).toString().trimmed(); };
    if (c.name.isEmpty()) c.name = "VCARD"; if (!c.prop("VERSION")) c.props.prepend({"VERSION", {}, "3.0", {}}); const bool four = c.text("VERSION").startsWith('4'); if (!c.prop("UID")) c.set("UID", s("uid")); if (!c.prop("PRODID")) c.set("PRODID", "-//BC OS//Contactos//ES");
    const auto one = [&](const char *k, const char *n) { if (has(k)) c.setText(QLatin1String(n), m.value(k).toString()); };
    if (m.value("group").toBool()) {
        if (has("name")) { c.setText("FN", s("name")); c.set("N", IcalComp::escape(s("name")) + ";;;;"); }
        c.set(four ? "KIND" : "X-ADDRESSBOOKSERVER-KIND", "group"); if (has("members")) { const QString n = four ? "MEMBER" : "X-ADDRESSBOOKSERVER-MEMBER"; c.drop("MEMBER"); c.drop("X-ADDRESSBOOKSERVER-MEMBER"); for (const QString &u : m.value("members").toStringList()) c.props.append({n, {}, "urn:uuid:" + u, {}}); }
        c.set("REV", QDateTime::currentDateTimeUtc().toString("yyyy-MM-ddTHH:mm:ssZ")); return;
    }
    if (has("first") || has("last") || has("middle") || has("prefix") || has("suffix")) { QStringList n; for (const char *k : {"last", "first", "middle", "prefix", "suffix"}) n << IcalComp::escape(s(k)); c.set("N", n.join(';')); }
    if (const QString d = displayName(m); has("name") || c.text("FN") != d) c.setText("FN", d.isEmpty() ? QStringLiteral("-") : d);
    one("nick", "NICKNAME"); one("job", "TITLE"); one("note", "NOTE");
    if (has("org") || has("dept")) { const QString o = IcalComp::escape(s("org")), d = IcalComp::escape(s("dept")); c.set("ORG", o.isEmpty() && d.isEmpty() ? QString() : d.isEmpty() ? (four ? o : o + ';') : o + ';' + d); }
    if (has("company")) { if (four) c.set("KIND", m.value("company").toBool() ? "org" : ""); else c.set("X-ABSHOWAS", m.value("company").toBool() ? "COMPANY" : ""); }
    const auto val = [](const QVariantMap &x) { return IcalComp::escape(x.value("v").toString().trimmed()); };
    if (has("phones")) putList(c, {"TEL"}, m.value("phones").toList(), "otro", val); if (has("emails")) putList(c, {"EMAIL"}, m.value("emails").toList(), "casa", val);
    if (has("urls")) putList(c, {"URL"}, m.value("urls").toList(), "web", [](const QVariantMap &x) { return x.value("v").toString().trimmed(); }); if (has("related")) putList(c, {"X-ABRELATEDNAMES", "RELATED"}, m.value("related").toList(), "otro", val);
    if (has("dates")) putList(c, {"X-ABDATE", "ANNIVERSARY"}, m.value("dates").toList(), "aniversario", [](const QVariantMap &x) { return dayOut(x.value("v").toString()); });
    if (has("addresses")) putList(c, {"ADR"}, m.value("addresses").toList(), "casa", [](const QVariantMap &x) { QStringList o{"", ""}; for (const char *k : {"street", "city", "state", "zip", "country"}) o << IcalComp::escape(x.value(k).toString().trimmed()); return o.join("").isEmpty() ? QString() : o.join(';'); });
    if (has("social")) {
        const IcalComp was = c; c.drop("X-SOCIALPROFILE"); c.drop("IMPP"); for (const QVariant &v : m.value("social").toList()) { const QVariantMap x = v.toMap(); const QString u = x.value("v").toString().trimmed(), url = x.value("url").toString(), t = x.value("t").toString(); if (u.isEmpty()) continue; const IcalProp *old = nullptr; for (const IcalProp &p : was.props) if ((p.name == "X-SOCIALPROFILE" || p.name == "IMPP") && !url.isEmpty() && p.text().trimmed() == url) old = &p; if (old) c.props.append(*old); else c.props.append({"X-SOCIALPROFILE", {{"TYPE", t}, {"X-USER", u}}, u.contains("://") ? u : "x-apple:" + QString::fromUtf8(QUrl::toPercentEncoding(u)), {}}); }
    }
    if (has("bday")) { const QString d = s("bday"); if (d.isEmpty()) c.drop("BDAY"); else if (d.startsWith("--")) { if (four) c.set("BDAY", "--" + QString(d.mid(2)).remove('-')); else c.set("BDAY", dayOut(d), {{"VALUE", "date"}, {"X-APPLE-OMIT-YEAR", "1604"}}); } else c.set("BDAY", four ? QString(d).remove('-') : d, four ? QMap<QString, QString>() : QMap<QString, QString>{{"VALUE", "date"}}); }
    if (has("photo") && photo) { const QString p = s("photo"); const QByteArray b = p.isEmpty() ? QByteArray() : photo(p); if (b.isEmpty()) { if (p.isEmpty()) c.drop("PHOTO"); } else if (four) c.set("PHOTO", "data:image/jpeg;base64," + QString::fromLatin1(b.toBase64())); else c.set("PHOTO", QString::fromLatin1(b.toBase64()), {{"ENCODING", "b"}, {"TYPE", "JPEG"}}); }
    c.set("REV", QDateTime::currentDateTimeUtc().toString("yyyy-MM-ddTHH:mm:ssZ"));
}
