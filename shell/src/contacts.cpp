#include "contacts.h"
#include "agenda.h"
#include "contactsync.h"
#include "ical.h"
#include "syncutil.h"
#include "vcard.h"
#include <QBuffer>
#include <QClipboard>
#include <QCollator>
#include <QCoreApplication>
#include <QDate>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QPainter>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>
using SyncUtil::rowOf;

Contacts::Contacts(QObject *parent, const QString &dir) : QObject(parent), m_dir(dir.isEmpty() ? JsonStore::dir() : dir), m_it(new JsonStore(m_dir + "/contactos.json", this)), m_bk(new JsonStore(m_dir + "/libretas.json", this)), m_set(new JsonStore(m_dir + "/contactos-ajustes.json", this)) {
    for (JsonStore *s : {m_it, m_bk, m_set}) { s->watch(); connect(s, &JsonStore::changed, this, &Contacts::rebuild); } rebuild();
}
QString Contacts::fold(const QString &t) { const QString d = t.normalized(QString::NormalizationForm_D); QString r; r.reserve(d.size()); for (const QChar c : d) if (c.category() != QChar::Mark_NonSpacing) r += c.toLower(); return r; }
// Las nueve últimas cifras: «+34 600 11 22 33» y «600112233» son el mismo
QString Contacts::phoneKey(const QString &t) { QString d; for (const QChar c : t) if (c.isDigit()) d += QChar('0' + c.digitValue()); return d.size() < 5 ? QString() : d.right(9); }
QVariant Contacts::set(const QString &k) const { return m_set->list().value(0).toMap().value(k); }
void Contacts::put(const QString &k, const QVariant &v) { if (set(k) == v) return; m_set->edit([&](QVariantList &l) { QVariantMap m = l.value(0).toMap(); m["id"] = "ajustes"; m[k] = v; l = {m}; return true; }); rebuild(); }
QString Contacts::me() const { return set("me").toString(); }
QString Contacts::order() const { return set("order").toString() == "nombre" ? QStringLiteral("nombre") : QStringLiteral("apellido"); }
void Contacts::setOrder(const QString &v) { put("order", v); }
QString Contacts::book() const { const QString b = set("book").toString(); return b.isEmpty() || (rowOf(m_bk->list(), b) >= 0 && !readOnly(b)) ? b : QString(); }
void Contacts::setBook(const QString &v) { put("book", v); }
bool Contacts::remote(const QString &b) const { return !b.isEmpty() && rowOf(m_bk->list(), b) >= 0; }
bool Contacts::readOnly(const QString &b) const { const int i = rowOf(m_bk->list(), b); return i >= 0 && m_bk->list()[i].toMap().value("ro").toBool(); }
QString Contacts::photoPath(const QString &n) const { return n.isEmpty() ? QString() : m_dir + "/contactos/fotos/" + QFileInfo(n).fileName(); }
QVariantMap Contacts::raw(const QString &id) const { const int i = rowOf(m_it->list(), id); return i < 0 ? QVariantMap() : m_it->list()[i].toMap(); }
QVariantMap Contacts::get(const QString &id) const {
    QVariantMap m = raw(id); if (m.isEmpty() || m.value("dead").toBool()) return {}; const QString b = m.value("book").toString(); m["ro"] = readOnly(b); m["photo"] = photoPath(m.value("photo").toString()); m["pending"] = m.contains("dirty"); for (const char *k : {"href", "etag", "dirty", "rev", "tries"}) m.remove(k); return m;
}
void Contacts::rebuild() {
    const QString own = me(); const bool byFirst = order() == "nombre"; struct Row { QCollatorSortKey a, b; QVariantMap m; }; QCollator c(QLocale(QLocale::Spanish)); c.setNumericMode(true); c.setCaseSensitivity(Qt::CaseInsensitive); std::vector<Row> l; m_groups.clear(); m_index.clear();
    for (const QVariant &v : m_it->list()) {
        const QVariantMap m = v.toMap(); if (m.value("dead").toBool()) continue; const QString id = m.value("id").toString(), b = m.value("book").toString();
        if (m.value("group").toBool()) { m_groups << QVariantMap{{"id", id}, {"name", m.value("name")}, {"book", remote(b) ? b : QString()}, {"ro", readOnly(b)}, {"uids", m.value("members").toStringList()}}; continue; }
        const QString name = m.value("name").toString(), first = m.value("first").toString(), last = m.value("last").toString(), org = m.value("org").toString(); const bool company = m.value("company").toBool() || (first.isEmpty() && last.isEmpty()); QString mail, phone, find = fold(name + ' ' + m.value("nick").toString() + ' ' + org + ' ' + m.value("job").toString());
        for (const QVariant &e : m.value("emails").toList()) { const QString x = e.toMap().value("v").toString(); if (mail.isEmpty()) mail = x; find += ' ' + x.toLower(); if (const QString k = x.toLower(); !m_index.contains(k)) m_index[k] = id; }
        for (const QVariant &e : m.value("phones").toList()) { const QString x = e.toMap().value("v").toString(), k = phoneKey(x); if (phone.isEmpty()) phone = x; QString d; for (const QChar ch : x) if (ch.isDigit()) d += ch; find += ' ' + d; if (!k.isEmpty() && !m_index.contains(k)) m_index[k] = id; }
        const QString key = company ? name : byFirst ? (first + ' ' + last).trimmed() : last.isEmpty() ? first : last + ' ' + first; const QChar ch = fold(key.trimmed()).trimmed().isEmpty() ? QChar('#') : fold(key.trimmed()).at(0).toUpper(); const QString letter = ch.isLetter() ? QString(key.trimmed().at(0) == u'ñ' || key.trimmed().at(0) == u'Ñ' ? QChar(u'Ñ') : ch) : QStringLiteral("#");
        l.push_back({c.sortKey((ch.isLetter() ? "a" : "z") + key), c.sortKey(name), {{"id", id}, {"uid", m.value("uid")}, {"name", name.isEmpty() ? tr("Sin nombre") : name}, {"first", company ? QString() : first}, {"last", company ? QString() : last}, {"letter", letter}, {"sub", company ? QString() : org}, {"photo", photoPath(m.value("photo").toString())}, {"mail", mail}, {"phone", phone}, {"book", remote(b) ? b : QString()}, {"company", company}, {"find", find}, {"mine", id == own}}});
    }
    std::stable_sort(l.begin(), l.end(), [](const Row &a, const Row &b) { const int d = a.a.compare(b.a); return d ? d < 0 : a.b < b.b; }); m_rows.clear(); m_rows.reserve(qsizetype(l.size())); for (const Row &r : l) m_rows << r.m;
    std::stable_sort(m_groups.begin(), m_groups.end(), [&](const QVariant &a, const QVariant &b) { return c.compare(a.toMap().value("name").toString(), b.toMap().value("name").toString()) < 0; });
    m_shown.clear(); m_shown << QVariantMap{{"id", ""}, {"name", tr("En este equipo")}, {"account", ""}, {"ro", false}}; for (const QVariant &v : m_bk->list()) { const QVariantMap b = v.toMap(); m_shown << QVariantMap{{"id", b.value("id")}, {"name", b.value("name")}, {"account", b.value("account")}, {"ro", b.value("ro")}}; }
    ++m_rev; emit changed();
}
void Contacts::write(const std::function<bool(QVariantList &)> &f) { bool up = false; m_it->edit([&](QVariantList &l) { if (!f(l)) return false; for (const QVariant &v : std::as_const(l)) if (v.toMap().contains("dirty") || v.toMap().contains("dead")) { up = true; break; } return true; }); rebuild(); if (up) SyncKick::instance()->soon(); }
void Contacts::mark(QVariantMap &m, const QStringList &f) const { if (!remote(m.value("book").toString())) { for (const char *k : {"dirty", "rev", "tries"}) m.remove(k); return; } QStringList d = m.value("dirty").toStringList(); if (!d.contains("*")) for (const QString &k : f) if (!d.contains(k)) d << k; m["dirty"] = d; m["rev"] = m.value("rev").toInt() + 1; m.remove("tries"); }
QString Contacts::save(const QVariantMap &in) {
    QVariantMap m = in; for (const char *k : {"ro", "pending", "mine"}) m.remove(k); if (m.contains("photo")) m["photo"] = QFileInfo(m.value("photo").toString()).fileName(); for (const char *k : {"phones", "emails", "urls", "dates", "related", "social", "addresses"}) if (m.contains(k)) { QVariantList l = m.value(k).toList(); l.removeIf([](const QVariant &v) { const QVariantMap x = v.toMap(); for (auto i = x.cbegin(); i != x.cend(); ++i) if (i.key() != "t" && !i.value().toString().trimmed().isEmpty()) return false; return true; }); m[k] = l; }
    if (!m.value("group").toBool()) m["name"] = VCard::displayName(m); QString id = m.value("id").toString();
    write([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) { if (id.isEmpty()) id = JsonStore::newId(); m["id"] = id; if (m.value("uid").toString().isEmpty()) m["uid"] = Ical::uid(); if (!m.contains("book")) m["book"] = book(); if (readOnly(m.value("book").toString())) m["book"] = QString(); for (const QString &k : VCard::fields()) if (m.contains(k) && (m.value(k).toString().isEmpty() && m.value(k).toList().isEmpty())) m.remove(k); mark(m, {"*"}); l << m; return true; }
        QVariantMap o = l[i].toMap(); if (readOnly(o.value("book").toString())) return false; QStringList d; for (const QString &k : VCard::fields()) { if (!m.contains(k)) continue; const QVariant a = o.value(k), b = m.value(k); const bool none = b.toString().isEmpty() && b.toList().isEmpty() && !b.toBool(); if (a == b || (none && !o.contains(k))) continue; d << k; if (none) o.remove(k); else o[k] = b; } if (d.isEmpty()) return false; mark(o, d); l[i] = o; return true;
    });
    return id;
}
void Contacts::remove(const QStringList &ids) {
    QVariantList was; QStringList uids; write([&](QVariantList &l) {
        for (int i = int(l.size()) - 1; i >= 0; --i) { QVariantMap m = l[i].toMap(); if (!ids.contains(m.value("id").toString()) || readOnly(m.value("book").toString())) continue; was << m; uids << m.value("uid").toString(); if (remote(m.value("book").toString()) && m.contains("href")) { m["dead"] = true; l[i] = m; } else l.removeAt(i); } return !was.isEmpty();
    });
    if (was.isEmpty()) return; m_last = was; emit undoChanged(); if (ids.contains(me())) put("me", QString());
}
void Contacts::undo() {
    const QVariantList back = m_last; m_last.clear(); emit undoChanged(); if (back.isEmpty()) return;
    write([&](QVariantList &l) { for (const QVariant &v : back) { QVariantMap m = v.toMap(); const int i = rowOf(l, m.value("id").toString()); if (i >= 0) { l[i] = m; continue; } for (const char *k : {"href", "etag", "dirty", "rev", "tries", "dead"}) m.remove(k); if (!remote(m.value("book").toString())) m["book"] = QString(); mark(m, {"*"}); l << m; } return true; });
}
void Contacts::setMe(const QString &id) { put("me", id); }
QString Contacts::newGroup(const QString &name, const QString &b) { return save({{"group", true}, {"name", name.trimmed()}, {"book", b}, {"members", QStringList()}}); }
void Contacts::renameGroup(const QString &id, const QString &name) { if (!name.trimmed().isEmpty()) write([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; QVariantMap m = l[i].toMap(); m["name"] = name.trimmed(); mark(m, {"name"}); l[i] = m; return true; }); }
void Contacts::addTo(const QString &group, const QStringList &ids) {
    write([&](QVariantList &l) { const int g = rowOf(l, group); if (g < 0) return false; QVariantMap m = l[g].toMap(); QStringList u = m.value("members").toStringList(); const auto n = u.size(); for (const QString &id : ids) { const int i = rowOf(l, id); if (i < 0) continue; const QVariantMap c = l[i].toMap(); if (const QString x = c.value("uid").toString(); c.value("book").toString() == m.value("book").toString() && !u.contains(x)) u << x; } if (u.size() == n) return false; m["members"] = u; mark(m, {"members"}); l[g] = m; return true; });
}
void Contacts::takeFrom(const QString &group, const QStringList &ids) { write([&](QVariantList &l) { const int g = rowOf(l, group); if (g < 0) return false; QVariantMap m = l[g].toMap(); QStringList u = m.value("members").toStringList(); const auto n = u.size(); for (const QString &id : ids) if (const int i = rowOf(l, id); i >= 0) u.removeAll(l[i].toMap().value("uid").toString()); if (u.size() == n) return false; m["members"] = u; mark(m, {"members"}); l[g] = m; return true; }); }

// ---- Fotos, archivos y códigos --------------------------------------------------------------------------------------------
QString Contacts::photoFrom(const QString &p) const {
    QImageReader r(p.startsWith("file:") ? QUrl(p).toLocalFile() : p); r.setAutoTransform(true); QImage i = r.read(); if (i.isNull()) return {}; const int s = qMin(i.width(), i.height()); i = i.copy((i.width() - s) / 2, (i.height() - s) / (i.height() > i.width() ? 3 : 2), s, s); if (s > 512) i = i.scaled(512, 512, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    QImage flat(i.size(), QImage::Format_RGB32); flat.fill(Qt::white); { QPainter pa(&flat); pa.drawImage(0, 0, i); } QByteArray b; QBuffer o(&b); o.open(QIODevice::WriteOnly); flat.save(&o, "JPG", 92); return photoPath(ContactSync::keepPhoto(m_dir, b));
}
QVariantMap Contacts::bring(const QString &p) {
    QFile f(p.startsWith("file:") ? QUrl(p).toLocalFile() : p); if (!f.open(QIODevice::ReadOnly) || f.size() > 200000000) return {{"added", 0}, {"updated", 0}, {"error", true}}; const QList<IcalComp> cards = VCard::split(f.readAll()); int added = 0, updated = 0; const QString b = book(); QStringList ids;
    write([&](QVariantList &l) {
        QHash<QString, int> at; for (int i = 0; i < l.size(); ++i) { const QVariantMap m = l[i].toMap(); if (!m.value("dead").toBool()) at[m.value("uid").toString()] = i; }
        for (const IcalComp &c : cards) {
            QVariantMap m = VCard::read(c, [this](const QByteArray &x) { return ContactSync::keepPhoto(m_dir, x); }); if (m.value("name").toString().isEmpty()) continue; const int i = m.value("uid").toString().isEmpty() ? -1 : at.value(m.value("uid").toString(), -1);
            if (i >= 0) { QVariantMap o = l[i].toMap(); QStringList d; for (const QString &k : VCard::fields()) if (m.contains(k) && o.value(k) != m.value(k)) { o[k] = m.value(k); d << k; } if (!d.isEmpty() && !readOnly(o.value("book").toString())) { mark(o, d); l[i] = o; ++updated; } ids << o.value("id").toString(); continue; }
            if (m.value("uid").toString().isEmpty()) m["uid"] = Ical::uid(); m["id"] = JsonStore::newId(); m["book"] = b; mark(m, {"*"}); at[m.value("uid").toString()] = int(l.size()); l << m; ids << m.value("id").toString(); ++added;
        }
        return added + updated > 0;
    });
    return {{"added", added}, {"updated", updated}, {"error", cards.isEmpty()}, {"ids", ids}};
}
bool Contacts::take(const QStringList &ids, const QString &p) const {
    QByteArray o; for (const QString &id : ids) { const QVariantMap m = raw(id); if (m.isEmpty()) continue; IcalComp c; VCard::apply(c, m, {"*"}, [this](const QString &n) { QFile f(photoPath(n)); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }); o += c.toBytes(); }
    QSaveFile f(p.startsWith("file:") ? QUrl(p).toLocalFile() : p); return !o.isEmpty() && f.open(QIODevice::WriteOnly) && f.write(o) == o.size() && f.commit();
}
QString Contacts::card(const QString &id) const {
    const QVariantMap m = raw(id); if (m.isEmpty()) return {}; const auto e = [](const QString &t) { return IcalComp::escape(t.simplified()); }; QString o = "BEGIN:VCARD\nVERSION:3.0\nN:" + e(m.value("last").toString()) + ';' + e(m.value("first").toString()) + ";;;\nFN:" + e(m.value("name").toString()) + '\n';
    if (const QString g = m.value("org").toString(); !g.isEmpty()) o += "ORG:" + e(g) + '\n'; int n = 0; for (const QVariant &v : m.value("phones").toList()) if (n++ < 3) o += "TEL:" + e(v.toMap().value("v").toString()) + '\n'; n = 0; for (const QVariant &v : m.value("emails").toList()) if (n++ < 3) o += "EMAIL:" + e(v.toMap().value("v").toString()) + '\n'; return o + "END:VCARD";
}

// ---- Repetidos, buscar por correo y cumpleaños --------------------------------------------------------------------------------
QVariantList Contacts::repeated() const {
    // El mismo nombre, o el mismo correo o teléfono con un nombre compatible, dentro de la misma libreta
    QHash<QString, QStringList> by; QHash<QString, QString> name; for (const QVariant &v : m_it->list()) { const QVariantMap m = v.toMap(); if (m.value("group").toBool() || m.value("dead").toBool() || readOnly(m.value("book").toString())) continue; const QString id = m.value("id").toString(), b = m.value("book").toString() + '|', n = fold(m.value("name").toString()).simplified(); name[id] = n; if (n.contains(' ') || m.value("company").toBool()) by[b + n] << id; for (const QVariant &e : m.value("emails").toList()) by[b + n.section(' ', 0, 0) + '|' + e.toMap().value("v").toString().toLower()] << id; for (const QVariant &e : m.value("phones").toList()) if (const QString k = phoneKey(e.toMap().value("v").toString()); !k.isEmpty()) by[b + n.section(' ', 0, 0) + '|' + k] << id; }
    QHash<QString, QString> up; const std::function<QString(const QString &)> root = [&](const QString &x) { const QString p = up.value(x, x); if (p == x) return x; const QString r = root(p); up[x] = r; return r; }; for (const QStringList &l : std::as_const(by)) for (int i = 1; i < l.size(); ++i) if (const QString a = root(l[0]), b = root(l[i]); a != b) up[b] = a;
    QHash<QString, QStringList> sets; for (const QVariant &v : m_rows) { const QString id = v.toMap().value("id").toString(); if (name.contains(id)) sets[root(id)] << id; } QVariantList o; for (const QVariant &v : m_rows) if (const QString id = v.toMap().value("id").toString(); name.contains(id)) if (const QStringList l = sets.take(root(id)); l.size() > 1) o << QVariant(l); return o;
}
QString Contacts::unite(const QStringList &ids) {
    if (ids.size() < 2) return ids.value(0); QVariantMap a = raw(ids[0]); for (const QString &id : ids.mid(1)) {
        const QVariantMap b = raw(id); for (const QString &k : VCard::fields()) { if (!b.contains(k) || k == "name") continue; if (QStringList{"phones", "emails", "urls", "dates", "related", "social", "addresses"}.contains(k)) { QVariantList l = a.value(k).toList(); QSet<QString> had; const auto key = [&](const QVariantMap &m) { const QString v = m.value("v").toString(); return k == "phones" && !phoneKey(v).isEmpty() ? phoneKey(v) : k == "addresses" ? fold(m.value("street").toString() + m.value("zip").toString()) : v.toLower(); }; for (const QVariant &v : std::as_const(l)) had << key(v.toMap()); for (const QVariant &v : b.value(k).toList()) if (!had.contains(key(v.toMap()))) { had << key(v.toMap()); l << v; } a[k] = l; } else if (k == "note" && !a.value(k).toString().isEmpty() && a.value(k) != b.value(k)) a[k] = a.value(k).toString() + "\n\n" + b.value(k).toString(); else if (a.value(k).toString().isEmpty()) a[k] = b.value(k); }
    }
    const QString own = me(); QStringList in; for (const QVariant &g : std::as_const(m_groups)) for (const QString &id : ids.mid(1)) if (g.toMap().value("uids").toStringList().contains(raw(id).value("uid").toString())) in << g.toMap().value("id").toString(); save(a); for (const QString &g : std::as_const(in)) addTo(g, {ids[0]}); remove(ids.mid(1)); if (ids.mid(1).contains(own)) setMe(ids[0]); return ids[0];
}
QVariantMap Contacts::who(const QString &t) const { QString id = m_index.value(t.trimmed().toLower()); if (id.isEmpty() && !t.contains('@')) id = m_index.value(phoneKey(t)); if (id.isEmpty()) return {}; const QVariantMap m = raw(id); return {{"id", id}, {"name", m.value("name")}, {"photo", photoPath(m.value("photo").toString())}}; }
QVariantList Contacts::birthdays(const QString &from, int days) const {
    const QDate a = QDate::fromString(from, Qt::ISODate); QVariantList o; if (!a.isValid()) return o; for (const QVariant &v : m_it->list()) { const QVariantMap m = v.toMap(); const QString b = m.value("bday").toString(); if (b.isEmpty() || m.value("dead").toBool()) continue; const int mm = b.section('-', -2, -2).toInt(), dd = b.section('-', -1).toInt(), y = b.startsWith("--") ? 0 : b.left(4).toInt(); for (int yy = a.year(); yy <= a.addDays(days).year(); ++yy) { QDate d(yy, mm, dd); if (!d.isValid() && mm == 2 && dd == 29) d = QDate(yy, 2, 28); if (d.isValid() && d >= a && d < a.addDays(days) && (!y || yy >= y)) o << QVariantMap{{"id", m.value("id")}, {"name", m.value("name")}, {"date", d.toString(Qt::ISODate)}, {"age", y ? yy - y : 0}}; } }
    std::sort(o.begin(), o.end(), [](const QVariant &x, const QVariant &y) { return x.toMap().value("date").toString() < y.toMap().value("date").toString(); }); return o;
}
void Contacts::choose(const QString &token) {
    const bool card = token == "tarjetas", save = token.startsWith("guardar:"); QJsonObject r{{"mode", save ? "save" : "open"}, {"title", save ? tr("Exportar contactos") : card ? tr("Elige un archivo de contactos") : tr("Elige una foto")}, {"folder", QStandardPaths::writableLocation(card || save ? QStandardPaths::DocumentsLocation : QStandardPaths::PicturesLocation)}}; if (save) r["name"] = token.mid(8) + ".vcf"; else r["filters"] = QJsonArray{QJsonObject{{"name", card ? tr("Tarjetas de contacto") : tr("Imágenes")}, {"globs", card ? QJsonArray{"*.vcf", "*.vcard"} : QJsonArray{"*.png", "*.jpg", "*.jpeg", "*.webp"}}}};
    auto *p = new QProcess(this); connect(p, &QProcess::finished, this, [this, p, token](int code, QProcess::ExitStatus) { QString f; for (const QString &x : QString::fromUtf8(p->readAllStandardOutput()).split('\n')) if (x.startsWith("file://") && f.isEmpty()) f = QUrl(x.trimmed()).toLocalFile(); p->deleteLater(); if (code == 0 && !f.isEmpty()) emit chosen(token, f); });
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(r).toJson(QJsonDocument::Compact))});
}
void Contacts::copy(const QString &t) { QGuiApplication::clipboard()->setText(t); }
