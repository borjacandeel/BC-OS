// Calendario y recordatorios: iCalendar, repeticiones, cambios de una sola vez, avisos y sincronización CalDAV entre dos
// equipos contra un servidor de mentira (tests/fake_caldav.py).
#include "../src/calsync.h"
#include "../src/ical.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QtTest>

static QStringList titles(const QVariantList &l) { QStringList o; for (const QVariant &v : l) { const QVariantMap m = v.toMap(); if (m.value("cal") == "festivos") continue; o << m.value("date").toString().mid(5) + (m.value("time").toString().isEmpty() ? "" : " " + m.value("time").toString()) + " " + m.value("title").toString(); } return o; }
static QVariantMap find(const QVariantList &l, const QString &title) { for (const QVariant &v : l) if (v.toMap().value("title").toString() == title) return v.toMap(); return {}; }

static QByteArray json(QByteArray s) { return s.replace('\'', '"'); }     // moc no entiende las cadenas crudas
class TstCuentas : public QObject {
    Q_OBJECT
    QProcess m_srv; QString m_url;
    static void put(const QString &f, const QByteArray &d) { QFile x(f); QVERIFY(x.open(QIODevice::WriteOnly)); x.write(d); }
    static QByteArray get(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? x.readAll() : QByteArray(); }
    QJsonObject server() { DavClient d; return QJsonDocument::fromJson(d.send("GET", QUrl(m_url + "/_estado")).body).object(); }
    void outside(const QJsonObject &o) { DavClient d; QCOMPARE(d.send("POST", QUrl(m_url + "/_pon"), QJsonDocument(o).toJson()).status, 200); }
    QJsonObject items(const QString &col) { return server().value("cols").toObject().value("/dav/calendars/ana/" + col + "/").toObject().value("items").toObject(); }
private slots:
    // Los cumpleaños de Contactos salen en el calendario, con los años que cumple cada uno, y se pueden ocultar
    void cumples() {
        QTemporaryDir d; QFile f(d.path() + "/contactos.json"); QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(R"([{"id":"a","name":"Marta Vidal","bday":"1991-12-28"},{"id":"b","name":"Inés Robles","bday":"--02-29"},{"id":"c","name":"Sin fecha"},{"id":"g","name":"Lista","group":true,"bday":"2000-01-01"}])"); f.close();
        Agenda a(nullptr, d.path()); QVERIFY(a.hasCumples() && a.cumples()); a.setFestivos(false);
        QCOMPARE(titles(a.range("2026-12-28", "2026-12-28")), (QStringList{"12-28 Cumpleaños de Marta Vidal (35)"})); QCOMPARE(titles(a.range("2027-02-20", "2027-03-05")), (QStringList{"02-28 Cumpleaños de Inés Robles"}));
        QCOMPARE(titles(a.range("2028-02-20", "2028-03-05")), (QStringList{"02-29 Cumpleaños de Inés Robles"})); QVERIFY(a.range("1990-12-28", "1990-12-28").isEmpty()); QCOMPARE(a.range("2026-12-28", "2026-12-28").at(0).toMap().value("who").toString(), "a");
        a.setCumples(false); QVERIFY(a.range("2026-12-28", "2026-12-28").isEmpty()); for (const QVariant &c : a.calendars()) QVERIFY(c.toMap().value("id") != "cumples");
    }
    void initTestCase() {
        QVERIFY(qputenv("BC_CUENTAS", "/no/existe")); m_srv.start("python3", {BC_SRC "/tests/fake_caldav.py", BC_SRC "/tests/festivos.ics"}); QVERIFY(m_srv.waitForStarted()); QVERIFY(m_srv.waitForReadyRead(8000));
        m_url = "http://127.0.0.1:" + QString::fromLatin1(m_srv.readLine()).trimmed();
    }
    void cleanupTestCase() { m_srv.kill(); m_srv.waitForFinished(2000); }

    void icalendar() {
        const QByteArray in = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:1\r\nDTSTART;TZID=\"Europe/Madrid\":20261224T210000\r\nDTEND;TZID=Europe/Madrid:20261225T010000\r\nSUMMARY:Cena\\, en\\n casa\r\n"
            "ATTENDEE;CN=\"Pérez: Ana\";PARTSTAT=ACCEPTED:mailto:ana@example.com\r\nX-RARO;A=1:se queda\r\nDESCRIPTION:Un texto largo que ocupa más de setenta y cinco octetos y ti\r\n ene acentos: áéíóú ñ\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
        bool ok; IcalComp c = IcalComp::parse(in, &ok); QVERIFY(ok); QVariantMap e = Ical::events(c).first().toMap();
        QCOMPARE(e.value("title").toString(), "Cena, en\n casa"); QCOMPARE(e.value("dur").toInt(), 240); QCOMPARE(e.value("guests").toList().first().toMap().value("name").toString(), "Pérez: Ana"); QVERIFY(e.value("notes").toString().endsWith("ti" "ene acentos: áéíóú ñ"));
        e["title"] = "Cena; fuera"; Ical::applyEvent(c, e, {"title"}); const QByteArray out = c.toBytes();
        QVERIFY(out.contains("SUMMARY:Cena\\; fuera\r\n")); QVERIFY(out.contains("X-RARO;A=1:se queda")); QVERIFY(out.contains("CN=\"Pérez: Ana\"")); QVERIFY(out.contains("BEGIN:VTIMEZONE"));
        for (const QByteArray &l : out.split('\n')) QVERIFY2(l.size() <= 76, l.constData());
        QCOMPARE(Ical::events(IcalComp::parse(out)).first().toMap().value("notes").toString(), e.value("notes").toString());
        QVERIFY(IcalComp::parse("BEGIN:VCALENDAR\nBEGIN:VEVENT\nEND:VCALENDAR", &ok).name.isEmpty()); QVERIFY(!ok);
        // Nada de lo escrito puede colar otra propiedad
        e["title"] = "a\r\nATTENDEE:mailto:x@example.com"; e["url"] = "https://a\nX:1"; Ical::applyEvent(c, e, {"title", "url"}); QCOMPARE(c.toBytes().count("\r\nATTENDEE"), 1); QVERIFY(!c.toBytes().contains("\nX:1"));
    }
    void repeticiones_data() {
        QTest::addColumn<QString>("rule"); QTest::addColumn<QString>("start"); QTest::addColumn<QStringList>("days");
        QTest::newRow("cada dos semanas") << "FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=5" << "20261207" << QStringList{"1207", "1209", "1221", "1223", "0104"};
        QTest::newRow("último viernes") << "FREQ=MONTHLY;BYDAY=-1FR;COUNT=3" << "20261127" << QStringList{"1127", "1225", "0129"};
        QTest::newRow("día 31") << "FREQ=MONTHLY;COUNT=3" << "20261031" << QStringList{"1031", "1231", "0131"};
        QTest::newRow("29 de febrero") << "FREQ=YEARLY;COUNT=2" << "20240229" << QStringList{"0229", "0229"};
        QTest::newRow("hasta, incluido") << "FREQ=DAILY;UNTIL=20261226" << "20261224" << QStringList{"1224", "1225", "1226"};
        QTest::newRow("último laborable") << "FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1;COUNT=2" << "20261031" << QStringList{"1130", "1231"};
        QTest::newRow("imposible") << "FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=30" << "20260101" << QStringList{};
    }
    void repeticiones() {
        QFETCH(QString, rule); QFETCH(QString, start); QFETCH(QStringList, days); const QDateTime s = IcalTime::parse(start, {}, true).at; QStringList o;
        for (const QDateTime &t : Rrule::parse(rule).expand(s, s, s.addYears(9), true)) o << t.toString("MMdd"); QCOMPARE(o, days); const QString back = Rrule::parse(rule).toString(); QCOMPARE(Rrule::parse(back).toString(), back); QStringList x = rule.split(';'), y = back.split(';'); x.sort(); y.sort(); QCOMPARE(y, x);
    }
    void agendaVieja() {      // el archivo de antes de las cuentas se entiende y los colores repetidos desaparecen
        QTemporaryDir d; put(d.path() + "/calendario.json", json("[{'id':1766530000000,'date':'2026-12-24','days':1,'title':'Cena','time':'21:00','dur':90,'color':'#1d85ff','cal':'casa'},{'id':2,'date':'2026-12-23','days':3,'title':'Viaje','time':'','color':'#ff0000','cal':'casa'}]"));
        put(d.path() + "/calendarios.json", json("{'lista':[{'id':'casa','name':'Casa','color':'#1D85FF','on':true}],'festivos':false}"));
        Agenda a(nullptr, d.path()); QCOMPARE(titles(a.range("2026-12-24", "2026-12-24")), (QStringList{"12-23 Viaje", "12-24 21:00 Cena"})); QCOMPARE(a.festivos(), false); QCOMPARE(a.calendars().size(), 1);
        QCOMPARE(a.range("2026-12-24", "2026-12-24").at(1).toMap().value("id").toString(), "1766530000000"); a.setCalendar("casa", {{"color", "#00FF00"}});
        QCOMPARE(find(a.range("2026-12-24", "2026-12-24"), "Cena").value("color").toString(), "#00FF00"); QCOMPARE(find(a.range("2026-12-24", "2026-12-24"), "Viaje").value("color").toString(), "#ff0000");
    }
    void agendaRepetida() {
        QTemporaryDir d; Agenda a(nullptr, d.path()); const QString id = a.add({{"title", "Clase"}, {"date", "2026-10-19"}, {"time", "10:00"}, {"dur", 60}, {"rrule", "FREQ=WEEKLY"}});
        // La hora no cambia al acabar el horario de verano (25 de octubre)
        QCOMPARE(titles(a.range("2026-10-19", "2026-11-02")), (QStringList{"10-19 10:00 Clase", "10-26 10:00 Clase", "11-02 10:00 Clase"}));
        a.change(id, "2026-10-26", {{"time", "12:30"}, {"title", "Clase especial"}}, "este"); QCOMPARE(titles(a.range("2026-10-26", "2026-11-02")), (QStringList{"10-26 12:30 Clase especial", "11-02 10:00 Clase"}));
        a.change(id, "2026-11-02", {{"date", "2026-11-04"}}, "este"); QCOMPARE(titles(a.range("2026-11-01", "2026-11-05")), (QStringList{"11-04 10:00 Clase"}));
        a.remove(id, "2026-11-09", "este"); QCOMPARE(a.range("2026-11-09", "2026-11-09").size(), 0);
        const QString nid = a.change(id, "2026-11-23", {{"time", "18:00"}}, "futuros"); QVERIFY(nid != id); QCOMPARE(titles(a.range("2026-11-16", "2026-11-30")), (QStringList{"11-16 10:00 Clase", "11-23 18:00 Clase", "11-30 18:00 Clase"}));
        a.undo(); QCOMPARE(titles(a.range("2026-11-16", "2026-11-30")), (QStringList{"11-16 10:00 Clase", "11-23 10:00 Clase", "11-30 10:00 Clase"}));
        a.remove(id, "2026-11-30", "futuros"); QCOMPARE(titles(a.range("2026-11-24", "2027-02-01")).size(), 0); a.undo(); QCOMPARE(a.range("2026-11-30", "2026-11-30").size(), 1);
        // «Todos» desde una repetición mueve la serie entera
        a.change(id, "2026-11-16", {{"date", "2026-11-17"}}, "todos"); QCOMPARE(titles(a.range("2026-11-10", "2026-11-24")), (QStringList{"11-10 10:00 Clase", "11-17 10:00 Clase", "11-24 10:00 Clase"}));
        a.remove(id, "2026-11-17", "todos"); QCOMPARE(titles(a.range("2026-01-01", "2027-12-31")).size(), 0);
        // Con «veces», los futuros se llevan las que quedan
        const QString b = a.add({{"title", "Cinco"}, {"date", "2026-12-01"}, {"rrule", "FREQ=DAILY;COUNT=5"}}); a.change(b, "2026-12-03", {{"title", "Tres"}}, "futuros");
        QCOMPARE(titles(a.range("2026-12-01", "2026-12-31")), (QStringList{"12-01 Cinco", "12-02 Cinco", "12-03 Tres", "12-04 Tres", "12-05 Tres"}));
        QCOMPARE(a.search("tres").size(), 1); QCOMPARE(a.search("CÍNCO").size(), 1);
        // De noche a la mañana siguiente: toca dos días
        a.add({{"title", "Fiesta"}, {"date", "2026-12-31"}, {"time", "23:00"}, {"dur", 180}}); QCOMPARE(find(a.range("2027-01-01", "2027-01-01"), "Fiesta").value("days").toInt(), 2);
        QCOMPARE(a.today(QDateTime(QDate(2026, 12, 31), QTime(23, 30))).size(), 1);
    }
    void festivos() {
        QTemporaryDir d; Agenda a(nullptr, d.path()); const auto days = [&](const QString &x, const QString &y) { QStringList o; for (const QVariant &v : a.range(x, y)) { const QVariantMap m = v.toMap(); if (m.value("readOnly").toBool()) o << m.value("date").toString() + " " + m.value("title").toString(); } return o; };
        QVERIFY(a.festivos()); QCOMPARE(days("2026-12-01", "2027-01-06"), (QStringList{"2026-12-06 Constitución", "2026-12-08 Inmaculada", "2026-12-25 Navidad", "2027-01-01 Año Nuevo", "2027-01-06 Reyes"}));
        QCOMPARE(days("2027-03-01", "2027-04-30"), QStringList{"2027-03-26 Viernes Santo"}); QCOMPARE(days("2028-04-01", "2028-04-30"), QStringList{"2028-04-14 Viernes Santo"});
        a.setFestivos(false); QCOMPARE(days("2026-12-01", "2027-01-06"), QStringList());
    }
    void avisos() {
        QTemporaryDir d; Agenda a(nullptr, d.path()); a.add({{"title", "Tren"}, {"date", "2026-12-24"}, {"time", "09:00"}, {"alarms", QVariantList{30, 0}}}); a.add({{"title", "Cumple"}, {"date", "2026-12-25"}, {"alarms", QVariantList{-540}}, {"rrule", "FREQ=YEARLY"}});
        const auto l = a.alarms(QDateTime(QDate(2026, 12, 24), QTime(8, 0)), QDateTime(QDate(2026, 12, 26), QTime(0, 0))); QCOMPARE(l.size(), 3); QCOMPARE(l[0].at.time(), QTime(8, 30)); QCOMPARE(l[1].at.time(), QTime(9, 0)); QCOMPARE(l[2].at, QDateTime(QDate(2026, 12, 25), QTime(9, 0))); QCOMPARE(l[2].title, "Cumple");
        // Un aviso que toca ahora sale solo, y una vez
        const QDateTime now = QDateTime::currentDateTime(), at = now.addSecs(60 - now.time().second()); QSignalSpy spy(&a, &Agenda::alarm); a.watchAlarms();
        a.add({{"title", "Ya"}, {"date", at.date().toString("yyyy-MM-dd")}, {"time", at.time().toString("HH:mm")}, {"alarms", QVariantList{1}}});
        QTest::qWait(150); if (at.addSecs(-60) > now.addSecs(-1)) QVERIFY(spy.count() <= 1);
        Reminders r(nullptr, d.path() + "/recordatorios.json"); r.create({{"title", "Pan"}, {"due", "2026-12-24"}}); r.create({{"title", "Leche"}, {"due", "2026-12-24"}, {"time", "18:30"}, {"alarms", QVariantList{15}}});
        const auto q = r.alarms(QDateTime(QDate(2026, 12, 24), QTime(0, 0)), QDateTime(QDate(2026, 12, 25), QTime(0, 0))); QCOMPARE(q.size(), 3); QCOMPARE(q[0].at.time(), QTime(9, 0)); QCOMPARE(q[1].at.time(), QTime(18, 15));
    }
    void recordatorios() {
        QTemporaryDir d; const QString f = d.path() + "/recordatorios.json"; put(f, json("[{'id':1,'title':'Uno','done':false},{'id':2,'title':'Dos','done':true}]"));
        Reminders r(nullptr, f); QCOMPARE(r.pending(), 1); QCOMPARE(r.items().first().toMap().value("list").toString(), "rec"); r.toggle("1"); QCOMPARE(r.pending(), 0); r.undo(); QCOMPARE(r.pending(), 1);
        const QString a = r.create({{"title", "Tres"}}), b = r.create({{"title", "Cuatro"}}); r.move(b, a); QStringList t; for (const QVariant &v : r.items()) t << v.toMap().value("title").toString(); QCOMPARE(t, (QStringList{"Uno", "Dos", "Cuatro", "Tres"}));
        r.move(b, QString()); QCOMPARE(r.items().last().toMap().value("title").toString(), "Cuatro"); r.move("1", QString()); QCOMPARE(r.items().last().toMap().value("title").toString(), "Uno");
        // Repetido: al marcarlo queda uno hecho y el siguiente con fecha nueva
        const QString hoy = QDate::currentDate().toString("yyyy-MM-dd"), c = r.create({{"title", "Regar"}, {"due", hoy}, {"rrule", "FREQ=DAILY;INTERVAL=2"}}); r.toggle(c);
        int done = 0; QString next; for (const QVariant &v : r.items()) { const QVariantMap m = v.toMap(); if (m.value("title") == "Regar") { if (m.value("done").toBool()) ++done; else next = m.value("due").toString(); } } QCOMPARE(done, 1); QCOMPARE(next, QDate::currentDate().addDays(2).toString("yyyy-MM-dd"));
        const QString l = r.addList("Compra", "#FF9F0A", "cart"); QCOMPARE(r.lists().size(), 2); const QString p = r.create({{"title", "Pan"}, {"list", l}}); r.change(p, {{"notes", "integral"}, {"prio", 1}}); QCOMPARE(r.items().last().toMap().value("notes").toString(), "integral"); r.change(p, {{"notes", ""}}); QVERIFY(!r.items().last().toMap().contains("notes"));
        r.removeList(l); QCOMPARE(r.lists().size(), 1); QVERIFY(find(r.items(), "Pan").isEmpty()); r.clearDone(); for (const QVariant &v : r.items()) QVERIFY(!v.toMap().value("done").toBool());
        // Otro proceso escribe a la vez: no se pierde nada
        Reminders o(nullptr, f); o.create({{"title", "Desde otra app"}}); r.create({{"title", "Desde esta"}}); QTRY_VERIFY(!find(r.items(), "Desde otra app").isEmpty()); QVERIFY(!find(r.items(), "Desde esta").isEmpty());
    }

    void dosEquipos() {
        QTemporaryDir da, db, keys; qputenv("BC_CLAVES", (keys.path() + "/claves.json").toUtf8());
        const QString P = "/dav/calendars/ana/personal/"; const QByteArray ev = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:reunion\r\nDTSTART;TZID=Europe/Madrid:20261228T100000\r\nDTEND;TZID=Europe/Madrid:20261228T110000\r\nSUMMARY:Reunión\r\nLOCATION:Sala 1\r\nATTENDEE;CN=Luis;PARTSTAT=ACCEPTED:mailto:luis@example.com\r\nX-PROPIO:no tocar\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n";
        outside({{"path", P + "reunion.ics"}, {"data", QString::fromUtf8(ev)}});
        CalSync a(da.path());
        QCOMPARE(a.addAccount({{"type", "caldav"}, {"server", m_url}, {"user", "ana"}}, "mala").value("error").toString(), "clave"); QCOMPARE(a.addAccount({{"type", "caldav"}, {"server", "http://192.0.2.1"}, {"user", "ana"}}, "clave").value("error").toString(), "sin-cifrar");
        const QVariantMap added = a.addAccount({{"type", "caldav"}, {"server", m_url}, {"user", "ana"}, {"name", "Casa"}}, "clave"); QVERIFY2(added.value("ok").toBool(), added.value("error").toString().toUtf8()); const QString acc = added.value("id").toString();
        QCOMPARE(a.addAccount({{"type", "caldav"}, {"server", m_url}, {"user", "ana"}}, "clave").value("error").toString(), "repetida"); QVERIFY(!get(da.path() + "/cuentas.json").contains("clave\"")); QVERIFY(a.all());
        Agenda A(nullptr, da.path()); Reminders RA(nullptr, da.path() + "/recordatorios.json"); QStringList names; QString personal, equipo; for (const QVariant &v : A.calendars()) { const QVariantMap m = v.toMap(); names << m.value("name").toString(); if (m.value("name") == "Personal") personal = m.value("id").toString(); if (m.value("name") == "Equipo") { equipo = m.value("id").toString(); QVERIFY(m.value("ro").toBool()); } }
        QVERIFY(names.contains("Personal") && names.contains("Equipo") && !names.contains("Tareas")); QCOMPARE(RA.lists().size(), 2); const QString tareas = RA.lists().at(1).toMap().value("id").toString();
        QVariantMap r = find(A.range("2026-12-28", "2026-12-28"), "Reunión"); QCOMPARE(r.value("place").toString(), "Sala 1"); QCOMPARE(r.value("guests").toList().size(), 1);

        // Cambio aquí: llega al servidor y no se pierde lo que BC OS no entiende
        const QString rid = r.value("id").toString(); A.change(rid, {}, {{"title", "Reunión de equipo"}}); const QString n = A.add({{"title", "Dentista"}, {"date", "2026-12-29"}, {"time", "17:00"}, {"dur", 45}, {"cal", personal}, {"alarms", QVariantList{60}}, {"rrule", "FREQ=MONTHLY"}});
        RA.create({{"title", "Comprar pan"}, {"list", tareas}, {"due", "2026-12-24"}, {"time", "18:00"}, {"prio", 1}, {"notes", "integral, si hay"}}); QVERIFY(a.all());
        QJsonObject it = items("personal"); QCOMPARE(it.size(), 2); const QString raw = it.value(P + "reunion.ics").toString(); QVERIFY(raw.contains("SUMMARY:Reunión de equipo")); QVERIFY(raw.contains("X-PROPIO:no tocar")); QVERIFY(raw.contains("ATTENDEE;CN=Luis")); QVERIFY(raw.contains("LOCATION:Sala 1"));
        QCOMPARE(items("tareas").size(), 1); const QString todo = items("tareas").begin()->toString(); QVERIFY(todo.contains("BEGIN:VTODO") && todo.contains("PRIORITY:1") && todo.contains("DESCRIPTION:integral\\, si hay"));

        // Segundo equipo: lo ve todo, con su repetición, su aviso y sus notas
        CalSync b(db.path()); QVERIFY(b.addAccount({{"type", "caldav"}, {"server", m_url}, {"user", "ana"}}, "clave").value("ok").toBool()); QVERIFY(b.all()); Agenda B(nullptr, db.path()); Reminders RB(nullptr, db.path() + "/recordatorios.json");
        QCOMPARE(titles(B.range("2026-12-28", "2027-01-31")), (QStringList{"12-28 10:00 Reunión de equipo", "12-29 17:00 Dentista", "01-29 17:00 Dentista"})); const QVariantMap den = find(B.range("2026-12-29", "2026-12-29"), "Dentista"); QCOMPARE(den.value("dur").toInt(), 45); QCOMPARE(den.value("alarms").toList(), QVariantList{60}); const QVariantMap pan = find(RB.items(), "Comprar pan"); QCOMPARE(pan.value("due").toString() + pan.value("time").toString() + pan.value("notes").toString(), "2026-12-2418:00integral, si hay"); QCOMPARE(pan.value("prio").toInt(), 1);

        // Los dos cambian a la vez cosas distintas del mismo evento: quedan las dos
        A.reloadForTest(); A.change(find(A.range("2026-12-28", "2026-12-28"), "Reunión de equipo").value("id").toString(), {}, {{"place", "Sala 2"}}); B.change(find(B.range("2026-12-28", "2026-12-28"), "Reunión de equipo").value("id").toString(), {}, {{"time", "11:30"}});
        QVERIFY(a.all()); QVERIFY(b.all()); QVERIFY(a.all()); A.reloadForTest(); B.reloadForTest();
        for (Agenda *x : {&A, &B}) { const QVariantMap m = find(x->range("2026-12-28", "2026-12-28"), "Reunión de equipo"); QCOMPARE(m.value("place").toString(), "Sala 2"); QCOMPARE(m.value("time").toString(), "11:30"); QVERIFY(!m.value("pending").toBool()); }

        // Una sola repetición movida y otra borrada; y marcar un recordatorio desde el otro equipo
        const QString bd = find(B.range("2026-12-29", "2026-12-29"), "Dentista").value("id").toString(); B.change(bd, "2027-01-29", {{"date", "2027-01-30"}, {"time", "09:00"}}, "este"); B.remove(bd, "2027-02-28", "este"); B.remove(bd, "2027-03-29", "este"); RB.toggle(pan.value("id").toString()); QVERIFY(b.all()); QVERIFY(a.all()); A.reloadForTest(); RA.reloadForTest();
        QCOMPARE(titles(A.range("2027-01-01", "2027-04-30")), (QStringList{"01-30 09:00 Dentista", "04-29 17:00 Dentista"})); QCOMPARE(RA.pending(), 0); QVERIFY(!find(RA.items(), "Comprar pan").value("doneAt").toString().isEmpty());

        // Borrar en uno y cambiar en el otro: no se pierde el cambio
        A.remove(find(A.range("2026-12-28", "2026-12-28"), "Reunión de equipo").value("id").toString()); QVERIFY(a.all()); QVERIFY(!items("personal").contains(P + "reunion.ics")); B.change(find(B.range("2026-12-28", "2026-12-28"), "Reunión de equipo").value("id").toString(), {}, {{"notes", "traer informe"}}); QVERIFY(b.all()); QVERIFY(a.all()); A.reloadForTest(); QCOMPARE(find(A.range("2026-12-28", "2026-12-28"), "Reunión de equipo").value("notes").toString(), "traer informe");

        // Cambios hechos desde fuera, y un servidor que no devuelve ETag al guardar
        outside({{"opt", QJsonObject{{"sin_etag", true}}}}); A.add({{"title", "Sin etiqueta"}, {"date", "2026-12-30"}, {"cal", personal}}); QVERIFY(a.all()); QVERIFY(a.all()); A.reloadForTest(); QCOMPARE(titles(A.range("2026-12-30", "2026-12-30")), QStringList{"12-30 Sin etiqueta"}); outside({{"opt", QJsonObject{{"sin_etag", false}}}});
        // Sin novedades no se piden los eventos
        QVERIFY(a.all()); outside({}); QVERIFY(a.all()); for (const QJsonValue &l : server().value("log").toArray()) QVERIFY2(l.toString().startsWith("PROPFIND"), qPrintable(l.toString()));

        // Calendario de solo lectura, calendario nuevo, cambio de nombre y borrado
        QVERIFY(A.add({{"title", "No"}, {"date", "2026-12-30"}, {"cal", equipo}}) != QString()); QVERIFY(items("equipo").isEmpty());
        const QString nuevo = A.addCalendar("Viajes", "#FF9F0A", acc); A.add({{"title", "Vuelo"}, {"date", "2027-01-05"}, {"cal", nuevo}}); QVERIFY(a.all()); bool made = false; for (const QJsonValue &v : server().value("cols").toObject()) if (v.toObject().value("name") == "Viajes") { made = true; QCOMPARE(v.toObject().value("items").toObject().size(), 1); } QVERIFY(made);
        A.reloadForTest(); A.setCalendar(nuevo, {{"name", "Escapadas"}}); QVERIFY(a.all()); QVERIFY(b.all()); B.reloadForTest(); bool renamed = false; for (const QVariant &v : B.calendars()) renamed |= v.toMap().value("name") == "Escapadas"; QVERIFY(renamed); QCOMPARE(titles(B.range("2027-01-05", "2027-01-05")), QStringList{"01-05 Vuelo"});
        A.reloadForTest(); A.removeCalendar(nuevo); QVERIFY(a.all()); QVERIFY(b.all()); B.reloadForTest(); QCOMPARE(B.range("2027-01-05", "2027-01-05").size(), 0);
        // De un calendario de este equipo a uno de la cuenta
        const QString loc = A.add({{"title", "Mudanza"}, {"date", "2027-02-01"}, {"cal", "casa"}}); A.change(loc, {}, {{"cal", personal}}); QVERIFY(a.all()); QVERIFY(b.all()); B.reloadForTest(); QCOMPARE(titles(B.range("2027-02-01", "2027-02-01")), QStringList{"02-01 Mudanza"});
        // Deshacer un borrado ya subido lo vuelve a crear
        A.reloadForTest(); A.remove(loc); QVERIFY(a.all()); A.undo(); QVERIFY(a.all()); QVERIFY(b.all()); B.reloadForTest(); QCOMPARE(B.range("2027-02-01", "2027-02-01").size(), 1);

        // Contraseña cambiada: se dice, no se borra nada y con la nueva vuelve
        CalSync::saveSecret(acc, {}, "otra"); QVERIFY(!a.all()); QVERIFY(get(da.path() + "/cuentas-estado.json").contains("\"error\":\"clave\"")); A.reloadForTest(); QVERIFY(!A.range("2027-02-01", "2027-02-01").isEmpty()); QCOMPARE(a.changeSecret(acc, "peor"), "clave"); QCOMPARE(a.changeSecret(acc, "clave"), QString()); QVERIFY(a.all());
        // Quitar la cuenta se lleva sus datos y su contraseña; lo de este equipo se queda
        A.add({{"title", "Mío"}, {"date", "2027-02-01"}, {"cal", "casa"}}); a.removeAccount(acc); A.reloadForTest(); QCOMPARE(titles(A.range("2026-01-01", "2028-01-01")), (QStringList{"12-30 No", "02-01 Mío"})); QCOMPARE(A.calendars().size(), 4); QVERIFY(!get(keys.path() + "/claves.json").contains(acc.toUtf8()));
        QVERIFY(QDir(da.path() + "/calendarios").entryList(QDir::Dirs | QDir::NoDotAndDotDot).isEmpty()); QVERIFY(!items("personal").isEmpty());
    }
    // Contra un servidor de verdad, a mano: BC_REAL="http://127.0.0.1:5232/ ana clave" (Radicale, sabre/dav, Nextcloud…)
    void servidorReal() {
        const QStringList w = qEnvironmentVariable("BC_REAL").split(' ', Qt::SkipEmptyParts); if (w.size() < 3) QSKIP("sin BC_REAL");
        QTemporaryDir da, db, keys; qputenv("BC_CLAVES", (keys.path() + "/claves.json").toUtf8()); CalSync a(da.path()), b(db.path()); const QVariantMap acc{{"type", w.value(3, "caldav")}, {"server", w[0]}, {"user", w[1]}};
        const QVariantMap r = a.addAccount(acc, w[2]); QVERIFY2(r.value("ok").toBool(), r.value("error").toString().toUtf8()); QCOMPARE(b.addAccount(acc, "mala").value("error").toString(), "clave"); QVERIFY(b.addAccount(acc, w[2]).value("ok").toBool()); QVERIFY(a.all());
        Agenda A(nullptr, da.path()); Reminders RA(nullptr, da.path() + "/recordatorios.json"); const QString cal = A.addCalendar("Prueba ñ & <b>", "#FF9F0A", r.value("id").toString()), list = RA.addList("Lista", "#34C759", "x", r.value("id").toString());
        const QString id = A.add({{"title", "Clase; de \"piano\", ñ"}, {"date", "2026-10-19"}, {"time", "10:00"}, {"dur", 50}, {"cal", cal}, {"rrule", "FREQ=WEEKLY;BYDAY=MO"}, {"notes", "línea 1\nlínea 2 <&> " + QString(200, 'x')}, {"alarms", QVariantList{15}}}); A.add({{"title", "Viaje"}, {"date", "2026-12-24"}, {"days", 3}, {"cal", cal}});
        const QString t = RA.create({{"title", "Pan"}, {"list", list}, {"due", "2026-12-24"}, {"time", "18:00"}}); RA.create({{"title", "Hijo"}, {"list", list}, {"parent", find(RA.items(), "Pan").value("uid")}});
        const auto err = [](const QTemporaryDir &d) { return get(d.path() + "/cuentas-estado.json"); }; QVERIFY2(a.all(), err(da)); QVERIFY2(b.all(), err(db)); Agenda B(nullptr, db.path()); Reminders RB(nullptr, db.path() + "/recordatorios.json");
        QCOMPARE(titles(B.range("2026-10-19", "2026-10-26")), (QStringList{"10-19 10:00 Clase; de \"piano\", ñ", "10-26 10:00 Clase; de \"piano\", ñ"})); QVariantMap e = B.range("2026-10-26", "2026-10-26").first().toMap(); QVERIFY(e.value("notes").toString().startsWith("línea 1\nlínea 2 <&> xx")); QCOMPARE(e.value("color").toString(), "#FF9F0A"); QCOMPARE(find(B.range("2026-12-26", "2026-12-26"), "Viaje").value("days").toInt(), 3); QCOMPARE(RB.pending(), 2);
        B.change(e.value("id").toString(), "2026-10-26", {{"time", "12:00"}}, "este"); B.remove(e.value("id").toString(), "2026-11-02", "este"); A.change(id, "2026-10-19", {{"place", "Aula 3"}}, "todos"); RB.toggle(find(RB.items(), "Pan").value("id").toString()); QVERIFY2(a.all(), err(da)); QVERIFY2(b.all(), err(db)); QVERIFY2(a.all(), err(da));
        for (Agenda *x : {&A, &B}) { x->reloadForTest(); QCOMPARE(titles(x->range("2026-10-26", "2026-11-09")), (QStringList{"10-26 12:00 Clase; de \"piano\", ñ", "11-09 10:00 Clase; de \"piano\", ñ"})); QCOMPARE(x->range("2026-11-09", "2026-11-09").first().toMap().value("place").toString(), "Aula 3"); } RA.reloadForTest(); QCOMPARE(RA.pending(), 0);
        A.setCalendar(cal, {{"name", "Otro nombre"}}); A.remove(id, {}, "todos"); RA.remove(t); QVERIFY2(a.all(), err(da)); QVERIFY2(b.all(), err(db)); B.reloadForTest(); RB.reloadForTest(); QCOMPARE(B.range("2026-10-01", "2026-11-30").size(), 0); QCOMPARE(RB.items().size(), 0); QStringList n; for (const QVariant &v : B.calendars()) n << v.toMap().value("name").toString(); QVERIFY(n.contains("Otro nombre"));
        A.removeCalendar(cal); RA.removeList(list); QVERIFY2(a.all(), err(da)); QVERIFY2(b.all(), err(db)); B.reloadForTest(); n.clear(); for (const QVariant &v : B.calendars()) n << v.toMap().value("name").toString(); QVERIFY(!n.contains("Otro nombre"));
    }
    void suscripcion() {
        QTemporaryDir d; CalSync s(d.path()); const QVariantMap r = s.addAccount({{"type", "ics"}, {"server", m_url + "/feed.ics"}}, {}); QVERIFY2(r.value("ok").toBool(), r.value("error").toString().toUtf8()); QCOMPARE(r.value("name").toString(), "Fiestas"); QVERIFY(s.all());
        Agenda a(nullptr, d.path()); QCOMPARE(titles(a.range("2026-12-24", "2026-12-26")), QStringList{"12-25 Navidad"}); QVERIFY(a.range("2026-12-25", "2026-12-25").first().toMap().value("readOnly").toBool()); const QByteArray was = get(d.path() + "/calendario.json"); QVERIFY(s.all()); QCOMPARE(get(d.path() + "/calendario.json"), was);
        QCOMPARE(s.addAccount({{"type", "ics"}, {"server", m_url + "/_estado"}}, {}).value("error").toString(), "no-es-calendario");
    }
};
int main(int argc, char **argv) { qputenv("TZ", "Europe/Madrid"); qunsetenv("BC_CALDAV_PRUEBA"); for (const char *v : {"http_proxy", "HTTP_PROXY"}) qunsetenv(v); QCoreApplication app(argc, argv); TstCuentas t; return QTest::qExec(&t, argc, argv); }
#include "tst_cuentas.moc"
