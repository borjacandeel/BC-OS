#include "ical.h"
#include <QRegularExpression>
#include <algorithm>
#include <functional>

static const QString kDay = QStringLiteral("yyyy-MM-dd");
static bool isUtc(const QTimeZone &z) { return z == QTimeZone::utc() || z.id() == "UTC"; }

// ---- Leer eventos -------------------------------------------------------------------------------------------------
static QString tzOf(const IcalProp &p) {
    if (p.value.trimmed().endsWith('Z')) return QStringLiteral("UTC");
    const QString id = p.params.value("TZID"); return id.isEmpty() ? QString() : QString::fromUtf8(IcalTime::zone(id).id());
}
static QVariantList alarmsOf(const IcalComp &c, const QDateTime &start, const QDateTime &end) {
    QVariantList o;
    for (const IcalComp *a : c.all("VALARM")) {
        const IcalProp *t = a->prop("TRIGGER"); if (!t || a->text("ACTION") == "NONE" || a->text("ACTION") == "EMAIL") continue;
        qint64 secs;
        if (t->params.value("VALUE") == "DATE-TIME") { const IcalTime x = IcalTime::read(*t); if (!x.valid() || x.at.date().year() < 1990) continue; secs = start.secsTo(x.at); }
        else { secs = Ical::durationSecs(t->value); if (t->params.value("RELATED") == "END") secs += start.secsTo(end); }
        const int m = int(-secs / 60); if (!o.contains(m) && o.size() < 8) o << m;
    }
    return o;
}
static QVariantMap readEvent(const IcalComp &c) {
    QVariantMap e; const IcalProp *ds = c.prop("DTSTART"); if (!ds) return e;
    const IcalTime s = IcalTime::read(*ds); if (!s.valid()) return e;
    QString title = c.text("SUMMARY").trimmed(); e["title"] = title; e["uid"] = c.text("UID");
    e["date"] = s.at.date().toString(kDay); e["time"] = s.allDay ? QString() : s.at.time().toString("HH:mm");
    if (!s.allDay) if (const QString z = tzOf(*ds); !z.isEmpty()) e["tz"] = z;
    IcalTime end; if (const IcalProp *de = c.prop("DTEND")) end = IcalTime::read(*de);
    const int d = c.prop("DURATION") ? Ical::durationSecs(c.prop("DURATION")->value) : 0;
    if (s.allDay) e["days"] = qMax(1, end.valid() ? int(s.at.date().daysTo(end.at.date())) : d / 86400);
    else e["dur"] = int(qMax<qint64>(0, end.valid() ? s.at.secsTo(end.at) : d) / 60);
    for (const auto &[k, n] : {std::pair{"place", "LOCATION"}, std::pair{"notes", "DESCRIPTION"}, std::pair{"url", "URL"}}) if (const QString t = c.text(n); !t.trimmed().isEmpty()) e[k] = t.left(20000);
    if (const QVariantList a = alarmsOf(c, s.at, end.valid() ? end.at : s.at.addSecs(d)); !a.isEmpty()) e["alarms"] = a;
    static const QRegularExpression hex("^#[0-9A-Fa-f]{6}"); if (const auto m = hex.match(c.text("X-BC-COLOR")); m.hasMatch()) e["color"] = m.captured(0);
    QVariantList guests;
    for (const IcalProp &p : c.props) if (p.name == "ATTENDEE" && guests.size() < 60) {
        QString mail = p.value; mail.remove(QRegularExpression("^mailto:", QRegularExpression::CaseInsensitiveOption));
        guests << QVariantMap{{"name", p.params.value("CN", mail)}, {"mail", mail}, {"status", p.params.value("PARTSTAT").toLower()}};
    }
    if (!guests.isEmpty()) e["guests"] = guests;
    if (const IcalProp *o = c.prop("ORGANIZER")) e["organizer"] = o->params.value("CN", QString(o->value).remove(QRegularExpression("^mailto:", QRegularExpression::CaseInsensitiveOption)));
    if (c.text("STATUS") == "CANCELLED") e["off"] = true;
    return e;
}
// Día de una repetición, en la zona del evento principal: así se nombran las excepciones
static QString keyOf(const IcalProp &p, const QString &one, const QVariantMap &master) {
    IcalTime t = IcalTime::parse(one, p.params.value("TZID"), p.params.value("VALUE") == "DATE"); if (!t.valid()) return {};
    if (!t.allDay && !master.value("time").toString().isEmpty()) t.at = t.at.toTimeZone(master.value("tz").toString().isEmpty() ? Ical::systemZone() : IcalTime::zone(master.value("tz").toString()));
    return t.at.date().toString(kDay);
}
QVariantList Ical::events(const IcalComp &cal) {
    QStringList order; QMap<QString, QVariantMap> by; QMap<QString, QList<const IcalComp *>> parts;
    for (const IcalComp *c : cal.all("VEVENT")) {
        const QString uid = c->text("UID");
        if (c->prop("RECURRENCE-ID")) { parts[uid] << c; if (!order.contains(uid)) order << uid; continue; }
        QVariantMap e = readEvent(*c); if (e.isEmpty()) continue;
        if (const IcalProp *r = c->prop("RRULE"); r && !r->value.isEmpty()) e["rrule"] = r->value;
        QStringList ex; QVariantMap over;
        for (const IcalProp &p : c->props) {
            if (p.name == "EXDATE") for (const QString &x : p.value.split(',')) { const QString k = keyOf(p, x, e); if (!k.isEmpty() && !ex.contains(k)) ex << k; }
            if (p.name == "RDATE" && p.params.value("VALUE") != "PERIOD") for (const QString &x : p.value.split(',')) if (const QString k = keyOf(p, x, e); !k.isEmpty()) { over[k] = QVariantMap{{"date", k}, {"rdate", true}}; if (!e.contains("rrule")) e["rrule"] = "FREQ=DAILY;COUNT=1"; }
        }
        if (!ex.isEmpty()) { ex.sort(); e["ex"] = ex; }
        if (!over.isEmpty()) e["over"] = over;
        if (!order.contains(uid)) order << uid;
        by[uid] = e;
    }
    QVariantList out;
    for (const QString &uid : std::as_const(order)) {
        const bool alone = !by.contains(uid); QVariantMap e = by.value(uid); QVariantMap over = e.value("over").toMap();
        for (const IcalComp *c : parts.value(uid)) {
            QVariantMap o = readEvent(*c); if (o.isEmpty()) continue;
            // Una invitación a una sola repetición llega sin el evento principal
            if (alone) { if (e.isEmpty()) e = o; continue; }
            const QString k = keyOf(*c->prop("RECURRENCE-ID"), c->prop("RECURRENCE-ID")->value, e); if (k.isEmpty()) continue;
            if (o.value("off").toBool()) { over[k] = QVariantMap{{"dead", true}}; continue; }
            QVariantMap d{{"date", o.value("date")}};
            for (const char *f : {"title", "time", "tz", "dur", "days", "place", "notes", "url", "alarms", "color"}) if (o.value(f) != e.value(f)) d[f] = o.contains(f) ? o.value(f) : QVariant(QString());
            over[k] = d;
        }
        if (!over.isEmpty()) e["over"] = over;
        if (!e.isEmpty()) out << e;
    }
    return out;
}

// ---- Escribir eventos ---------------------------------------------------------------------------------------------
static IcalTime startOf(const QVariantMap &e) {
    IcalTime t; const QDate d = QDate::fromString(e.value("date").toString(), kDay); const QString h = e.value("time").toString(), tz = e.value("tz").toString();
    if (h.isEmpty()) { t.allDay = true; t.at = QDateTime(d, QTime(0, 0), Qt::UTC); return t; }
    const QTimeZone z = tz.isEmpty() ? Ical::systemZone() : IcalTime::zone(tz); t.at = isUtc(z) ? QDateTime(d, QTime::fromString(h, "HH:mm"), Qt::UTC) : QDateTime(d, QTime::fromString(h, "HH:mm"), z);
    return t;
}
static void putAlarms(IcalComp &c, const QVariant &v, const QString &text, bool todo) {
    c.comps.erase(std::remove_if(c.comps.begin(), c.comps.end(), [](const IcalComp &a) { return a.name == "VALARM" && a.text("ACTION") != "EMAIL"; }), c.comps.end());
    for (const QVariant &m : v.toList()) {
        IcalComp a{"VALARM", {}, {}}; a.set("ACTION", "DISPLAY"); a.setText("DESCRIPTION", text.isEmpty() ? QStringLiteral("Aviso") : text);
        a.set("TRIGGER", Ical::duration(-m.toInt() * 60), todo ? QMap<QString, QString>{{"RELATED", "END"}} : QMap<QString, QString>{}); a.set("UID", Ical::uid()); c.comps << a;
    }
}
static void putTimes(IcalComp &c, const QVariantMap &e) {
    const IcalTime s = startOf(e); s.write(c, "DTSTART"); c.drop("DURATION");
    IcalTime end = s; end.at = s.allDay ? s.at.addDays(qMax(1, e.value("days").toInt())) : s.at.addSecs(60 * qint64(e.contains("dur") ? e.value("dur").toInt() : 60));
    end.write(c, "DTEND");
}
static void stamp(IcalComp &c) { const QString now = QDateTime::currentDateTimeUtc().toString("yyyyMMdd'T'HHmmss'Z'"); c.set("DTSTAMP", now); c.set("LAST-MODIFIED", now); if (!c.prop("CREATED")) c.set("CREATED", now); }
static void putPlain(IcalComp &c, const QVariantMap &e, const std::function<bool(const char *)> &has) {
    if (has("title")) c.setText("SUMMARY", e.value("title").toString());
    if (has("place")) { c.setText("LOCATION", e.value("place").toString()); c.drop("X-APPLE-STRUCTURED-LOCATION"); }
    if (has("notes")) { c.setText("DESCRIPTION", e.value("notes").toString()); c.drop("X-ALT-DESC"); }
    if (has("url")) c.set("URL", e.value("url").toString());
    if (has("color")) c.set("X-BC-COLOR", e.value("color").toString());
}
void Ical::applyEvent(IcalComp &cal, const QVariantMap &e, const QStringList &fields) {
    const bool all = fields.contains("*"); const auto has = [&](const char *f) { return all || fields.contains(QLatin1String(f)); };
    if (cal.name != "VCALENDAR") cal = calendar();
    const QString uid = e.value("uid").toString(); int mi = -1;
    for (int i = 0; i < cal.comps.size(); ++i) if (cal.comps[i].name == "VEVENT" && !cal.comps[i].prop("RECURRENCE-ID")) { mi = i; break; }
    if (mi < 0) { IcalComp n{"VEVENT", {}, {}}; n.set("UID", uid.isEmpty() ? Ical::uid() : uid); cal.comps << n; mi = cal.comps.size() - 1; }
    IcalComp m = cal.comps.takeAt(mi); const QVariantMap was = readEvent(m); QList<IcalComp> parts;
    for (int i = cal.comps.size() - 1; i >= 0; --i) if (cal.comps[i].name == "VEVENT") parts.prepend(cal.comps.takeAt(i));
    const bool times = has("date") || has("time") || has("dur") || has("days") || has("tz");
    putPlain(m, e, has);
    if (times) { putTimes(m, e); m.set("SEQUENCE", QString::number(m.text("SEQUENCE").toInt() + (all ? 0 : 1))); }
    if (has("alarms")) putAlarms(m, e.value("alarms"), e.value("title").toString(), false);
    if (has("rrule")) { const QString r = e.value("rrule").toString(); if (r != "FREQ=DAILY;COUNT=1") m.set("RRULE", r); }
    const IcalTime start = startOf(e); const auto at = [&](const QString &key) { IcalTime t = start; const QDate d = QDate::fromString(key, kDay); t.at = start.allDay ? QDateTime(d, QTime(0, 0), Qt::UTC) : isUtc(start.at.timeZone()) ? QDateTime(d, start.at.time(), Qt::UTC) : QDateTime(d, start.at.time(), start.at.timeZone()); return t; };
    if (has("ex") || times) { m.drop("EXDATE"); for (const QString &k : e.value("ex").toStringList()) { IcalComp t; at(k).write(t, "EXDATE"); m.props << t.props.first(); } }
    stamp(m);
    const QVariantMap over = e.value("over").toMap(); QList<IcalComp> out;
    if (has("over") || times) {
        for (auto it = over.cbegin(); it != over.cend(); ++it) {
            const QVariantMap o = it.value().toMap(); if (o.value("rdate").toBool()) continue;
            IcalComp c; bool found = false;
            for (const IcalComp &p : std::as_const(parts)) if (keyOf(*p.prop("RECURRENCE-ID"), p.prop("RECURRENCE-ID")->value, was) == it.key()) { c = p; found = true; break; }
            if (!found) { c = m; for (const char *n : {"RRULE", "EXDATE", "RDATE", "CREATED"}) c.drop(n); }
            at(it.key()).write(c, "RECURRENCE-ID");
            if (!o.value("dead").toBool()) {
                QVariantMap full = e; for (auto k = o.cbegin(); k != o.cend(); ++k) full[k.key()] = k.value(); if (!o.contains("date")) full["date"] = it.key();
                putPlain(c, full, [&](const char *f) { return o.contains(QLatin1String(f)); }); putTimes(c, full);
                if (o.contains("alarms") || !found) putAlarms(c, full.value("alarms"), full.value("title").toString(), false);
            }
            stamp(c); out << c;
        }
    } else out = parts;
    cal.comps << m; cal.comps << out; addTimezones(cal);
}

// ---- Recordatorios (VTODO) ----------------------------------------------------------------------------------------
QVariantList Ical::todos(const IcalComp &cal) {
    QVariantList out;
    for (const IcalComp *c : cal.all("VTODO")) {
        if (c->prop("RECURRENCE-ID")) continue;
        QVariantMap r{{"uid", c->text("UID")}, {"title", c->text("SUMMARY").trimmed()}}; const QString st = c->text("STATUS");
        r["done"] = st == "COMPLETED" || st == "CANCELLED" || (st.isEmpty() && c->prop("COMPLETED"));
        if (r.value("done").toBool()) if (const IcalProp *p = c->prop("COMPLETED")) if (const IcalTime t = IcalTime::read(*p); t.valid()) r["doneAt"] = t.at.toUTC().toString(Qt::ISODate);
        for (const auto &[k, n] : {std::pair{"notes", "DESCRIPTION"}, std::pair{"url", "URL"}}) if (const QString t = c->text(n); !t.trimmed().isEmpty()) r[k] = t.left(20000);
        const IcalProp *d = c->prop("DUE"); if (!d) d = c->prop("DTSTART");
        if (d) if (const IcalTime t = IcalTime::read(*d); t.valid()) {
            const QDateTime l = t.local(); r["due"] = l.date().toString(kDay); if (!t.allDay) r["time"] = l.time().toString("HH:mm");
            QVariantList a = alarmsOf(*c, t.at, t.at); a.removeAll(0); if (!t.allDay && !a.isEmpty()) r["alarms"] = a;
        }
        if (const int p = c->text("PRIORITY").toInt(); p > 0) r["prio"] = p < 5 ? 1 : p == 5 ? 5 : 9;
        if (c->text("X-BC-FLAG") == "TRUE") r["flag"] = true;
        if (const QString x = c->text("RRULE"); !x.isEmpty()) r["rrule"] = x;
        if (const QString x = c->text("X-APPLE-SORT-ORDER"); !x.isEmpty()) r["order"] = x.toDouble();
        else if (const IcalProp *p = c->prop("CREATED")) { const IcalTime t = IcalTime::read(*p); if (t.valid()) r["order"] = double(QDateTime(QDate(2001, 1, 1), QTime(0, 0), Qt::UTC).secsTo(t.at)); }
        for (const IcalProp &p : c->props) if (p.name == "RELATED-TO" && p.params.value("RELTYPE", "PARENT") == "PARENT" && !p.value.isEmpty()) { r["parent"] = p.text(); break; }
        QStringList tags; for (const IcalProp &p : c->props) if (p.name == "CATEGORIES") for (const QString &t : p.text().split(',', Qt::SkipEmptyParts)) tags << t.trimmed();
        if (!tags.isEmpty()) r["tags"] = tags;
        out << r;
    }
    return out;
}
void Ical::applyTodo(IcalComp &cal, const QVariantMap &r, const QStringList &fields) {
    const bool all = fields.contains("*"); const auto has = [&](const char *f) { return all || fields.contains(QLatin1String(f)); };
    if (cal.name != "VCALENDAR") cal = calendar();
    int i = -1; for (int k = 0; k < cal.comps.size(); ++k) if (cal.comps[k].name == "VTODO" && !cal.comps[k].prop("RECURRENCE-ID")) { i = k; break; }
    if (i < 0) { IcalComp n{"VTODO", {}, {}}; const QString uid = r.value("uid").toString(); n.set("UID", uid.isEmpty() ? Ical::uid() : uid); cal.comps << n; i = cal.comps.size() - 1; }
    IcalComp &c = cal.comps[i];
    if (has("title")) c.setText("SUMMARY", r.value("title").toString());
    if (has("notes")) c.setText("DESCRIPTION", r.value("notes").toString());
    if (has("url")) c.set("URL", r.value("url").toString());
    if (has("due") || has("time")) {
        if (r.value("due").toString().isEmpty()) { c.drop("DUE"); c.drop("DTSTART"); }
        else {
            const IcalTime t = startOf({{"date", r.value("due")}, {"time", r.value("time")}}); t.write(c, "DUE");
            // Con repetición hace falta el inicio; sin ella, un inicio posterior a la fecha no valdría
            if (!r.value("rrule").toString().isEmpty()) t.write(c, "DTSTART"); else c.drop("DTSTART");
        }
    }
    if (has("rrule")) { c.set("RRULE", r.value("rrule").toString()); if (!r.value("rrule").toString().isEmpty() && !r.value("due").toString().isEmpty()) startOf({{"date", r.value("due")}, {"time", r.value("time")}}).write(c, "DTSTART"); }
    if (has("alarms") || has("time") || has("due")) { QVariantList a = r.value("alarms").toList(); if (!r.value("time").toString().isEmpty() && !a.contains(0)) a << 0; putAlarms(c, r.value("due").toString().isEmpty() ? QVariantList() : a, r.value("title").toString(), true); }
    if (has("done") || has("doneAt")) {
        if (r.value("done").toBool()) { const QDateTime t = QDateTime::fromString(r.value("doneAt").toString(), Qt::ISODate); c.set("STATUS", "COMPLETED"); c.set("PERCENT-COMPLETE", "100"); c.set("COMPLETED", (t.isValid() ? t.toUTC() : QDateTime::currentDateTimeUtc()).toString("yyyyMMdd'T'HHmmss'Z'")); }
        else { c.set("STATUS", "NEEDS-ACTION"); c.drop("COMPLETED"); c.drop("PERCENT-COMPLETE"); }
    }
    if (has("prio")) c.set("PRIORITY", r.value("prio").toInt() ? QString::number(r.value("prio").toInt()) : QString());
    if (has("flag")) c.set("X-BC-FLAG", r.value("flag").toBool() ? "TRUE" : QString());
    if (has("order") && r.contains("order")) c.set("X-APPLE-SORT-ORDER", QString::number(qint64(r.value("order").toDouble())));
    if (has("tags")) { QStringList t; for (const QString &x : r.value("tags").toStringList()) t << IcalComp::escape(x); c.set("CATEGORIES", t.join(',')); }
    if (has("parent")) { for (int k = c.props.size() - 1; k >= 0; --k) if (c.props[k].name == "RELATED-TO" && c.props[k].params.value("RELTYPE", "PARENT") == "PARENT") c.props.removeAt(k); if (const QString p = r.value("parent").toString(); !p.isEmpty()) c.props << IcalProp{"RELATED-TO", {}, IcalComp::escape(p)}; }
    stamp(c); addTimezones(cal);
}
