#include "ical.h"
#include <QHash>
#include <QMutex>
#include <QRegularExpression>
#include <QSet>
#include <QUuid>
#include <algorithm>

// ---- Texto ----------------------------------------------------------------------------------------------------
QString IcalProp::text() const {
    QString o; o.reserve(value.size());
    for (int i = 0; i < value.size(); ++i) {
        if (value[i] == '\\' && i + 1 < value.size()) { const QChar c = value[++i]; o += c == 'n' || c == 'N' ? QChar('\n') : c; }
        else o += value[i];
    }
    return o;
}
QString IcalComp::escape(const QString &t) {
    QString o; o.reserve(t.size() + 8);
    for (const QChar c : t) { if (c == '\\' || c == ',' || c == ';') { o += '\\'; o += c; } else if (c == '\n') o += "\\n"; else if (c != '\r') o += c; }
    return o;
}
const IcalProp *IcalComp::prop(const QString &n) const { for (const IcalProp &p : props) if (p.name == n) return &p; return nullptr; }
QString IcalComp::text(const QString &n) const { const IcalProp *p = prop(n); return p ? p->text() : QString(); }
void IcalComp::drop(const QString &n) { for (int i = props.size() - 1; i >= 0; --i) if (props[i].name == n) props.removeAt(i); }
void IcalComp::set(const QString &n, const QString &value, const QMap<QString, QString> &params) {
    if (value.isEmpty()) { drop(n); return; }
    for (int i = 0; i < props.size(); ++i) if (props[i].name == n) {
        props[i].value = value; props[i].params = params;
        for (int j = props.size() - 1; j > i; --j) if (props[j].name == n) props.removeAt(j);
        return;
    }
    props.append({n, params, value});
}
void IcalComp::setText(const QString &n, const QString &t) { set(n, escape(t)); }
QList<const IcalComp *> IcalComp::all(const QString &n) const { QList<const IcalComp *> o; for (const IcalComp &c : comps) if (c.name == n) o << &c; return o; }

static bool readLine(const QString &l, IcalProp &p) {
    // NOMBRE;PARAM="a:b";OTRO=c:valor
    int i = 0; bool q = false; QString cur, key; QStringList parts;
    for (; i < l.size(); ++i) {
        const QChar c = l[i];
        if (c == '"') { q = !q; continue; }
        if (!q && c == ':') break;
        if (!q && c == ';') { parts << cur; cur.clear(); continue; }
        cur += c;
    }
    if (i >= l.size()) return false;
    parts << cur; p.name = parts[0].toUpper().section('.', -1); if (parts[0].contains('.')) p.group = parts[0].section('.', 0, 0); p.value = l.mid(i + 1);
    for (int k = 1; k < parts.size(); ++k) { const QString n = parts[k].section('=', 0, 0).toUpper(), v = parts[k].section('=', 1); QString &at = p.params[n]; at = n == "TYPE" && !at.isEmpty() ? at + ',' + v : v; }     // «TYPE=HOME;TYPE=FAX» son dos
    return !p.name.isEmpty();
}
IcalComp IcalComp::parse(const QByteArray &data, bool *ok) {
    if (ok) *ok = false;
    // Se unen las líneas partidas: un salto seguido de espacio o tabulador no es un salto
    QByteArray d = data; d.replace("\r\n", "\n"); d.replace("\n ", ""); d.replace("\n\t", "");
    IcalComp root; QList<IcalComp> stack;
    int from = 0;
    while (from < d.size()) {
        int e = d.indexOf('\n', from); if (e < 0) e = d.size();
        const QString l = QString::fromUtf8(d.constData() + from, e - from); from = e + 1;
        IcalProp p; if (l.isEmpty() || !readLine(l, p)) continue;
        if (p.name == "BEGIN") { if (stack.size() > 8) return {}; stack.append(IcalComp{p.value.trimmed().toUpper(), {}, {}}); }
        else if (p.name == "END") {
            if (stack.isEmpty() || stack.last().name != p.value.trimmed().toUpper()) return {};
            const IcalComp done = stack.takeLast();
            if (stack.isEmpty()) { if (ok) *ok = true; return done; }
            stack.last().comps.append(done);
        } else if (!stack.isEmpty()) stack.last().props.append(p);
    }
    return {};
}
static void fold(QByteArray &out, const QByteArray &line) {
    // Como mucho 75 octetos por línea, sin partir un carácter UTF-8
    int i = 0, max = 75;
    while (line.size() - i > max) { int n = max; while (n > 1 && (uchar(line[i + n]) & 0xC0) == 0x80) --n; out += line.mid(i, n) + "\r\n "; i += n; max = 74; }
    out += line.mid(i) + "\r\n";
}
static void writeComp(QByteArray &out, const IcalComp &c) {
    out += "BEGIN:" + c.name.toUtf8() + "\r\n";
    for (const IcalProp &p : c.props) {
        QString l = p.group.isEmpty() ? p.name : p.group + '.' + p.name;
        for (auto it = p.params.cbegin(); it != p.params.cend(); ++it) {
            QString v = it.value(); v.remove('"').remove('\n'); if (it.key() == "TYPE") { for (const QString &t : v.split(',')) l += ";TYPE=" + t; continue; }
            l += ';' + it.key() + '=' + (v.contains(':') || v.contains(';') || v.contains(',') ? '"' + v + '"' : v);
        }
        QString v = p.value; v.remove('\r').replace('\n', "\\n");
        fold(out, (l + ':' + v).toUtf8());
    }
    for (const IcalComp &k : c.comps) writeComp(out, k);
    out += "END:" + c.name.toUtf8() + "\r\n";
}
QByteArray IcalComp::toBytes() const { QByteArray o; writeComp(o, *this); return o; }

// ---- Fechas ---------------------------------------------------------------------------------------------------
QTimeZone Ical::systemZone() { const QTimeZone z = QTimeZone::systemTimeZone(); return z.isValid() ? z : QTimeZone::utc(); }
QTimeZone IcalTime::zone(const QString &tzid) {
    if (tzid.isEmpty()) return Ical::systemZone();
    static QHash<QString, QTimeZone> known; static QMutex lock; QMutexLocker l(&lock);
    if (auto it = known.constFind(tzid); it != known.cend()) return *it;
    QTimeZone z(tzid.toUtf8());
    if (!z.isValid()) { const QByteArray i = QTimeZone::windowsIdToDefaultIanaId(tzid.toUtf8()); if (!i.isEmpty()) z = QTimeZone(i); }
    // «/freeassociation.sourceforge.net/Europe/Madrid»: vale lo del final
    if (!z.isValid() && tzid.count('/') > 1) z = QTimeZone(tzid.section('/', -2).toUtf8());
    if (!z.isValid()) z = Ical::systemZone();
    known.insert(tzid, z); return z;
}
IcalTime IcalTime::parse(const QString &v0, const QString &tzid, bool date) {
    IcalTime t; const QString v = v0.trimmed();
    const QDate d = QDate::fromString(v.left(8), "yyyyMMdd"); if (!d.isValid()) return t;
    if (date || v.size() < 15) { t.allDay = true; t.at = QDateTime(d, QTime(0, 0), Qt::UTC); return t; }
    const QTime h = QTime::fromString(v.mid(9, 6), "HHmmss"); if (!h.isValid()) return t;
    t.at = v.endsWith('Z') ? QDateTime(d, h, Qt::UTC) : QDateTime(d, h, zone(tzid));
    return t;
}
IcalTime IcalTime::read(const IcalProp &p) { return parse(p.value, p.params.value("TZID"), p.params.value("VALUE") == "DATE"); }
void IcalTime::write(IcalComp &c, const QString &name) const {
    if (allDay) c.set(name, at.date().toString("yyyyMMdd"), {{"VALUE", "DATE"}});
    else if (at.timeSpec() == Qt::TimeZone && at.timeZone() != QTimeZone::utc()) c.set(name, at.toString("yyyyMMdd'T'HHmmss"), {{"TZID", QString::fromUtf8(at.timeZone().id())}});
    else c.set(name, at.toUTC().toString("yyyyMMdd'T'HHmmss'Z'"));
}
QString IcalTime::key() const { return allDay ? at.date().toString("yyyyMMdd") : at.toUTC().toString("yyyyMMdd'T'HHmmss'Z'"); }

// ---- Repeticiones ---------------------------------------------------------------------------------------------
static const QStringList kDays{"MO", "TU", "WE", "TH", "FR", "SA", "SU"};
Rrule Rrule::parse(const QString &v) {
    Rrule r;
    const auto ints = [](const QString &s) { QList<int> o; for (const QString &x : s.split(',')) { bool ok; const int n = x.toInt(&ok); if (ok) o << n; } return o; };
    for (const QString &part : v.trimmed().toUpper().split(';', Qt::SkipEmptyParts)) {
        const QString k = part.section('=', 0, 0), x = part.section('=', 1);
        if (k == "FREQ") r.freq = x == "DAILY" ? Daily : x == "WEEKLY" ? Weekly : x == "MONTHLY" ? Monthly : x == "YEARLY" ? Yearly : None;
        else if (k == "INTERVAL") r.interval = qBound(1, x.toInt(), 1000);
        else if (k == "COUNT") r.count = qBound(0, x.toInt(), 100000);
        else if (k == "UNTIL") { const IcalTime t = IcalTime::parse(x, {}, x.size() < 15); r.until = t.at; r.untilDate = t.allDay; }
        else if (k == "BYDAY") { for (const QString &d : x.split(',')) { const int i = kDays.indexOf(d.right(2)); if (i >= 0) r.byDay.append({d.left(d.size() - 2).toInt(), i + 1}); } }
        else if (k == "BYMONTHDAY") r.byMonthDay = ints(x);
        else if (k == "BYMONTH") r.byMonth = ints(x);
        else if (k == "BYSETPOS") r.bySetPos = ints(x);
        else if (k == "BYYEARDAY") r.byYearDay = ints(x);
        else if (k == "BYWEEKNO") r.byWeekNo = ints(x);
        else if (k == "WKST") r.wkst = qMax(0, int(kDays.indexOf(x))) + 1;
    }
    return r;
}
QString Rrule::toString() const {
    if (freq == None) return {};
    const auto join = [](const QList<int> &l) { QStringList s; for (int i : l) s << QString::number(i); return s.join(','); };
    QString o = QStringLiteral("FREQ=") + (freq == Daily ? "DAILY" : freq == Weekly ? "WEEKLY" : freq == Monthly ? "MONTHLY" : "YEARLY");
    if (interval > 1) o += ";INTERVAL=" + QString::number(interval);
    if (count) o += ";COUNT=" + QString::number(count);
    if (until.isValid()) o += ";UNTIL=" + (untilDate ? until.date().toString("yyyyMMdd") : until.toUTC().toString("yyyyMMdd'T'HHmmss'Z'"));
    if (!byDay.isEmpty()) { QStringList s; for (const auto &d : byDay) s << (d.first ? QString::number(d.first) : QString()) + kDays[d.second - 1]; o += ";BYDAY=" + s.join(','); }
    if (!byMonthDay.isEmpty()) o += ";BYMONTHDAY=" + join(byMonthDay);
    if (!byMonth.isEmpty()) o += ";BYMONTH=" + join(byMonth);
    if (!byYearDay.isEmpty()) o += ";BYYEARDAY=" + join(byYearDay);
    if (!byWeekNo.isEmpty()) o += ";BYWEEKNO=" + join(byWeekNo);
    if (!bySetPos.isEmpty()) o += ";BYSETPOS=" + join(bySetPos);
    if (wkst != 1) o += ";WKST=" + kDays[wkst - 1];
    return o;
}
// Días que cumplen BYDAY dentro de [a, b]; el orden (2TU, -1FR) cuenta dentro de ese tramo
static void weekdaysIn(QSet<QDate> &out, const QDate &a, const QDate &b, const QList<QPair<int, int>> &days) {
    for (const auto &d : days) {
        const QDate first = a.addDays((d.second - a.dayOfWeek() + 7) % 7);
        if (d.first == 0) { for (QDate x = first; x <= b; x = x.addDays(7)) out.insert(x); }
        else if (d.first > 0) { const QDate x = first.addDays(7 * (d.first - 1)); if (x <= b) out.insert(x); }
        else { const QDate last = b.addDays(-((b.dayOfWeek() - d.second + 7) % 7)), x = last.addDays(7 * (d.first + 1)); if (x >= a) out.insert(x); }
    }
}
static QDate weekStart(const QDate &d, int wkst) { return d.addDays(-((d.dayOfWeek() - wkst + 7) % 7)); }
// Primer día de la semana 1 del año: la primera con al menos cuatro días dentro
static QDate weekOne(int year, int wkst) { const QDate s = weekStart(QDate(year, 1, 1), wkst); return s.daysTo(QDate(year, 1, 1)) >= 4 ? s.addDays(7) : s; }

QList<QDateTime> Rrule::expand(const QDateTime &start, const QDateTime &from, const QDateTime &to, bool allDay) const {
    QList<QDateTime> out;
    if (freq == None || !start.isValid()) { if (start >= from && start <= to) out << start; return out; }
    const QDate s = start.date(); const QTime h = start.time();
    const auto at = [&](const QDate &d) { return start.timeSpec() == Qt::TimeZone ? QDateTime(d, h, start.timeZone()) : QDateTime(d, h, start.timeSpec()); };
    const auto past = [&](const QDateTime &t) { return until.isValid() && (untilDate ? t.date() > until.date() : allDay ? t.date() > until.toTimeZone(Ical::systemZone()).date() : t > until); };
    // Sin COUNT se salta directamente cerca del tramo pedido: un evento diario de hace diez años no se recorre entero
    int period = 0;
    if (!count && from > start) {
        const qint64 days = qMax<qint64>(0, start.daysTo(from) - 1);
        const qint64 n = freq == Daily ? days : freq == Weekly ? days / 7 - 1 : freq == Monthly ? days / 31 - 1 : days / 366 - 1;
        period = int(qMax<qint64>(0, n / interval - 1));
    }
    int seen = 0, empty = 0;
    for (;; ++period) {
        QSet<QDate> set; QDate a, b; const int step = period * interval;
        if (freq == Daily) {
            a = b = s.addDays(step); bool ok = true;
            if (!byMonth.isEmpty()) ok = byMonth.contains(a.month());
            if (ok && !byMonthDay.isEmpty()) ok = byMonthDay.contains(a.day()) || byMonthDay.contains(a.day() - a.daysInMonth() - 1);
            if (ok && !byDay.isEmpty()) ok = std::any_of(byDay.cbegin(), byDay.cend(), [&](const auto &d) { return d.second == a.dayOfWeek(); });
            if (ok) set.insert(a);
        } else if (freq == Weekly) {
            a = weekStart(s, wkst).addDays(7 * step); b = a.addDays(6);
            if (byDay.isEmpty()) set.insert(a.addDays((s.dayOfWeek() - a.dayOfWeek() + 7) % 7));
            else { QList<QPair<int, int>> d = byDay; for (auto &x : d) x.first = 0; weekdaysIn(set, a, b, d); }
            if (!byMonth.isEmpty()) { const QSet<QDate> c = set; for (const QDate &x : c) if (!byMonth.contains(x.month())) set.remove(x); }
        } else if (freq == Monthly) {
            const int m = s.month() - 1 + step; a = QDate(s.year() + m / 12, m % 12 + 1, 1); b = QDate(a.year(), a.month(), a.daysInMonth());
            if (byMonth.isEmpty() || byMonth.contains(a.month())) {
                if (!byMonthDay.isEmpty()) {
                    for (int d : byMonthDay) { const int n = d < 0 ? a.daysInMonth() + d + 1 : d; if (n >= 1 && n <= a.daysInMonth()) set.insert(QDate(a.year(), a.month(), n)); }
                    if (!byDay.isEmpty()) { const QSet<QDate> c = set; for (const QDate &x : c) if (std::none_of(byDay.cbegin(), byDay.cend(), [&](const auto &d) { return d.second == x.dayOfWeek(); })) set.remove(x); }
                } else if (!byDay.isEmpty()) weekdaysIn(set, a, b, byDay);
                else if (s.day() <= a.daysInMonth()) set.insert(QDate(a.year(), a.month(), s.day()));
            }
        } else {
            const int y = s.year() + step; a = QDate(y, 1, 1); b = QDate(y, 12, 31);
            if (!byYearDay.isEmpty()) { for (int d : byYearDay) { const int n = d < 0 ? a.daysInYear() + d + 1 : d; if (n >= 1 && n <= a.daysInYear()) set.insert(a.addDays(n - 1)); } }
            else if (!byWeekNo.isEmpty()) {
                const QDate w1 = weekOne(y, wkst); const int weeks = int(w1.daysTo(weekOne(y + 1, wkst)) / 7);
                for (int w : byWeekNo) { const int n = w < 0 ? weeks + w + 1 : w; if (n < 1 || n > weeks) continue; const QDate ws = w1.addDays(7 * (n - 1));
                    if (byDay.isEmpty()) set.insert(ws.addDays((s.dayOfWeek() - ws.dayOfWeek() + 7) % 7)); else { QList<QPair<int, int>> d = byDay; for (auto &x : d) x.first = 0; weekdaysIn(set, ws, ws.addDays(6), d); } }
            } else if (!byMonth.isEmpty() || !byMonthDay.isEmpty()) {
                QList<int> months = byMonth; if (months.isEmpty()) for (int m = 1; m <= 12; ++m) months << m;
                for (int m : months) {
                    if (m < 1 || m > 12) continue;
                    const QDate ma(y, m, 1), mb(y, m, ma.daysInMonth());
                    if (!byMonthDay.isEmpty()) { for (int d : byMonthDay) { const int n = d < 0 ? ma.daysInMonth() + d + 1 : d; if (n < 1 || n > ma.daysInMonth()) continue; const QDate x(y, m, n);
                        if (byDay.isEmpty() || std::any_of(byDay.cbegin(), byDay.cend(), [&](const auto &k) { return k.second == x.dayOfWeek(); })) set.insert(x); } }
                    else if (!byDay.isEmpty()) weekdaysIn(set, ma, mb, byDay);
                    else if (s.day() <= ma.daysInMonth()) set.insert(QDate(y, m, s.day()));
                }
            } else if (!byDay.isEmpty()) weekdaysIn(set, a, b, byDay);
            else if (const QDate x(y, s.month(), s.day()); x.isValid()) set.insert(x);
        }
        QList<QDate> l(set.cbegin(), set.cend()); std::sort(l.begin(), l.end());
        if (!bySetPos.isEmpty()) { QList<QDate> p; for (int n : bySetPos) { const int i = n > 0 ? n - 1 : int(l.size()) + n; if (i >= 0 && i < l.size() && !p.contains(l[i])) p << l[i]; } std::sort(p.begin(), p.end()); l = p; }
        for (const QDate &d : std::as_const(l)) {
            if (d < s) continue;
            const QDateTime t = at(d);
            if (past(t) || (count && seen >= count)) return out;
            ++seen;
            if (t > to) return out;
            if (t >= from) out << t;
        }
        // El tramo empieza ya después de lo pedido, o la regla no da nunca nada (30 de febrero)
        if (a.isValid() && a > to.date().addDays(1)) return out;
        if (l.isEmpty()) { if (++empty > 1500) return out; } else empty = 0;
        if (out.size() > 20000) return out;
    }
}

// ---- Lo que envuelve a un evento ------------------------------------------------------------------------------
IcalComp Ical::calendar() { return {"VCALENDAR", {{"VERSION", {}, "2.0"}, {"PRODID", {}, "-//BC OS//Calendario//ES"}}, {}}; }
QString Ical::uid() { return QUuid::createUuid().toString(QUuid::WithoutBraces).toUpper(); }
static QString offset(int secs) { const int m = qAbs(secs) / 60; return (secs < 0 ? "-" : "+") + QString("%1%2").arg(m / 60, 2, 10, QChar('0')).arg(m % 60, 2, 10, QChar('0')); }
IcalComp Ical::timezone(const QTimeZone &z, const QDate &near) {
    IcalComp tz{"VTIMEZONE", {{"TZID", {}, QString::fromUtf8(z.id())}}, {}};
    const QDateTime jan(QDate(near.year(), 1, 1), QTime(0, 0), Qt::UTC);
    const QTimeZone::OffsetDataList l = z.hasTransitions() ? z.transitions(jan, jan.addYears(1)) : QTimeZone::OffsetDataList();
    int before = z.offsetFromUtc(jan);
    if (l.size() != 2) {
        IcalComp c{"STANDARD", {}, {}}; const int o = z.offsetFromUtc(QDateTime(near, QTime(12, 0), Qt::UTC));
        c.props = {{"DTSTART", {}, "19700101T000000"}, {"TZOFFSETFROM", {}, offset(o)}, {"TZOFFSETTO", {}, offset(o)}, {"TZNAME", {}, z.abbreviation(QDateTime(near, QTime(12, 0), Qt::UTC))}};
        tz.comps << c; return tz;
    }
    for (const QTimeZone::OffsetData &t : l) {
        // «El último domingo de marzo»: la regla se deduce de la fecha del cambio de ese año
        const QDateTime w = t.atUtc.addSecs(before); const QDate d = QDate(w.toUTC().date()); const int ord = d.day() + 7 > d.daysInMonth() ? -1 : (d.day() - 1) / 7 + 1;
        IcalComp c{t.daylightTimeOffset ? "DAYLIGHT" : "STANDARD", {}, {}};
        QSet<QDate> first; weekdaysIn(first, QDate(1970, d.month(), 1), QDate(1970, d.month(), d.daysInMonth()), {{ord, d.dayOfWeek()}});
        c.props = {{"DTSTART", {}, (first.isEmpty() ? QDate(1970, d.month(), 1) : *first.cbegin()).toString("yyyyMMdd") + 'T' + w.toUTC().time().toString("HHmmss")}, {"RRULE", {}, QString("FREQ=YEARLY;BYMONTH=%1;BYDAY=%2%3").arg(d.month()).arg(ord).arg(kDays[d.dayOfWeek() - 1])},
                   {"TZOFFSETFROM", {}, offset(before)}, {"TZOFFSETTO", {}, offset(t.offsetFromUtc)}, {"TZNAME", {}, t.abbreviation}};
        before = t.offsetFromUtc; tz.comps << c;
    }
    return tz;
}
void Ical::addTimezones(IcalComp &cal) {
    QMap<QString, QDate> need; QSet<QString> have;
    for (const IcalComp &c : std::as_const(cal.comps)) {
        if (c.name == "VTIMEZONE") have.insert(c.text("TZID"));
        else for (const IcalProp &p : c.props) if (const QString id = p.params.value("TZID"); !id.isEmpty() && !need.contains(id)) need.insert(id, QDate::fromString(p.value.left(8), "yyyyMMdd"));
    }
    for (auto it = need.cbegin(); it != need.cend(); ++it) if (!have.contains(it.key())) if (const QTimeZone z(it.key().toUtf8()); z.isValid()) cal.comps.prepend(timezone(z, it.value().isValid() ? it.value() : QDate::currentDate()));
}
int Ical::durationSecs(const QString &v) {
    static const QRegularExpression re("^([+-]?)P(?:(\\d+)W)?(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:(\\d+)S)?)?$");
    const auto m = re.match(v.trimmed().toUpper()); if (!m.hasMatch()) return 0;
    const int s = m.captured(2).toInt() * 604800 + m.captured(3).toInt() * 86400 + m.captured(4).toInt() * 3600 + m.captured(5).toInt() * 60 + m.captured(6).toInt();
    return m.captured(1) == "-" ? -s : s;
}
QString Ical::duration(int secs) {
    const int s = qAbs(secs); QString o = secs < 0 ? "-P" : "P";
    if (s % 86400 == 0 && s) return o + QString::number(s / 86400) + "D";
    o += "T"; if (s / 3600) o += QString::number(s / 3600) + "H"; if (s % 3600 / 60) o += QString::number(s % 3600 / 60) + "M"; if (s % 60 || !s) o += QString::number(s % 60) + "S";
    return o;
}
