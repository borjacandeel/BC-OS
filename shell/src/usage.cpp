#include "usage.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QPasswordDigestor>
#include <QRandomGenerator>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <algorithm>

namespace {
QJsonArray hours(const std::array<int, 24> &h) { QJsonArray a; for (int x : h) a << x; return a; }
void hours(const QJsonValue &v, std::array<int, 24> &h) { const QJsonArray a = v.toArray(); for (int i = 0; i < 24 && i < a.size(); ++i) h[size_t(i)] = std::max(0, a[i].toInt()); }
QJsonObject table(const QMap<QString, UsageApp> &m) { QJsonObject o; for (auto i = m.cbegin(); i != m.cend(); ++i) o[i.key()] = QJsonObject{{"n", i->name}, {"c", i->cat}, {"h", hours(i->h)}}; return o; }
QMap<QString, UsageApp> table(const QJsonValue &v) { QMap<QString, UsageApp> m; const QJsonObject o = v.toObject(); for (auto i = o.begin(); i != o.end(); ++i) { UsageApp a; const QJsonObject x = i->toObject(); a.name = x["n"].toString(); a.cat = x["c"].toString(); hours(x["h"], a.h); m[i.key()] = a; } return m; }
QString hashed(const QString &code, const QByteArray &salt) { return QString::fromLatin1(salt.toHex() + ':' + QPasswordDigestor::deriveKeyPbkdf2(QCryptographicHash::Sha256, code.toUtf8(), salt, 60000, 32).toHex()); }
int minutesOf(const QString &hm) { const QTime t = QTime::fromString(hm, "HH:mm"); return t.isValid() ? t.hour() * 60 + t.minute() : -1; }
const QString kRest = QStringLiteral("inactividad");
// Con estas no se puede uno quedar fuera de su propio equipo
bool always(const QString &id) { return id.isEmpty() || id == "bc-settings" || id == "bc-installer"; }
}

UsageDay UsageDay::read(const QByteArray &json) {
    UsageDay d; const QJsonObject o = QJsonDocument::fromJson(json).object(); d.apps = table(o["apps"]); d.notes = table(o["avisos"]); d.opens = table(o["primera"]); hours(o["consultas"], d.wakes);
    const QJsonObject s = o["saltados"].toObject(); for (auto i = s.begin(); i != s.end(); ++i) d.skip[i.key()] = qint64(i->toDouble()); for (const QJsonValue &v : o["avisado"].toArray()) d.told << v.toString(); return d;
}
QByteArray UsageDay::write() const {
    QJsonObject s; for (auto i = skip.cbegin(); i != skip.cend(); ++i) s[i.key()] = double(*i);
    return QJsonDocument(QJsonObject{{"apps", table(apps)}, {"avisos", table(notes)}, {"primera", table(opens)}, {"consultas", hours(wakes)}, {"saltados", s}, {"avisado", QJsonArray::fromStringList(told)}}).toJson(QJsonDocument::Compact);
}

QString Usage::configFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/tiempo-uso.json"; }
QString Usage::dir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/uso"; }
Usage::Usage(QObject *parent) : QObject(parent) {
    m_run.start(); steady = [this] { return m_run.elapsed(); }; m_tick.setSingleShot(true); m_tick.setTimerType(Qt::CoarseTimer); connect(&m_tick, &QTimer::timeout, this, [this] { flush(); });
    m_down = {{"on", false}, {"from", "22:00"}, {"to", "07:00"}, {"days", QVariantList{1, 1, 1, 1, 1, 1, 1}}}; m_allowed = {"bc-clock", "bc-calculator", "bc-contacts"}; load();
}
Usage::~Usage() { if (m_rec) flush(); }

// ---- Ajustes ----------------------------------------------------------------------------------------------------
void Usage::load() {
    QFile f(configFile()); if (!f.open(QIODevice::ReadOnly)) return; const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); if (o.isEmpty()) return;
    m_on = o["activado"].toBool(); m_weekly = o["informe"].toBool(true); m_code = o["codigo"].toString(); m_limits = o["limites"].toArray().toVariantList(); if (o["inactividad"].isObject()) m_down = o["inactividad"].toObject().toVariantMap();
    if (o["permitidas"].isArray()) { m_allowed.clear(); for (const QJsonValue &v : o["permitidas"].toArray()) m_allowed << v.toString(); }
}
void Usage::save() {
    QDir().mkpath(QFileInfo(configFile()).path()); QSaveFile f(configFile());
    if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(QJsonDocument(QJsonObject{{"activado", m_on}, {"informe", m_weekly}, {"codigo", m_code}, {"limites", QJsonArray::fromVariantList(m_limits)}, {"inactividad", QJsonObject::fromVariantMap(m_down)}, {"permitidas", QJsonArray::fromStringList(m_allowed)}}).toJson()); f.commit(); }
    emit changed(); if (m_rec) { judge(); arm(); }
}
void Usage::setOn(bool v) { if (v == m_on) return; if (m_rec) flush(); m_on = v; m_mark = steady(); save(); }
void Usage::setWeekly(bool v) { if (v == m_weekly) return; m_weekly = v; save(); }
void Usage::setLimit(const QVariantMap &l) {
    QVariantMap n = l; if (n.value("id").toString().isEmpty()) n["id"] = QString::number(QRandomGenerator::global()->generate64(), 36); if (!n.contains("on")) n["on"] = true;
    for (QVariant &v : m_limits) if (v.toMap().value("id") == n.value("id")) { if (v.toMap() == n) return; v = n; save(); return; } m_limits << n; save();
}
void Usage::removeLimit(const QString &id) { const qsizetype n = m_limits.size(); m_limits.removeIf([&](const QVariant &v) { return v.toMap().value("id").toString() == id; }); if (m_limits.size() != n) save(); }
void Usage::setDowntime(const QVariantMap &d) { if (d == m_down) return; m_down = d; save(); }
void Usage::setAllowed(const QStringList &l) { if (l == m_allowed) return; m_allowed = l; save(); }
QVariantMap Usage::limitFor(const QString &app) const { for (const QVariant &v : m_limits) { const QVariantMap l = v.toMap(); if (l.value("cats").toList().isEmpty() && l.value("apps").toStringList() == QStringList{app}) return l; } return {}; }
bool Usage::tryCode(const QString &code) {
    if (m_code.isEmpty()) return true; if (codeWait() > 0) return false; const bool ok = hashed(code, QByteArray::fromHex(m_code.section(':', 0, 0).toLatin1())) == m_code; m_bad = ok ? 0 : m_bad + 1; if (!ok) m_badAt = steady(); return ok;
}
int Usage::codeWait() const { return m_bad < 5 ? 0 : int(std::max<qint64>(0, (m_badAt + (m_bad < 8 ? 60000 : 300000) - steady() + 999) / 1000)); }
bool Usage::setCode(const QString &old, const QString &code) {
    if (!tryCode(old)) return false; QByteArray salt(16, 0); QRandomGenerator::system()->generate(reinterpret_cast<quint32 *>(salt.data()), reinterpret_cast<quint32 *>(salt.data()) + 4); m_code = code.isEmpty() ? QString() : hashed(code, salt); save(); return true;
}
void Usage::clear() { const QDir d(dir()); for (const QString &f : d.entryList({"2*-*-*.json"}, QDir::Files)) QFile::remove(d.filePath(f)); m_day = {}; ++m_rev; emit dataChanged(); }

// ---- Apuntar ----------------------------------------------------------------------------------------------------
static QString fileOf(const QDate &d) { return Usage::dir() + "/" + d.toString("yyyy-MM-dd") + ".json"; }
UsageDay Usage::readDay(const QDate &d) { QFile f(fileOf(d)); return f.open(QIODevice::ReadOnly) ? UsageDay::read(f.readAll()) : UsageDay(); }
void Usage::record() {
    if (m_rec) return; m_rec = true; m_mark = steady(); roll(clock().date()); watch(); if (m_on && std::all_of(m_day.wakes.begin(), m_day.wakes.end(), [](int x) { return !x; })) { ++m_day.wakes[size_t(clock().time().hour())]; m_dirty = true; } judge(); arm();
}
void Usage::watch() {
    if (m_watch) return; const QString conf = QFileInfo(configFile()).path(); QDir().mkpath(conf); QDir().mkpath(dir()); QFile::setPermissions(dir(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    m_watch = new QFileSystemWatcher({conf}, this); auto *soon = new QTimer(this); soon->setSingleShot(true); soon->setInterval(80); connect(m_watch, &QFileSystemWatcher::directoryChanged, soon, qOverload<>(&QTimer::start));
    connect(soon, &QTimer::timeout, this, [this] {
        const auto was = std::make_tuple(m_on, m_weekly, m_code, m_limits, m_down, m_allowed); if (m_rec) flush(false); load(); if (was == std::make_tuple(m_on, m_weekly, m_code, m_limits, m_down, m_allowed)) return;
        m_mark = steady(); emit changed(); if (m_rec) { judge(); arm(); } });
    m_data = new QFileSystemWatcher({dir()}, this); connect(m_data, &QFileSystemWatcher::directoryChanged, this, [this] {
        if (m_rec) { if (m_saved && !m_day.apps.isEmpty() && !QFile::exists(fileOf(m_date))) { m_day = {}; m_dirty = false; m_mark = steady(); judge(); } return; }      // «Borrar el historial» en Ajustes
        ++m_rev; emit dataChanged(); });
}
void Usage::roll(const QDate &d) {
    if (d == m_date) return; if (m_date.isValid()) store(); const QMap<QString, qint64> skip = m_date.isValid() ? m_day.skip : QMap<QString, qint64>(); m_date = d; m_day = readDay(d); m_dirty = false;
    for (auto i = skip.cbegin(); i != skip.cend(); ++i) if (i.value() > clock().toSecsSinceEpoch() && !m_day.skip.contains(i.key())) { m_day.skip[i.key()] = i.value(); m_dirty = true; }

    const QDir l(dir()); const QString old = d.addDays(-kKeep).toString("yyyy-MM-dd") + ".json"; for (const QString &f : l.entryList({"2*-*-*.json"}, QDir::Files)) if (f < old) QFile::remove(l.filePath(f));
}
void Usage::store() {
    if (!m_dirty || !m_date.isValid()) return; QDir().mkpath(dir()); QSaveFile f(fileOf(m_date)); if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); f.write(m_day.write()); if (f.commit()) { m_dirty = false; m_saved = steady() + 1; } } ++m_rev; emit dataChanged();
}
// Suma lo que lleva delante la app desde la última vez. Reloj monótono: ni el reposo ni un cambio de hora cuentan.
void Usage::flush(bool save) {
    const qint64 now = steady(); const bool live = m_rec && m_on && !m_away && !m_front.isEmpty(); int secs = live ? int((now - m_mark) / 1000) : 0; if (live) m_mark += qint64(secs) * 1000; else m_mark = now;
    QDateTime t = clock().addSecs(-secs); const QString id = m_front; const UsageApp who = m_day.apps.value(id);
    while (secs > 0) {
        if (t.date() != m_date) { roll(t.date()); } const int n = std::min(secs, 3600 - t.time().minute() * 60 - t.time().second()); UsageApp &a = m_day.apps[id]; if (a.name.isEmpty()) { a.name = who.name; a.cat = who.cat; } a.h[size_t(t.time().hour())] += n; secs -= n; t = t.addSecs(n); m_dirty = true;
    }
    if (m_rec && m_date.isValid() && clock().date() != m_date) roll(clock().date());
    if (save && m_rec && m_dirty) store(); if (m_rec) { tell(); judge(); arm(); }
}
void Usage::front(const QString &id, const QString &name, const QString &cat) {
    if (id == m_front) return; flush(steady() - m_saved > 60000); m_front = id; m_mark = steady();
    if (!id.isEmpty() && m_on && m_rec) {
        UsageApp &a = m_day.apps[id]; if (!name.isEmpty()) a.name = name; if (!cat.isEmpty()) a.cat = cat;
        if (m_woke && !m_away) { m_woke = false; UsageApp &o = m_day.opens[id]; o.name = a.name; o.cat = a.cat; ++o.h[size_t(clock().time().hour())]; m_dirty = true; }
    }
    tell(); judge(); arm();
}
void Usage::away(bool v) {
    if (v == m_away) return; flush(); m_away = v; m_mark = steady();
    if (!v && m_on && m_rec) { m_woke = true; ++m_day.wakes[size_t(clock().time().hour())]; m_dirty = true; if (!m_front.isEmpty()) { const QString id = m_front; const UsageApp a = m_day.apps.value(id); m_front.clear(); front(id, a.name, a.cat); } } judge(); arm();
}
void Usage::note(const QString &id, const QString &name, const QString &cat) { if (!m_on || !m_rec || id.isEmpty()) return; UsageApp &a = m_day.notes[id]; a.name = name; if (!cat.isEmpty()) a.cat = cat; ++a.h[size_t(clock().time().hour())]; m_dirty = true; }

// ---- Límites ----------------------------------------------------------------------------------------------------
bool Usage::matches(const QVariantMap &l, const QString &id, const QString &cat) const {
    if (l.value("apps").toStringList().contains(id)) return true; const QStringList c = l.value("cats").toStringList(); if (c.isEmpty() || m_allowed.contains(id)) return false;
    if (c.contains("todas")) return true; const QString own = cat.isEmpty() ? m_day.apps.value(id).cat : cat; return c.contains(own.isEmpty() ? QStringLiteral("utilidades") : own);
}
int Usage::used(const QVariantMap &l) const { int t = 0; for (auto i = m_day.apps.cbegin(); i != m_day.apps.cend(); ++i) if (matches(l, i.key())) t += i->total(); return t; }
int Usage::usedToday(const QVariantMap &l) { if (!m_rec) m_day = readDay(clock().date()); return used(l); }
bool Usage::skipped(const QString &key) const { const qint64 t = m_day.skip.value(key, 0); return t < 0 || t > clock().toSecsSinceEpoch(); }
static int allowance(const QVariantMap &l, const QDate &d) { const QVariantList m = l.value("min").toList(); return m.isEmpty() ? -1 : m.value(m.size() == 7 ? d.dayOfWeek() - 1 : 0).toInt() * 60; }
bool Usage::resting(const QVariantMap &down, const QDateTime &t) {
    if (!down.value("on").toBool()) return false; const int a = minutesOf(down.value("from").toString()), b = minutesOf(down.value("to").toString()), n = t.time().hour() * 60 + t.time().minute(); if (a < 0 || b < 0 || a == b) return false;
    const QVariantList days = down.value("days").toList(); const auto day = [&](const QDate &d) { return days.size() != 7 || days[d.dayOfWeek() - 1].toBool(); };
    return a < b ? n >= a && n < b && day(t.date()) : (n >= a && day(t.date())) || (n < b && day(t.date().addDays(-1)));      // pasa de medianoche: manda el día en que empezó
}
QVariantMap Usage::blockFor(const QString &id, const QString &cat) const {
    if (!m_on || always(id)) return {}; const QString name = m_day.apps.value(id).name;
    if (!m_allowed.contains(id) && resting(m_down, clock()) && !skipped(kRest)) return {{"kind", kRest}, {"key", kRest}, {"app", id}, {"name", name}, {"until", m_down.value("to")}};
    for (const QVariant &v : m_limits) { const QVariantMap l = v.toMap(); const QString key = l.value("id").toString(); const int max = allowance(l, clock().date()); if (max < 0 || !l.value("on", true).toBool() || !matches(l, id, cat) || skipped(key) || used(l) < max) continue;
        return {{"kind", "limite"}, {"key", key}, {"app", id}, {"name", name}, {"cats", l.value("cats")}, {"many", l.value("apps").toList().size() + l.value("cats").toList().size() > 1}}; }
    return {};
}
void Usage::judge() {
    QStringList s; if (m_rec && m_on) { const QDate d = clock().date(); if (resting(m_down, clock()) && !skipped(kRest)) s << kRest; for (const QVariant &v : std::as_const(m_limits)) { const QVariantMap l = v.toMap(); const QString key = l.value("id").toString(); const int max = allowance(l, d); if (max >= 0 && l.value("on", true).toBool() && !skipped(key) && used(l) >= max) s << key; } }
    if (const QString now = s.join(','); now != m_shut) { m_shut = now; emit shutChanged(); }
    const QVariantMap b = m_rec && !m_away ? blockFor(m_front) : QVariantMap(); if (b == m_block) return; m_block = b; emit blockChanged();
}
void Usage::ignore(int seconds) { const QString key = m_block.value("key").toString(); if (key.isEmpty()) return; qint64 until = seconds < 0 ? -1 : clock().toSecsSinceEpoch() + seconds;
    // «Por hoy» en el tiempo de inactividad: hasta que acabe, aunque pase de medianoche
    if (seconds < 0 && key == kRest) { const int e = minutesOf(m_down.value("to").toString()); QDateTime end(clock().date(), QTime(e / 60, e % 60)); if (end <= clock()) end = end.addDays(1); until = end.toSecsSinceEpoch(); }
    m_day.skip[key] = until; m_dirty = true; store(); judge(); arm(); }
void Usage::tell() {
    if (!m_rec || !m_on || m_away) return; const QDateTime t = clock();
    if (!m_front.isEmpty() && !always(m_front)) for (const QVariant &v : m_limits) {
        const QVariantMap l = v.toMap(); const QString key = l.value("id").toString(); const int max = allowance(l, t.date()); if (max < 600 || !l.value("on", true).toBool() || m_day.told.contains(key) || !matches(l, m_front)) continue;
        const int left = max - used(l); if (left > 300 || left <= 0) continue; m_day.told << key; m_dirty = true; emit warned("limite", m_day.apps.value(m_front).name, (left + 59) / 60);
    }
    if (!resting(m_down, t) && resting(m_down, t.addSecs(300)) && !m_day.told.contains(kRest)) { m_day.told << kRest; m_dirty = true; emit warned(kRest, {}, 5); }
    // Informe de la semana pasada, la primera vez que se usa el equipo en esta
    if (!m_weekly) return; const QString mark = weekStart(t.date()).toString("yyyy-MM-dd"), path = dir() + "/informe"; if (mark == m_informed) return; m_informed = mark; QFile f(path); if (f.open(QIODevice::ReadOnly)) { if (QString::fromLatin1(f.readAll()) == mark) return; f.close(); }
    if (!f.open(QIODevice::WriteOnly)) return; f.write(mark.toLatin1()); f.close(); const QVariantMap r = report("uso", t.date().addDays(-7), true); if (r.value("days").toInt() < 3) return;
    emit weeklyReport(r.value("average").toInt(), r.value("percent").toInt());
}
void Usage::arm() {        // se despierta justo cuando algo cambia (o cada minuto para guardar); con el equipo parado, nunca
    if (!m_rec || !m_on || m_away || (m_front.isEmpty() && !m_down.value("on").toBool())) { m_tick.stop(); return; } const QDateTime t = clock(); qint64 next = 60; const auto soon = [&](qint64 s) { if (s > 0) next = std::min(next, s); };
    for (const QVariant &v : std::as_const(m_limits)) { const QVariantMap l = v.toMap(); const int max = allowance(l, t.date()); if (max < 0 || !l.value("on", true).toBool() || !matches(l, m_front)) continue; const int left = max - used(l); soon(left); soon(left - 300); const qint64 until = m_day.skip.value(l.value("id").toString()); if (until > 0) soon(until - t.toSecsSinceEpoch()); }
    if (m_down.value("on").toBool()) { soon(60 - t.time().second()); const qint64 until = m_day.skip.value(kRest); if (until > 0) soon(until - t.toSecsSinceEpoch()); } m_tick.start(int(next * 1000 + 30));
}

// ---- Gráfica ----------------------------------------------------------------------------------------------------
QDate Usage::weekStart(const QDate &d) { const int first = QLocale().firstDayOfWeek(); return d.addDays(-((d.dayOfWeek() - first + 7) % 7)); }
QDate Usage::oldest() const { const QStringList l = QDir(dir()).entryList({"2*-*-*.json"}, QDir::Files, QDir::Name); const QDate d = l.isEmpty() ? QDate() : QDate::fromString(l.first().left(10), "yyyy-MM-dd"); return d.isValid() ? d : clock().date(); }
QVariantMap Usage::report(const QString &what, const QDate &day, bool week) const {
    const QDate today = clock().date(), from = week ? weekStart(day) : day; const int days = week ? 7 : 1, n = week ? 7 : 24; struct Bar { int total = 0; QHash<QString, int> cat; }; QList<Bar> bars(n); QMap<QString, UsageApp> apps; int total = 0, seen = 0;
    const auto of = [&](const QDate &d) { return m_rec && d == m_date ? m_day : readDay(d); }; const auto pick = [&](const UsageDay &d) -> const QMap<QString, UsageApp> & { return what == "avisos" ? d.notes : what == "consultas" ? d.opens : d.apps; };
    const auto sum = [&](const UsageDay &d) { int t = 0; if (what == "consultas") { for (int x : d.wakes) t += x; } else for (const UsageApp &a : pick(d)) t += a.total(); return t; };
    for (int i = 0; i < days; ++i) {
        const UsageDay d = of(from.addDays(i)); const int t = sum(d); if (t > 0) ++seen; total += t;
        if (what == "consultas") for (int h = 0; h < 24; ++h) bars[week ? i : h].total += d.wakes[size_t(h)];
        const auto &m = pick(d); for (auto a = m.cbegin(); a != m.cend(); ++a) {
            if (!a->total()) continue; UsageApp &s = apps[a.key()]; if (!a->name.isEmpty()) s.name = a->name; if (!a->cat.isEmpty()) s.cat = a->cat; const QString c = a->cat.isEmpty() ? QStringLiteral("utilidades") : a->cat;
            for (int h = 0; h < 24; ++h) { const int v = a->h[size_t(h)]; if (!v) continue; s.h[size_t(h)] += v; if (what != "consultas") { Bar &b = bars[week ? i : h]; b.total += v; b.cat[c] += v; } } }
    }
    QHash<QString, int> cats, all; for (const Bar &b : std::as_const(bars)) for (auto i = b.cat.cbegin(); i != b.cat.cend(); ++i) cats[i.key()] += i.value();
    // El color de una categoría no cambia al pasar de la semana a uno de sus días: el orden es siempre el de la semana
    if (week) all = cats; else for (int i = 0; i < 7; ++i) { const UsageDay d = of(weekStart(day).addDays(i)); for (const UsageApp &x : pick(d)) all[x.cat.isEmpty() ? QStringLiteral("utilidades") : x.cat] += x.total(); }
    QStringList order = all.keys(); std::sort(order.begin(), order.end(), [&](const QString &a, const QString &b) { return all[a] != all[b] ? all[a] > all[b] : a < b; });
    QVariantList outCats, outBars, outApps; for (const QString &c : std::as_const(order)) outCats << QVariantMap{{"id", c}, {"v", cats[c]}}; int top = 0;
    // Tres colores para las tres categorías que más pesan; el resto, juntas en gris (como macOS)
    for (const Bar &b : std::as_const(bars)) { QVariantList p; int rest = b.total; for (int i = 0; i < 3; ++i) { const int v = i < order.size() ? b.cat.value(order[i]) : 0; p << v; rest -= v; } p << rest; outBars << QVariantMap{{"total", b.total}, {"parts", p}}; top = std::max(top, b.total); }
    QList<QPair<QString, int>> l; for (auto i = apps.cbegin(); i != apps.cend(); ++i) l << qMakePair(i.key(), i->total()); std::stable_sort(l.begin(), l.end(), [](const auto &a, const auto &b) { return a.second > b.second; });
    for (const auto &p : std::as_const(l)) { const UsageApp &a = apps[p.first]; outApps << QVariantMap{{"id", p.first}, {"name", a.name.isEmpty() ? p.first : a.name}, {"cat", a.cat.isEmpty() ? QStringLiteral("utilidades") : a.cat}, {"v", p.second}}; }
    // Media por día con uso, y el cambio respecto al periodo anterior (sin contar hoy a medias)
    const int average = seen ? total / seen : 0; int before = 0, beforeSeen = 0; for (int i = 1; i <= days; ++i) { const int t = sum(of(from.addDays(-i))); if (t > 0) { before += t; ++beforeSeen; } } const int prev = beforeSeen ? before / beforeSeen : 0;
    return {{"bars", outBars}, {"max", top}, {"total", total}, {"average", average}, {"days", seen}, {"percent", prev && average ? qRound(100.0 * (average - prev) / prev) : 0}, {"known", prev > 0}, {"cats", outCats}, {"top", order.mid(0, 3)}, {"apps", outApps}, {"from", from}, {"today", week ? int(from.daysTo(today)) : from == today ? clock().time().hour() : -1}};
}

QString Usage::span(int s) { if (s <= 0) return tr("0 min"); if (s < 60) return tr("menos de 1 min"); const int m = s / 60; return m < 60 ? tr("%1 min").arg(m) : m % 60 ? tr("%1 h %2 min").arg(m / 60).arg(m % 60) : tr("%1 h").arg(m / 60); }
QStringList Usage::cats() { return {"productividad", "social", "entretenimiento", "juegos", "creatividad", "informacion", "desarrollo", "utilidades"}; }      // las de AppIndex
QString Usage::catName(const QString &id) {
    const QHash<QString, QString> n{{"todas", tr("Todas las apps")}, {"productividad", tr("Productividad")}, {"social", tr("Social")}, {"entretenimiento", tr("Entretenimiento")}, {"juegos", tr("Juegos")}, {"creatividad", tr("Creatividad")}, {"informacion", tr("Información y lectura")}, {"desarrollo", tr("Desarrollo")}, {"utilidades", tr("Utilidades")}}; return n.value(id, n["utilidades"]);
}

void Usage::demo() {       // capturas: cinco semanas inventadas, siempre iguales
    struct A { const char *id, *name, *cat; int base, from, to; }; static const A l[] = {{"firefox", "Firefox", "productividad", 34, 9, 23}, {"bc-mail", "Correo", "productividad", 11, 8, 20}, {"bc-music", "Música", "entretenimiento", 19, 16, 23}, {"bc-photos", "Fotos", "creatividad", 13, 11, 21}, {"bc-notes", "Notas", "productividad", 9, 9, 19}, {"bc-files", "Archivos", "utilidades", 6, 9, 22}, {"bc-terminal", "Terminal", "desarrollo", 8, 10, 13}, {"bc-calendar", "Calendario", "productividad", 4, 8, 18}, {"bc-camera", "Cámara", "creatividad", 3, 17, 20}};
    QDir().mkpath(dir()); const QDateTime now = clock(); quint32 r = 7; if (!QDir(dir()).entryList({"2*-*-*.json"}, QDir::Files).isEmpty()) { load(); ++m_rev; emit changed(); emit dataChanged(); return; /* nunca encima de datos de verdad */ } const auto rnd = [&](int n) { r = r * 1103515245u + 12345u; return int((r >> 16) % quint32(n)); };
    for (int d = 34; d >= 0; --d) { const QDate day = now.date().addDays(-d); UsageDay u; for (const A &a : l) for (int h = a.from; h < a.to; ++h) { if (d == 0 && h > now.time().hour()) break; const bool rest = day.dayOfWeek() > 5; const int v = std::max(0, (a.base * (rest ? 7 : 12) / 10 + rnd(9) - 6 - (h == 14 || h == 15 ? a.base : 0)) * 60 * (rnd(3) ? 1 : 0)); if (!v) continue; UsageApp &x = u.apps[a.id]; x.name = a.name; x.cat = a.cat; x.h[size_t(h)] = std::min(1700, v); if (!rnd(5)) { UsageApp &y = u.notes[a.id]; y.name = a.name; y.cat = a.cat; y.h[size_t(h)] += 1 + rnd(3); } if (!rnd(6)) { UsageApp &z = u.opens[a.id]; z.name = a.name; z.cat = a.cat; ++z.h[size_t(h)]; ++u.wakes[size_t(h)]; } }
        for (int h = 0; h < 24; ++h) { int t = 0; for (const UsageApp &x : std::as_const(u.apps)) t += x.h[size_t(h)]; if (t > 3300) for (UsageApp &x : u.apps) x.h[size_t(h)] = int(qint64(x.h[size_t(h)]) * 3300 / t); }
        QFile f(fileOf(day)); if (f.open(QIODevice::WriteOnly)) f.write(u.write()); }
    m_on = true; m_limits = {QVariantMap{{"id", "a"}, {"on", true}, {"apps", QStringList{"bc-music"}}, {"cats", QStringList()}, {"min", QVariantList{60, 60, 60, 60, 90, 120, 120}}}, QVariantMap{{"id", "b"}, {"on", true}, {"apps", QStringList()}, {"cats", QStringList{"juegos", "entretenimiento"}}, {"min", QVariantList{120, 120, 120, 120, 120, 120, 120}}}}; ++m_rev; emit changed(); emit dataChanged();
}
