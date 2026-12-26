#include "agenda.h"
#include "bclocale.h"
#include "ical.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QLockFile>
#include <QProcess>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QStandardPaths>
#include <algorithm>
#include <cmath>

// ---- Archivo compartido -----------------------------------------------------------------------------------------
QString JsonStore::dir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc"; }
QString JsonStore::newId() {
    static const char abc[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    QString s; for (int i = 0; i < 12; ++i) s += QLatin1Char(abc[QRandomGenerator::global()->bounded(36)]);
    return s;
}
JsonStore::JsonStore(const QString &file, QObject *parent) : QObject(parent), m_file(file) { reload(); }
QByteArray JsonStore::stamp() const {
    const QFileInfo f(m_file);
    return f.exists() ? QByteArray::number(f.lastModified().toMSecsSinceEpoch()) + ':' + QByteArray::number(f.size()) : QByteArray("-");
}
static QVariantList readList(const QString &file) {
    QFile f(file); if (!f.open(QIODevice::ReadOnly)) return {};
    QVariantList l = QJsonDocument::fromJson(f.readAll()).array().toVariantList();
    // Los identificadores antiguos eran números: ahora son siempre texto
    for (QVariant &v : l) { QVariantMap m = v.toMap(); const QVariant id = m.value("id"); if (id.metaType().id() != QMetaType::QString) { m["id"] = QString::number(id.toLongLong()); v = m; } }
    return l;
}
bool JsonStore::reload() {
    const QByteArray s = stamp(); if (s == m_stamp) return false;
    m_stamp = s; const QVariantList l = readList(m_file);
    if (l == m_list) return false;
    m_list = l; return true;
}
bool JsonStore::edit(const std::function<bool(QVariantList &)> &change) {
    QDir().mkpath(QFileInfo(m_file).absolutePath());
    QLockFile lock(m_file + ".lock"); lock.setStaleLockTime(10000);
    if (!lock.tryLock(4000)) return false;
    QVariantList l = QFile::exists(m_file) ? readList(m_file) : m_list;
    if (!change(l)) return false;
    QSaveFile f(m_file); if (!f.open(QIODevice::WriteOnly)) return false;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(QJsonDocument(QJsonArray::fromVariantList(l)).toJson(QJsonDocument::Compact));
    if (!f.commit()) return false;
    m_list = l; m_stamp = stamp();
    return true;
}
void JsonStore::watch() {
    if (m_watch) return;
    const QString d = QFileInfo(m_file).absolutePath(); QDir().mkpath(d);
    m_watch = new QFileSystemWatcher(this); m_watch->addPath(d); if (QFile::exists(m_file)) m_watch->addPath(m_file);
    // Solo avisa si el contenido ha cambiado de verdad: la carpeta la tocan otras apps y cada aviso rehace los widgets
    const auto again = [this] { if (QFile::exists(m_file) && !m_watch->files().contains(m_file)) m_watch->addPath(m_file); if (reload()) emit changed(); };
    connect(m_watch, &QFileSystemWatcher::fileChanged, this, again);
    connect(m_watch, &QFileSystemWatcher::directoryChanged, this, again);
}

// ---- Sincronizar después de un cambio -----------------------------------------------------------------------------
QString SyncKick::helper() {
    const QString e = qEnvironmentVariable("BC_CUENTAS"); if (!e.isEmpty()) return e;
    const QString own = QCoreApplication::applicationDirPath() + "/bc-cuentas";
    return QFile::exists(own) ? own : QStringLiteral("/usr/lib/bc/bc-cuentas");
}
SyncKick *SyncKick::instance() { static SyncKick *k = new SyncKick(QCoreApplication::instance()); return k; }
SyncKick::SyncKick(QObject *parent) : QObject(parent) {
    m_t.setSingleShot(true); m_t.setInterval(1500);
    connect(&m_t, &QTimer::timeout, this, &SyncKick::now);
    connect(qApp, &QCoreApplication::aboutToQuit, this, [this] { if (m_t.isActive()) now(); });
}
void SyncKick::soon() { m_t.start(); }
void SyncKick::now() { m_t.stop(); if (QFile::exists(helper())) QProcess::startDetached(helper(), {"sincroniza"}); }

// ---- Calendario ---------------------------------------------------------------------------------------------------
const QStringList &Agenda::fields() {
    static const QStringList f{"title", "date", "time", "dur", "days", "color", "place", "notes", "url", "alarms", "rrule", "ex", "over", "tz"};
    return f;
}
static void mark(QVariantMap &m, const QStringList &names) {
    QStringList d = m.value("dirty").toStringList();
    if (!d.contains("*")) for (const QString &n : names) if (!d.contains(n)) d << n;
    m["dirty"] = d; m["rev"] = m.value("rev").toInt() + 1;
}
static int rowOf(const QVariantList &l, const QString &id) { for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("id").toString() == id) return i; return -1; }
static QVariantMap mapOf(const QVariantList &l, const QString &id) { const int i = rowOf(l, id); return i < 0 ? QVariantMap() : l[i].toMap(); }
static const QString kDay = QStringLiteral("yyyy-MM-dd");

Agenda::Agenda(QObject *parent, const QString &dir) : QObject(parent), m_dir(dir.isEmpty() ? JsonStore::dir() : dir) {
    m_alarm.setSingleShot(true); connect(&m_alarm, &QTimer::timeout, this, &Agenda::checkAlarms);
}
// Los archivos se leen la primera vez que alguien pregunta: las apps que no usan el calendario no lo cargan
void Agenda::ready() {
    if (m_ev) return;
    m_ev = new JsonStore(m_dir + "/calendario.json", this);
    m_cal = new JsonStore(m_dir + "/calendarios.json", this);
    // El archivo de calendarios de antes era {lista, festivos}
    if (m_cal->list().isEmpty()) {
        QFile f(m_cal->file()); QJsonObject o; if (f.open(QIODevice::ReadOnly)) o = QJsonDocument::fromJson(f.readAll()).object();
        QVariantList l = o.value("lista").toArray().toVariantList();
        if (l.isEmpty()) l = {QVariantMap{{"id", "casa"}, {"name", tr("Casa")}, {"color", "#1D85FF"}, {"on", true}}, QVariantMap{{"id", "trabajo"}, {"name", tr("Trabajo")}, {"color", "#63DA38"}, {"on", true}},
                              QVariantMap{{"id", "estudio"}, {"name", tr("Estudio")}, {"color", "#FF9F0A"}, {"on", true}}, QVariantMap{{"id", "familia"}, {"name", tr("Familia")}, {"color", "#BF5AF2"}, {"on", true}}};
        l.append(QVariantMap{{"id", "festivos"}, {"name", tr("Festivos de España")}, {"color", "#FF6961"}, {"on", o.value("festivos").toBool(true)}, {"kind", "festivos"}});
        m_cal->edit([&](QVariantList &now) { now = l; return true; });
        // El color de un evento solo se guarda si es suyo, no el del calendario
        m_ev->edit([&](QVariantList &ev) {
            bool any = false;
            for (QVariant &v : ev) { QVariantMap m = v.toMap(); const QString c = m.value("cal").toString(); if (c.isEmpty()) m["cal"] = "casa";
                if (m.value("color").toString().compare(mapOf(l, m.value("cal").toString()).value("color").toString(), Qt::CaseInsensitive) == 0) m.remove("color");
                if (m != v.toMap()) { v = m; any = true; } }
            return any;
        });
    }
    connect(m_ev, &JsonStore::changed, this, [this] { after(true); });
    connect(m_cal, &JsonStore::changed, this, [this] { after(true); });
    m_people = new JsonStore(m_dir + "/contactos.json", this); connect(m_people, &JsonStore::changed, this, [this] { births(); after(true); });
    m_ev->watch(); m_cal->watch(); m_people->watch(); births();
    rebuild();
}
static QDateTime startOf(const QVariantMap &e) {
    const QDate d = QDate::fromString(e.value("date").toString(), kDay); const QString t = e.value("time").toString();
    if (t.isEmpty()) return QDateTime(d, QTime(0, 0), Qt::UTC);
    const QString tz = e.value("tz").toString();
    return QDateTime(d, QTime::fromString(t, "HH:mm"), tz.isEmpty() ? Ical::systemZone() : IcalTime::zone(tz));
}
// Último día que toca un evento con hora que empieza en «s» (local) y dura «dur» minutos
static int touched(const QDateTime &s, int dur) { const QDateTime e = s.addSecs(qMax(0, dur * 60 - 1)); return int(s.date().daysTo(e.date())) + 1; }
void Agenda::rebuild() {
    m_index.clear(); m_calRow.clear();
    for (int i = 0; i < m_cal->list().size(); ++i) m_calRow.insert(m_cal->list()[i].toMap().value("id").toString(), i);
    const QVariantList &l = m_ev->list(); m_index.reserve(l.size());
    for (int i = 0; i < l.size(); ++i) {
        const QVariantMap e = l[i].toMap(); if (e.value("dead").toBool() || e.value("off").toBool()) continue;
        Ev x; x.row = i; x.start = startOf(e); if (!x.start.date().isValid()) continue;
        x.allDay = e.value("time").toString().isEmpty(); x.days = qMax(1, e.value("days").toInt()); x.dur = e.contains("dur") ? e.value("dur").toInt() : 60; x.repeats = !e.value("rrule").toString().isEmpty();
        const QDateTime loc = x.allDay ? x.start : x.start.toLocalTime(); const QDate d = loc.date(); const int n = x.allDay ? x.days : touched(loc, x.dur);
        x.from = d.toString(kDay); x.to = d.addDays(n - 1).toString(kDay);
        m_index.append(x);
    }
    ++m_rev;
}
void Agenda::after(bool wrote) { if (!wrote) return; rebuild(); emit changed(); if (m_seen.isValid()) checkAlarms(); }

QVariantList Agenda::calendars() {
    ready(); QVariantList o;
    for (const QVariant &v : m_cal->list()) { const QVariantMap c = v.toMap(); if (!c.value("dead").toBool() && c.value("kind") != "festivos" && c.value("kind") != "cumples" && !c.value("hidden").toBool()) o << c; }
    return o;
}
QVariantMap Agenda::calendar(const QString &id) { ready(); const int i = m_calRow.value(id, -1); return i < 0 ? QVariantMap() : m_cal->list()[i].toMap(); }
bool Agenda::festivos() { return calendar("festivos").value("on", true).toBool(); }
void Agenda::setFestivos(bool on) { setFixed("festivos", tr("Festivos de España"), "#FF6961", on); }
bool Agenda::cumples() { return calendar("cumples").value("on", true).toBool(); }
void Agenda::setCumples(bool on) { setFixed("cumples", tr("Cumpleaños"), "#64A9F5", on); }
// Los calendarios que no guardan eventos (festivos y cumpleaños): solo si se ven o no
void Agenda::setFixed(const QString &id, const QString &name, const QString &color, bool on) {
    ready(); after(m_cal->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); QVariantMap m = i < 0 ? QVariantMap{{"id", id}, {"name", name}, {"color", color}, {"kind", id}} : l[i].toMap();
        m["on"] = on; if (i < 0) l << m; else l[i] = m; return true; }));
}
void Agenda::births() {
    m_births.clear();
    for (const QVariant &v : m_people->list()) {      // bday: «1990-05-17» o, sin año, «--05-17»
        const QVariantMap m = v.toMap(); const QString b = m.value("bday").toString(); if (b.isEmpty() || m.value("dead").toBool() || m.value("group").toBool()) continue;
        const bool bare = b.startsWith("--"); const QDate d = QDate::fromString(bare ? "2000" + b.mid(1) : b.left(10), kDay); if (d.isValid()) m_births << Birth{m.value("id").toString(), m.value("name").toString(), bare ? 0 : d.year(), d.month(), d.day()};
    }
}

QVariantMap Agenda::occurrence(const QVariantMap &e, const QString &key, const QDateTime &start, const QVariantMap &over) const {
    QVariantMap o; const int c = m_calRow.value(e.value("cal").toString(), -1); const QVariantMap cal = c < 0 ? QVariantMap() : m_cal->list()[c].toMap();
    for (const char *k : {"id", "cal", "title", "place", "notes", "url", "alarms", "rrule", "guests", "color", "tz", "organizer"}) if (e.contains(k)) o[k] = e.value(k);
    int dur = e.contains("dur") ? e.value("dur").toInt() : 60, days = qMax(1, e.value("days").toInt());
    QDateTime s = start; bool allDay = e.value("time").toString().isEmpty();
    if (!over.isEmpty()) {
        for (auto it = over.cbegin(); it != over.cend(); ++it) if (it.key() != "date" && it.key() != "time") o[it.key()] = it.value();
        QVariantMap m = e; m["date"] = over.value("date", start.date().toString(kDay)); m["time"] = over.value("time", e.value("time")); if (over.contains("tz")) m["tz"] = over.value("tz");
        s = startOf(m); allDay = m.value("time").toString().isEmpty(); dur = over.value("dur", dur).toInt(); days = qMax(1, over.value("days", days).toInt());
    }
    const QDateTime loc = allDay ? s : s.toLocalTime();
    o["occ"] = key; o["date"] = loc.date().toString(kDay); o["time"] = allDay ? QString() : loc.time().toString("HH:mm"); o["dur"] = dur;
    o["days"] = allDay ? days : touched(loc, dur); o["repeats"] = !key.isEmpty();
    if (o.value("color").toString().isEmpty()) o["color"] = cal.value("color", "#1D85FF");
    o["readOnly"] = cal.value("ro").toBool() || e.value("ro").toBool(); o["pending"] = !e.value("dirty").toStringList().isEmpty();
    return o;
}
bool Agenda::overlaps(const QString &fromA, int days, const QString &a, const QString &b) {
    if (fromA > b) return false;
    return days <= 1 ? fromA >= a : QDate::fromString(fromA, kDay).addDays(days - 1).toString(kDay) >= a;
}
static bool before(const QVariant &a, const QVariant &b) {
    const QVariantMap x = a.toMap(), y = b.toMap(); const int c = x.value("date").toString().compare(y.value("date").toString()); if (c) return c < 0;
    const int d = x.value("time").toString().compare(y.value("time").toString()); return d ? d < 0 : x.value("title").toString().localeAwareCompare(y.value("title").toString()) < 0;
}
// Festivos nacionales (calculados: el Viernes Santo depende de la Pascua)
QVariantList Agenda::holidays(int y) {
    static QHash<int, QVariantList> cache; const auto hit = cache.constFind(y); if (hit != cache.cend()) return *hit;
    const int a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4,
              l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451, mo = (h + l - 7 * m + 114) / 31, da = (h + l - 7 * m + 114) % 31 + 1;
    QVariantList o; const auto put = [&](const QDate &day, const QString &name) { const QString s = day.toString(kDay); o << QVariantMap{{"id", "f" + s}, {"occ", ""}, {"cal", "festivos"}, {"title", name}, {"date", s}, {"time", ""}, {"dur", 0}, {"days", 1}, {"color", "#FF6961"}, {"readOnly", true}, {"repeats", false}}; };
    put(QDate(y, 1, 1), tr("Año Nuevo")); put(QDate(y, 1, 6), tr("Reyes")); put(QDate(y, mo, da).addDays(-2), tr("Viernes Santo")); put(QDate(y, 5, 1), tr("Día del Trabajador")); put(QDate(y, 8, 15), tr("Asunción"));
    put(QDate(y, 10, 12), tr("Fiesta Nacional")); put(QDate(y, 11, 1), tr("Todos los Santos")); put(QDate(y, 12, 6), tr("Constitución")); put(QDate(y, 12, 8), tr("Inmaculada")); put(QDate(y, 12, 25), tr("Navidad"));
    return cache[y] = o;
}
QVariantList Agenda::range(const QString &a, const QString &b, bool all) {
    ready(); QVariantList out; const QDate da = QDate::fromString(a, kDay), db = QDate::fromString(b, kDay); if (!da.isValid() || !db.isValid()) return out;
    for (const Ev &x : std::as_const(m_index)) {
        if (!x.repeats && (x.from > b || x.to < a)) continue;
        if (x.repeats && x.from > b) continue;
        const QVariantMap e = m_ev->list()[x.row].toMap();
        const int c = m_calRow.value(e.value("cal").toString(), -1);
        if (!all && c >= 0 && !m_cal->list()[c].toMap().value("on", true).toBool()) continue;
        if (!x.repeats) { out << occurrence(e, {}, x.start, {}); continue; }
        const QStringList ex = e.value("ex").toStringList(); const QVariantMap over = e.value("over").toMap();
        const int span = x.allDay ? x.days : int(x.from.isEmpty() ? 1 : QDate::fromString(x.from, kDay).daysTo(QDate::fromString(x.to, kDay)) + 1);
        const auto edge = [&](const QDate &d, const QTime &t) { return x.allDay ? QDateTime(d, t, Qt::UTC) : QDateTime(d, t, Ical::systemZone()); };
        const Rrule r = Rrule::parse(e.value("rrule").toString());
        for (const QDateTime &s : r.expand(x.start, edge(da.addDays(1 - span), QTime(0, 0)), edge(db, QTime(23, 59, 59)), x.allDay)) {
            const QString key = s.date().toString(kDay);
            if (ex.contains(key) || over.contains(key)) continue;
            out << occurrence(e, key, s, {});
        }
        for (auto it = over.cbegin(); it != over.cend(); ++it) {
            const QVariantMap o = it.value().toMap(); if (o.value("dead").toBool() || ex.contains(it.key())) continue;
            const QVariantMap m = occurrence(e, it.key(), QDateTime(QDate::fromString(it.key(), kDay), x.start.time(), x.start.timeZone()), o);
            if (overlaps(m.value("date").toString(), m.value("days").toInt(), a, b)) out << m;
        }
    }
    if (festivos() || all) for (int y = da.year(); y <= db.year() && y < da.year() + 60; ++y) for (const QVariant &v : holidays(y)) { const QString d = v.toMap().value("date").toString(); if (d >= a && d <= b) out << v; }
    if (!m_births.isEmpty() && (cumples() || all)) for (int y = da.year(); y <= db.year() && y < da.year() + 60; ++y) for (const Birth &x : std::as_const(m_births)) {
        const QString d = QDate(y, x.month, x.month == 2 && x.day == 29 && !QDate::isLeapYear(y) ? 28 : x.day).toString(kDay); if (d < a || d > b || (x.year && y < x.year)) continue;
        out << QVariantMap{{"id", "cumple:" + x.id}, {"occ", d}, {"cal", "cumples"}, {"title", x.year && y > x.year ? tr("Cumpleaños de %1 (%2)").arg(x.name, QString::number(y - x.year)) : tr("Cumpleaños de %1").arg(x.name)}, {"date", d}, {"time", ""}, {"dur", 0}, {"days", 1}, {"color", "#64A9F5"}, {"readOnly", true}, {"repeats", false}, {"who", x.id}, {"name", x.name}};
    }
    std::sort(out.begin(), out.end(), before);
    return out;
}
QVariantList Agenda::today(const QDateTime &now, int days) {
    const QString k = now.date().toString(kDay), hm = now.time().toString("HH:mm"); QVariantList o;
    for (const QVariant &v : range(k, now.date().addDays(qMax(1, days) - 1).toString(kDay))) {
        const QVariantMap e = v.toMap(); const QString d = e.value("date").toString(), t = e.value("time").toString();
        if (t.isEmpty() || d > k) { o << e; continue; }
        const QDateTime end = QDateTime(QDate::fromString(d, kDay), QTime::fromString(t, "HH:mm")).addSecs(e.value("dur").toInt() * 60);
        if (d == k ? t >= hm || end > now : end > now) o << e;
    }
    return o;
}
static QString plain(const QString &s) { QString o; for (const QChar c : s.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) o += c.toLower(); return o; }
QVariantList Agenda::search(const QString &text, const QString &nearDay, int max) {
    ready(); const QString q = plain(text.trimmed()); if (q.isEmpty()) return {};
    const QString nd = nearDay.isEmpty() ? QDate::currentDate().toString(kDay) : nearDay; const QDate n = QDate::fromString(nd, kDay); QVariantList next, past;
    for (const Ev &x : std::as_const(m_index)) {
        const QVariantMap e = m_ev->list()[x.row].toMap();
        if (!plain(e.value("title").toString()).contains(q) && !plain(e.value("place").toString()).contains(q) && !plain(e.value("notes").toString()).contains(q)) continue;
        QVariantMap o;
        if (x.repeats) {
            const auto edge = [&](const QDate &d) { return QDateTime(d, QTime(0, 0), x.allDay ? QTimeZone::utc() : Ical::systemZone()); };
            const QStringList ex = e.value("ex").toStringList(); QDateTime s = x.start;
            for (const QDateTime &t : Rrule::parse(e.value("rrule").toString()).expand(x.start, edge(n), edge(n.addDays(400)), x.allDay)) if (!ex.contains(t.date().toString(kDay))) { s = t; break; }
            const QString key = s.date().toString(kDay); o = occurrence(e, key, s, e.value("over").toMap().value(key).toMap());
        } else o = occurrence(e, {}, x.start, {});
        (o.value("date").toString() >= nd ? next : past) << o;
    }
    std::sort(next.begin(), next.end(), before); std::sort(past.begin(), past.end(), [](const QVariant &a, const QVariant &b) { return before(b, a); });
    return (next + past).mid(0, max);
}
QVariantMap Agenda::get(const QString &id, const QString &occ) {
    ready(); const QVariantMap e = mapOf(m_ev->list(), id); if (e.isEmpty()) return {};
    const QDateTime s = startOf(e);
    if (occ.isEmpty()) return occurrence(e, e.value("rrule").toString().isEmpty() ? QString() : s.date().toString(kDay), s, {});
    return occurrence(e, occ, QDateTime(QDate::fromString(occ, kDay), s.time(), s.timeZone()), e.value("over").toMap().value(occ).toMap());
}

void Agenda::remember(const QString &text, const QVariantMap &was) { m_undo.append({text, was}); if (m_undo.size() > 30) m_undo.removeFirst(); }
QString Agenda::add(const QVariantMap &in) {
    ready(); QVariantMap e;
    for (const QString &f : fields()) if (in.contains(f) && !(in.value(f).metaType().id() == QMetaType::QString && in.value(f).toString().isEmpty() && f != "time")) e[f] = in.value(f);
    e["title"] = e.value("title").toString().trimmed().left(500); if (e.value("title").toString().isEmpty() || !QDate::fromString(e.value("date").toString(), kDay).isValid()) return {};
    QString cal = in.value("cal").toString(); if (calendar(cal).isEmpty() || calendar(cal).value("ro").toBool()) { cal.clear(); for (const QVariant &c : calendars()) if (!c.toMap().value("ro").toBool()) { cal = c.toMap().value("id").toString(); break; } }
    if (cal.isEmpty()) return {};
    if (e.value("color").toString().compare(calendar(cal).value("color").toString(), Qt::CaseInsensitive) == 0) e.remove("color");
    const QString id = JsonStore::newId(); e["id"] = id; e["cal"] = cal; e["uid"] = Ical::uid();
    if (!e.value("time").toString().isEmpty() && !e.contains("tz")) e["tz"] = QString::fromUtf8(Ical::systemZone().id());
    if (calendar(cal).contains("account")) mark(e, {"*"});
    remember(tr("Añadir evento"), {{id, QVariantMap()}});
    const bool w = m_ev->edit([&](QVariantList &l) { l << e; return true; }); after(w);
    if (w && e.contains("dirty")) SyncKick::instance()->soon();
    return w ? id : QString();
}
static QString untilBefore(const QString &rrule, const QVariantMap &e, const QString &key) {
    Rrule r = Rrule::parse(rrule); r.count = 0; const QDate d = QDate::fromString(key, kDay).addDays(-1); const QDateTime s = startOf(e);
    r.untilDate = e.value("time").toString().isEmpty();
    r.until = r.untilDate ? QDateTime(d, QTime(0, 0), Qt::UTC) : QDateTime(d, QTime(23, 59, 59), s.timeZone()).toUTC();
    return r.toString();
}
// Quita de un mapa u hojas de excepciones lo que cae a un lado u otro del corte
static void split(QVariantMap &old, QVariantMap &fresh, const QString &key) {
    QStringList a, b; for (const QString &x : old.value("ex").toStringList()) (x < key ? a : b) << x;
    QVariantMap oa, ob; const QVariantMap o = old.value("over").toMap(); for (auto it = o.cbegin(); it != o.cend(); ++it) (it.key() < key ? oa : ob).insert(it.key(), it.value());
    const auto put = [](QVariantMap &m, const QStringList &x, const QVariantMap &y) { if (x.isEmpty()) m.remove("ex"); else m["ex"] = x; if (y.isEmpty()) m.remove("over"); else m["over"] = y; };
    put(old, a, oa); put(fresh, b, ob);
}
QString Agenda::change(const QString &id, const QString &occ, const QVariantMap &in, const QString &scope0) {
    ready(); QVariantMap c; for (const QString &f : fields()) if (in.contains(f)) c[f] = in.value(f);
    if (c.contains("title") && c.value("title").toString().trimmed().isEmpty()) c.remove("title");
    const QString cal = in.value("cal").toString(); QString result = id; QVariantMap was; bool remote = false;
    const bool w = m_ev->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap e = l[i].toMap(); was[id] = e; const QVariantMap orig = e;
        const bool rep = !e.value("rrule").toString().isEmpty() && !occ.isEmpty(); const QString first = e.value("date").toString();
        QString scope = !rep ? QStringLiteral("todos") : scope0.isEmpty() ? QStringLiteral("este") : scope0;
        if (scope == "futuros" && occ <= first) scope = "todos";
        // Las horas que llegan de la interfaz son locales: el evento pasa a la zona del equipo si se le cambia la hora
        if ((c.contains("time") || c.contains("date")) && !c.value("time", e.value("time")).toString().isEmpty() && !c.contains("tz")) {
            const QVariantMap now = get(id, occ);
            if (!c.contains("date")) c["date"] = now.value("date");
            if (!c.contains("time")) c["time"] = now.value("time");
            c["tz"] = QString::fromUtf8(Ical::systemZone().id());
        }
        if (scope == "este") {
            QVariantMap over = e.value("over").toMap(), o = over.value(occ).toMap(); c.remove("rrule");
            for (auto it = c.cbegin(); it != c.cend(); ++it) o[it.key()] = it.value();
            if (!o.contains("date")) o["date"] = occ;
            over[occ] = o; e["over"] = over; mark(e, {"over"});
        } else if (scope == "futuros") {
            QVariantMap n = e; for (const char *k : {"href", "etag", "dirty", "rev", "raw"}) n.remove(k);
            split(e, n, occ); n["id"] = result = JsonStore::newId(); n["uid"] = Ical::uid(); n["date"] = occ;
            Rrule r = Rrule::parse(orig.value("rrule").toString());
            if (r.count) { const QDateTime s = startOf(orig); r.count = qMax(1, r.count - int(r.expand(s, s, QDateTime(QDate::fromString(occ, kDay).addDays(-1), QTime(23, 59, 59), s.timeZone())).size())); n["rrule"] = r.toString(); }
            for (auto it = c.cbegin(); it != c.cend(); ++it) n[it.key()] = it.value();
            if (c.contains("rrule") && c.value("rrule").toString().isEmpty()) { n.remove("rrule"); n.remove("ex"); n.remove("over"); }
            else if (n.value("date").toString() != occ || c.contains("time") || c.contains("rrule")) { n.remove("ex"); n.remove("over"); }
            e["rrule"] = untilBefore(orig.value("rrule").toString(), orig, occ); mark(e, {"rrule", "ex", "over"});
            was[result] = QVariantMap(); if (calendar(n.value("cal").toString()).contains("account")) mark(n, {"*"});
            l << n;
        } else {
            // «Todos» desde una repetición: lo que se mueve esa, se mueven las demás
            if (rep && c.contains("date")) { const int d = int(QDate::fromString(occ, kDay).daysTo(QDate::fromString(c.value("date").toString(), kDay))); c["date"] = QDate::fromString(first, kDay).addDays(d).toString(kDay); }
            const bool moved = (c.contains("date") && c.value("date") != e.value("date")) || (c.contains("rrule") && c.value("rrule") != e.value("rrule"));
            for (auto it = c.cbegin(); it != c.cend(); ++it) { if (it.value().metaType().id() == QMetaType::QString && it.value().toString().isEmpty() && it.key() != "time") e.remove(it.key()); else e[it.key()] = it.value(); }
            if (moved && (e.contains("ex") || e.contains("over"))) { e.remove("ex"); e.remove("over"); c["ex"] = c["over"] = QVariant(); }
            mark(e, c.keys());
        }
        if (!cal.isEmpty() && cal != e.value("cal").toString() && !calendar(cal).isEmpty() && !calendar(cal).value("ro").toBool()) {
            // De un calendario a otro: en el servidor es borrar allí y crear aquí
            if (e.contains("href")) { const QString t = JsonStore::newId(); l << QVariantMap{{"id", t}, {"cal", e.value("cal")}, {"href", e.value("href")}, {"etag", e.value("etag")}, {"date", e.value("date")}, {"dead", true}}; remote = true; }
            for (const char *k : {"href", "etag", "raw"}) e.remove(k);
            e["cal"] = cal; e["uid"] = Ical::uid(); mark(e, {"*"});
        }
        if (calendar(e.value("cal").toString()).contains("account")) remote = true; else { e.remove("dirty"); e.remove("rev"); }
        l[rowOf(l, id)] = e; return true;
    });
    if (w) remember(tr("Cambiar evento"), was);
    after(w); if (w && remote) SyncKick::instance()->soon();
    return result;
}
void Agenda::remove(const QString &id, const QString &occ, const QString &scope0) {
    ready(); QVariantMap was; bool remote = false;
    const bool w = m_ev->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap e = l[i].toMap(); was[id] = e; remote = calendar(e.value("cal").toString()).contains("account");
        const bool rep = !e.value("rrule").toString().isEmpty() && !occ.isEmpty(); QString scope = rep ? (scope0.isEmpty() ? QStringLiteral("este") : scope0) : QStringLiteral("todos");
        if (scope == "futuros" && occ <= e.value("date").toString()) scope = "todos";
        if (scope == "todos") { if (remote && e.contains("href")) { e["dead"] = true; e["rev"] = e.value("rev").toInt() + 1; l[i] = e; } else l.removeAt(i); return true; }
        if (scope == "este") { QStringList ex = e.value("ex").toStringList(); ex << occ; ex.removeDuplicates(); ex.sort(); e["ex"] = ex; QVariantMap o = e.value("over").toMap(); o.remove(occ); if (o.isEmpty()) e.remove("over"); else e["over"] = o; if (remote) mark(e, {"ex", "over"}); }
        else { QVariantMap drop; split(e, drop, occ); e["rrule"] = untilBefore(e.value("rrule").toString(), e, occ); if (remote) mark(e, {"rrule", "ex", "over"}); }
        l[i] = e; return true;
    });
    if (w) remember(tr("Eliminar evento"), was);
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Agenda::undo() {
    if (m_undo.isEmpty()) return;
    const QVariantMap was = m_undo.takeLast().second; bool remote = false;
    const bool w = m_ev->edit([&](QVariantList &l) {
        for (auto it = was.cbegin(); it != was.cend(); ++it) {
            const int i = rowOf(l, it.key()); QVariantMap old = it.value().toMap();
            if (old.isEmpty()) {     // no existía: se quita
                if (i < 0) continue;
                QVariantMap e = l[i].toMap(); if (e.contains("href")) { e["dead"] = true; e["rev"] = e.value("rev").toInt() + 1; l[i] = e; remote = true; } else l.removeAt(i);
                continue;
            }
            const bool acc = calendar(old.value("cal").toString()).contains("account"); remote |= acc;
            if (i >= 0) { const QVariantMap now = l[i].toMap(); if (now.contains("href") && now.value("cal") == old.value("cal")) { old["href"] = now.value("href"); old["etag"] = now.value("etag"); } old["rev"] = now.value("rev"); if (acc) mark(old, fields()); l[i] = old; }
            else { old.remove("href"); old.remove("etag"); if (acc) { old["uid"] = Ical::uid(); mark(old, {"*"}); } l << old; }
        }
        return true;
    });
    after(w); if (w && remote) SyncKick::instance()->soon();
}

QString Agenda::addCalendar(const QString &name, const QString &color, const QString &account) {
    ready(); const QString id = JsonStore::newId(); QVariantMap c{{"id", id}, {"name", name.trimmed().isEmpty() ? tr("Sin título") : name.trimmed()}, {"color", color}, {"on", true}};
    if (!account.isEmpty()) { c["account"] = account; mark(c, {"*"}); }
    const bool w = m_cal->edit([&](QVariantList &l) { l << c; return true; }); after(w); if (w && !account.isEmpty()) SyncKick::instance()->soon();
    return id;
}
void Agenda::setCalendar(const QString &id, const QVariantMap &c) {
    ready(); bool remote = false;
    const bool w = m_cal->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap m = l[i].toMap(); for (const char *k : {"name", "color", "on"}) if (c.contains(k)) m[k] = c.value(k);
        if (m == l[i].toMap()) return false;
        if (m.contains("account") && (c.contains("name") || c.contains("color"))) { QStringList d; if (c.contains("name")) d << "name"; if (c.contains("color")) d << "color"; mark(m, d); remote = true; }
        l[i] = m; return true;
    });
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Agenda::removeCalendar(const QString &id) {
    ready(); if (calendars().size() < 2) return;
    bool remote = false;
    const bool w = m_cal->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap m = l[i].toMap();
        if (m.contains("account") && m.contains("url")) { m["dead"] = true; l[i] = m; remote = true; } else l.removeAt(i);
        return true;
    });
    if (w) m_ev->edit([&](QVariantList &l) { const int n = l.size(); l.erase(std::remove_if(l.begin(), l.end(), [&](const QVariant &v) { return v.toMap().value("cal").toString() == id; }), l.end()); return l.size() != n; });
    m_undo.clear(); after(w); if (w && remote) SyncKick::instance()->soon();
}
int Agenda::importFile(const QString &path, const QString &cal) {
    ready(); QFile f(path); if (!f.open(QIODevice::ReadOnly) || f.size() > 20 * 1024 * 1024) return 0;
    const QVariantList in = Ical::events(IcalComp::parse(f.readAll())); if (in.isEmpty()) return 0;
    QVariantMap was; int n = 0; const bool remote = calendar(cal).contains("account");
    const bool w = m_ev->edit([&](QVariantList &l) {
        QStringList have; for (const QVariant &v : std::as_const(l)) if (v.toMap().value("cal").toString() == cal) have << v.toMap().value("uid").toString();
        for (const QVariant &v : in) { QVariantMap e = v.toMap(); if (have.contains(e.value("uid").toString())) continue; const QString id = JsonStore::newId(); e["id"] = id; e["cal"] = cal; e.remove("guests"); if (remote) mark(e, {"*"}); was[id] = QVariantMap(); l << e; ++n; }
        return n > 0;
    });
    if (w) remember(tr("Importar eventos"), was);
    after(w); if (w && remote) SyncKick::instance()->soon();
    return w ? n : 0;
}
QString Agenda::ruleText(const QString &rrule) {
    const Rrule r = Rrule::parse(rrule); if (r.freq == Rrule::None) return tr("Nunca");
    const int n = r.interval; const QLocale loc;
    QString o = r.freq == Rrule::Daily ? (n == 1 ? tr("Cada día") : tr("Cada %1 días").arg(n)) : r.freq == Rrule::Weekly ? (n == 1 ? tr("Cada semana") : tr("Cada %1 semanas").arg(n))
              : r.freq == Rrule::Monthly ? (n == 1 ? tr("Cada mes") : tr("Cada %1 meses").arg(n)) : (n == 1 ? tr("Cada año") : tr("Cada %1 años").arg(n));
    QStringList d; for (const auto &x : r.byDay) d << loc.dayName(x.second, r.byDay.size() > 2 ? QLocale::ShortFormat : QLocale::LongFormat);
    if (r.freq == Rrule::Weekly && r.byDay.size() == 5 && std::all_of(r.byDay.cbegin(), r.byDay.cend(), [](const auto &x) { return x.second <= 5; }) && n == 1) return tr("De lunes a viernes");
    if (!d.isEmpty()) o += ": " + d.join(", ");
    if (r.until.isValid()) o += " · " + tr("hasta el %1").arg(loc.toString(r.untilDate ? r.until.date() : r.until.toLocalTime().date(), QLocale::ShortFormat));
    else if (r.count) o += " · " + (r.count == 1 ? tr("1 vez") : tr("%1 veces").arg(r.count));
    return o;
}

// ---- Avisos -------------------------------------------------------------------------------------------------------
QList<int> Agenda::readAlarms(const QVariant &v) { QList<int> o; for (const QVariant &x : v.toList()) o << x.toInt(); return o; }
static QString ahead(int min, const QDateTime &start, bool allDay) {
    const QLocale loc; const QDate today = QDate::currentDate(), d = start.date();
    const QString day = d == today ? Agenda::tr("hoy") : d == today.addDays(1) ? Agenda::tr("mañana") : loc.toString(d, QLocale::ShortFormat);
    if (allDay) return Agenda::tr("Todo el día") + ", " + day;
    const QString at = bcHour(start.time());
    if (min <= 0) return Agenda::tr("Ahora") + " · " + at;
    if (min < 60) return (min == 1 ? Agenda::tr("Dentro de 1 minuto") : Agenda::tr("Dentro de %1 minutos").arg(min)) + " · " + at;
    if (min < 1440 && min % 60 == 0) return (min == 60 ? Agenda::tr("Dentro de 1 hora") : Agenda::tr("Dentro de %1 horas").arg(min / 60)) + " · " + at;
    return day + " · " + at;
}
QList<Agenda::Alarm> Agenda::alarms(const QDateTime &from, const QDateTime &to) {
    ready(); QList<Alarm> out; int most = 0; bool any = false;
    for (const Ev &x : std::as_const(m_index)) { const QVariantMap e = m_ev->list()[x.row].toMap(); if (e.contains("alarms") || e.contains("over")) { any = true; for (int m : readAlarms(e.value("alarms"))) most = qMax(most, m); } }
    if (!any) return out;
    for (const QVariant &v : range(from.date().addDays(-1).toString(kDay), to.date().addDays(most / 1440 + 1).toString(kDay))) {
        const QVariantMap e = v.toMap(); const QList<int> al = readAlarms(e.value("alarms")); if (al.isEmpty()) continue;
        const bool allDay = e.value("time").toString().isEmpty();
        const QDateTime s(QDate::fromString(e.value("date").toString(), kDay), allDay ? QTime(0, 0) : QTime::fromString(e.value("time").toString(), "HH:mm"));
        for (int m : al) { const QDateTime at = s.addSecs(-60 * qint64(m)); if (at > from && at <= to) { const QString p = e.value("place").toString().section('\n', 0, 0); out << Alarm{at, e.value("id").toString(), e.value("title").toString(), ahead(m, s, allDay) + (p.isEmpty() ? QString() : " · " + p)}; } }
    }
    std::sort(out.begin(), out.end(), [](const Alarm &a, const Alarm &b) { return a.at < b.at; });
    return out;
}
// Lo último avisado se guarda: al encender se dice lo que saltó con el equipo apagado, pero nada dos veces
static QDateTime loadSeen(const QString &file) {
    QFile f(file); QDateTime t; if (f.open(QIODevice::ReadOnly)) t = QDateTime::fromString(QString::fromUtf8(f.readAll()).trimmed(), Qt::ISODate);
    const QDateTime now = QDateTime::currentDateTime(), old = now.addSecs(-12 * 3600);
    return !t.isValid() || t > now ? now : qMax(t.toLocalTime(), old);
}
static void saveSeen(const QString &file, const QDateTime &t) { QSaveFile f(file); if (f.open(QIODevice::WriteOnly)) { f.write(t.toUTC().toString(Qt::ISODate).toUtf8()); f.commit(); } }
template <class T> static void pump(T *self, const QString &file, QDateTime &seen, QTimer &timer) {
    const QDateTime now = QDateTime::currentDateTime(); const QList<Agenda::Alarm> l = self->alarms(seen, now.addSecs(86400));
    QDateTime next; bool rang = false;
    for (const Agenda::Alarm &a : l) { if (a.at <= now) { emit self->alarm(a.id, a.title, a.body); rang = true; } else { next = a.at; break; } }
    seen = now; if (rang) saveSeen(file, now);
    // Con la hora justa; y, como mucho, cada diez minutos (al volver de suspensión el aviso sale enseguida)
    qint64 wait = 600000; if (next.isValid()) wait = qMin(wait, qMax<qint64>(50, now.msecsTo(next) + 20));
    timer.start(int(wait));
}
void Agenda::watchAlarms() { ready(); if (m_seen.isValid()) return; m_seen = loadSeen(m_dir + "/avisado-calendario"); saveSeen(m_dir + "/avisado-calendario", QDateTime::currentDateTime()); checkAlarms(); }
void Agenda::checkAlarms() { pump(this, m_dir + "/avisado-calendario", m_seen, m_alarm); }

// ---- Recordatorios ------------------------------------------------------------------------------------------------
const QStringList &Reminders::fields() {
    static const QStringList f{"title", "done", "doneAt", "notes", "due", "time", "prio", "flag", "url", "rrule", "order", "parent", "alarms", "tags"};
    return f;
}
static double sortNow() { return double(QDateTime(QDate(2001, 1, 1), QTime(0, 0), Qt::UTC).secsTo(QDateTime::currentDateTimeUtc())); }
Reminders::Reminders(QObject *parent, const QString &file) : QObject(parent) {
    const QString f = file.isEmpty() ? JsonStore::dir() + "/recordatorios.json" : file;
    m_it = new JsonStore(f, this); m_li = new JsonStore(QFileInfo(f).absolutePath() + "/listas.json", this);
    const auto again = [this] { rebuild(); emit changed(); if (m_seen.isValid()) checkAlarms(); };
    connect(m_it, &JsonStore::changed, this, again); connect(m_li, &JsonStore::changed, this, again);
    m_it->watch(); m_li->watch(); rebuild();
    m_alarm.setSingleShot(true); connect(&m_alarm, &QTimer::timeout, this, &Reminders::checkAlarms);
}
void Reminders::rebuild() {
    m_items.clear();
    for (const QVariant &v : m_it->list()) { QVariantMap m = v.toMap(); if (m.value("dead").toBool() || m.value("off").toBool()) continue; if (!m.contains("list")) m["list"] = "rec"; m_items << m; }
    std::stable_sort(m_items.begin(), m_items.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("order").toDouble() < b.toMap().value("order").toDouble(); });
}
QVariantList Reminders::lists() const {
    QVariantList o; bool own = false;
    for (const QVariant &v : m_li->list()) { const QVariantMap m = v.toMap(); if (m.value("dead").toBool() || m.value("hidden").toBool()) continue; own |= m.value("id") == "rec"; o << m; }
    if (!own) { bool gone = false; for (const QVariant &v : m_li->list()) gone |= v.toMap().value("id") == "rec"; if (!gone || o.isEmpty()) o.prepend(QVariantMap{{"id", "rec"}, {"name", tr("Recordatorios")}, {"color", "#1D85FF"}, {"icon", "view-list-symbolic"}}); }
    return o;
}
int Reminders::pending() const { int n = 0; for (const QVariant &v : m_items) if (!v.toMap().value("done").toBool()) ++n; return n; }
void Reminders::after(bool wrote) { if (!wrote) return; rebuild(); emit changed(); if (m_seen.isValid()) checkAlarms(); }
static bool remoteList(const JsonStore *s, const QString &list) { return mapOf(s->list(), list).contains("account"); }

QVariantMap Reminders::get(const QString &id) const { return mapOf(m_items, id); }
QString Reminders::create(const QVariantMap &in) {
    QVariantMap r; for (const QString &f : fields()) if (in.contains(f)) r[f] = in.value(f);
    r["title"] = r.value("title").toString().trimmed().left(500); if (r.value("title").toString().isEmpty()) return {};
    QString list = in.value("list").toString(); const QVariantList ls = lists(); if (rowOf(ls, list) < 0) list = ls.value(0).toMap().value("id").toString();
    const QString id = JsonStore::newId(); r["id"] = id; r["list"] = list; r["uid"] = Ical::uid(); r["done"] = r.value("done").toBool();
    const bool remote = remoteList(m_li, list); if (remote) mark(r, {"*"});
    const bool w = m_it->edit([&](QVariantList &l) {
        double top = 0; for (const QVariant &v : std::as_const(l)) top = qMax(top, v.toMap().value("order").toDouble());
        if (!r.contains("order")) r["order"] = qMax(top + 1, sortNow());
        const int at = in.contains("after") ? rowOf(l, in.value("after").toString()) : -1;
        if (at < 0) l << r; else l.insert(at + 1, r);
        return true;
    });
    if (w) { m_undo.append({{id, QVariantMap()}}); if (in.contains("after")) { QString next; const int i = rowOf(m_items, in.value("after").toString()); if (i >= 0 && i + 1 < m_items.size()) next = m_items[i + 1].toMap().value("id").toString(); after(w); if (!next.isEmpty()) { move(id, next); m_undo.removeLast(); } return id; } }
    after(w); if (w && remote) SyncKick::instance()->soon();
    return w ? id : QString();
}
void Reminders::change(const QString &id, const QVariantMap &in) {
    bool remote = false; QVariantMap was;
    const bool w = m_it->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap m = l[i].toMap(); was[id] = m; QStringList d;
        for (const QString &f : fields()) if (in.contains(f)) {
            const QVariant v = in.value(f); if (f == "title" && v.toString().trimmed().isEmpty()) continue;
            const bool empty = (v.metaType().id() == QMetaType::QString && v.toString().isEmpty()) || !v.isValid() || (v.canConvert<QVariantList>() && v.metaType().id() == QMetaType::QVariantList && v.toList().isEmpty());
            if (empty ? !m.contains(f) : m.value(f) == v) continue;
            if (empty) m.remove(f); else m[f] = v;
            d << f;
        }
        const QString list = in.value("list").toString();
        if (!list.isEmpty() && list != m.value("list", "rec").toString()) {
            if (m.contains("href")) { l << QVariantMap{{"id", JsonStore::newId()}, {"list", m.value("list")}, {"href", m.value("href")}, {"etag", m.value("etag")}, {"dead", true}}; remote = true; }
            m.remove("href"); m.remove("etag"); m.remove("parent"); m["list"] = list; m["uid"] = Ical::uid(); d = QStringList{"*"};
        }
        if (d.isEmpty()) return false;
        if (remoteList(m_li, m.value("list").toString())) { mark(m, d); remote = true; } else { m.remove("dirty"); m.remove("rev"); }
        l[i] = m; return true;
    });
    if (w) { m_undo << was; if (m_undo.size() > 30) m_undo.removeFirst(); }
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Reminders::toggle(const QString &id) {
    bool remote = false; QVariantMap was;
    const bool w = m_it->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        QVariantMap m = l[i].toMap(); was[id] = m; const bool done = !m.value("done").toBool(); remote = remoteList(m_li, m.value("list").toString());
        const QString now = QDateTime::currentDateTimeUtc().toString(Qt::ISODate), rule = m.value("rrule").toString(), due = m.value("due").toString();
        if (done && !rule.isEmpty() && !due.isEmpty()) {
            // Repetido: el hecho se queda en Completados y el recordatorio pasa a la fecha siguiente
            const QTime t = QTime::fromString(m.value("time").toString(), "HH:mm"); const QDateTime s(QDate::fromString(due, kDay), t.isValid() ? t : QTime(0, 0), Qt::UTC);
            Rrule r = Rrule::parse(rule); const QDate today = QDate::currentDate(); QDateTime next;
            for (const QDateTime &x : r.expand(s, s.addSecs(1), s.addYears(6), !t.isValid())) { next = x; if (x.date() >= today) break; }
            if (next.isValid()) {
                QVariantMap c = m; for (const char *k : {"href", "etag", "rrule", "raw", "rev", "dirty"}) c.remove(k);
                const QString cid = JsonStore::newId(); c["id"] = cid; c["uid"] = Ical::uid(); c["done"] = true; c["doneAt"] = now; if (remote) mark(c, {"*"}); was[cid] = QVariantMap();
                m["due"] = next.date().toString(kDay); if (r.count > 1) { --r.count; m["rrule"] = r.toString(); } if (remote) mark(m, {"due", "rrule"});
                l[i] = m; l << c; return true;
            }
        }
        QStringList all{m.value("uid").toString()}; const QString uid = all.first();
        for (int k = 0; k < l.size(); ++k) {   // con los que tiene dentro
            QVariantMap x = l[k].toMap(); if (k != i && (uid.isEmpty() || !done || x.value("parent").toString() != uid || x.value("done").toBool())) continue;
            was[x.value("id").toString()] = x; x["done"] = done; if (done) x["doneAt"] = now; else x.remove("doneAt"); if (remote) mark(x, {"done", "doneAt"}); l[k] = x;
        }
        return true;
    });
    if (w) { m_undo << was; if (m_undo.size() > 30) m_undo.removeFirst(); }
    after(w); if (w && remote) SyncKick::instance()->soon();
}
static void kill(QVariantList &l, int i) { QVariantMap m = l[i].toMap(); if (m.contains("href")) { m["dead"] = true; m["rev"] = m.value("rev").toInt() + 1; l[i] = m; } else l.removeAt(i); }
void Reminders::remove(const QString &id) {
    bool remote = false; QVariantMap was;
    const bool w = m_it->edit([&](QVariantList &l) {
        const int i = rowOf(l, id); if (i < 0) return false;
        was[id] = l[i]; const QString uid = l[i].toMap().value("uid").toString(); remote = remoteList(m_li, l[i].toMap().value("list").toString()); kill(l, i);
        for (int k = l.size() - 1; k >= 0; --k) { const QVariantMap x = l[k].toMap(); if (!uid.isEmpty() && x.value("parent").toString() == uid && !x.value("dead").toBool()) { was[x.value("id").toString()] = x; kill(l, k); } }
        return true;
    });
    if (w) { m_undo << was; if (m_undo.size() > 30) m_undo.removeFirst(); }
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Reminders::clearDone(const QString &list) {
    bool remote = false; QVariantMap was;
    const bool w = m_it->edit([&](QVariantList &l) {
        for (int i = l.size() - 1; i >= 0; --i) { const QVariantMap m = l[i].toMap(); if (!m.value("done").toBool() || m.value("dead").toBool() || (!list.isEmpty() && m.value("list", "rec").toString() != list)) continue; was[m.value("id").toString()] = m; remote |= m.contains("href"); kill(l, i); }
        return !was.isEmpty();
    });
    if (w) m_undo << was;
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Reminders::move(const QString &id, const QString &beforeId) {
    const int from = rowOf(m_items, id); if (from < 0 || id == beforeId) return;
    QVariantList order = m_items; const QVariant me = order.takeAt(from); int to = beforeId.isEmpty() ? int(order.size()) : rowOf(order, beforeId); if (to < 0) to = order.size(); order.insert(to, me);
    // Basta con cambiar el que se mueve si hay hueco entre sus vecinos; si no, se renumeran
    const auto ord = [&](int i) { return order[i].toMap().value("order").toDouble(); }; QHash<QString, double> put;
    const double a = to > 0 ? ord(to - 1) : (order.size() > 1 ? ord(1) - 20 : 0), b = to + 1 < order.size() ? ord(to + 1) : a + 20;
    if (std::floor((a + b) / 2) > a && std::floor((a + b) / 2) < b) put[id] = std::floor((a + b) / 2);
    else for (int i = 0; i < order.size(); ++i) if (ord(i) != (i + 1) * 10) put[order[i].toMap().value("id").toString()] = (i + 1) * 10;
    bool remote = false; QVariantMap was;
    const bool w = m_it->edit([&](QVariantList &l) {
        for (QVariant &v : l) { QVariantMap m = v.toMap(); const auto it = put.constFind(m.value("id").toString()); if (it == put.cend()) continue; was[it.key()] = m; m["order"] = *it; if (remoteList(m_li, m.value("list").toString())) { mark(m, {"order"}); remote = true; } v = m; }
        return true;
    });
    if (w) m_undo << was;
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Reminders::undo() {
    if (m_undo.isEmpty()) return;
    const QVariantMap was = m_undo.takeLast(); bool remote = false;
    const bool w = m_it->edit([&](QVariantList &l) {
        for (auto it = was.cbegin(); it != was.cend(); ++it) {
            const int i = rowOf(l, it.key()); QVariantMap old = it.value().toMap();
            if (old.isEmpty()) { if (i >= 0) { remote |= l[i].toMap().contains("href"); kill(l, i); } continue; }
            const bool acc = remoteList(m_li, old.value("list").toString()); remote |= acc;
            if (i >= 0) { const QVariantMap now = l[i].toMap(); if (now.contains("href") && now.value("list") == old.value("list")) { old["href"] = now.value("href"); old["etag"] = now.value("etag"); } old["rev"] = now.value("rev"); if (acc) mark(old, fields()); l[i] = old; }
            else { old.remove("href"); old.remove("etag"); if (acc) { old["uid"] = Ical::uid(); mark(old, {"*"}); } l << old; }
        }
        return true;
    });
    after(w); if (w && remote) SyncKick::instance()->soon();
}
QString Reminders::addList(const QString &name, const QString &color, const QString &icon, const QString &account) {
    const QString id = JsonStore::newId(); QVariantMap c{{"id", id}, {"name", name.trimmed().isEmpty() ? tr("Lista nueva") : name.trimmed()}, {"color", color}, {"icon", icon}};
    if (!account.isEmpty()) { c["account"] = account; mark(c, {"*"}); }
    const QVariantList now = lists();
    const bool w = m_li->edit([&](QVariantList &l) { if (l.isEmpty()) l = now; l << c; return true; }); after(w); if (w && !account.isEmpty()) SyncKick::instance()->soon();
    return id;
}
void Reminders::setList(const QString &id, const QVariantMap &c) {
    bool remote = false; const QVariantList now = lists();
    const bool w = m_li->edit([&](QVariantList &l) {
        if (rowOf(l, id) < 0) { const int k = rowOf(now, id); if (k < 0) return false; l.prepend(now[k]); }
        const int i = rowOf(l, id); QVariantMap m = l[i].toMap(); for (const char *k : {"name", "color", "icon"}) if (c.contains(k)) m[k] = c.value(k);
        if (m.contains("account") && (c.contains("name") || c.contains("color"))) { mark(m, {"name", "color"}); remote = true; }
        l[i] = m; return true;
    });
    after(w); if (w && remote) SyncKick::instance()->soon();
}
void Reminders::removeList(const QString &id) {
    const QVariantList now = lists(); if (now.size() < 2) return;
    bool remote = false;
    const bool w = m_li->edit([&](QVariantList &l) {
        if (rowOf(l, id) < 0) { const int k = rowOf(now, id); if (k < 0) return false; l.prepend(now[k]); }
        const int i = rowOf(l, id); QVariantMap m = l[i].toMap();
        if ((m.contains("account") && m.contains("url")) || id == "rec") { m["dead"] = true; l[i] = m; remote = m.contains("account"); } else l.removeAt(i);
        return true;
    });
    if (w) m_it->edit([&](QVariantList &l) { const int n = l.size(); l.erase(std::remove_if(l.begin(), l.end(), [&](const QVariant &v) { return v.toMap().value("list", "rec").toString() == id; }), l.end()); return l.size() != n; });
    m_undo.clear(); after(w); if (w && remote) SyncKick::instance()->soon();
}
QList<Agenda::Alarm> Reminders::alarms(const QDateTime &from, const QDateTime &to) const {
    QList<Agenda::Alarm> out; const QVariantList ls = lists();
    for (const QVariant &v : m_items) {
        const QVariantMap m = v.toMap(); const QString due = m.value("due").toString(); if (due.isEmpty() || m.value("done").toBool()) continue;
        // Sin hora, avisa a las nueve de la mañana
        const QString t = m.value("time").toString(); const QDateTime s(QDate::fromString(due, kDay), t.isEmpty() ? QTime(9, 0) : QTime::fromString(t, "HH:mm")); if (!s.isValid()) continue;
        QList<int> al = Agenda::readAlarms(m.value("alarms")); if (!al.contains(0)) al << 0;
        for (int k : std::as_const(al)) { const QDateTime at = s.addSecs(-60 * qint64(k)); if (at > from && at <= to) out << Agenda::Alarm{at, m.value("id").toString(), m.value("title").toString(), k > 0 ? ahead(k, s, false) : mapOf(ls, m.value("list").toString()).value("name").toString()}; }
    }
    std::sort(out.begin(), out.end(), [](const Agenda::Alarm &a, const Agenda::Alarm &b) { return a.at < b.at; });
    return out;
}
void Reminders::watchAlarms() { if (m_seen.isValid()) return; const QString f = QFileInfo(m_it->file()).absolutePath() + "/avisado-recordatorios"; m_seen = loadSeen(f); saveSeen(f, QDateTime::currentDateTime()); checkAlarms(); }
void Reminders::checkAlarms() { pump(this, QFileInfo(m_it->file()).absolutePath() + "/avisado-recordatorios", m_seen, m_alarm); }
