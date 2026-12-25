// Tiempo de uso: qué se cuenta, límites, inactividad, código e informe. Con un reloj de mentira: no espera nada.
#include "../src/usage.h"
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest>
class TstUso : public QObject {
    Q_OBJECT
    QTemporaryDir m_home; QDateTime wall; qint64 mono = 0;
    void on(Usage &u) { u.clock = [this] { return wall; }; u.steady = [this] { return mono; }; }
    void pass(qint64 secs) { wall = wall.addSecs(secs); mono += secs * 1000; }
    int today(const Usage &u, const QString &app) { for (const QVariant &v : u.report("uso", wall.date(), false).value("apps").toList()) if (v.toMap().value("id") == app) return v.toMap().value("v").toInt(); return 0; }
private slots:
    void initTestCase() { QVERIFY(m_home.isValid()); qputenv("XDG_CONFIG_HOME", (m_home.path() + "/c").toUtf8()); qputenv("XDG_DATA_HOME", (m_home.path() + "/d").toUtf8()); QLocale::setDefault(QLocale("es_ES")); }
    void init() { QDir(m_home.path() + "/c").removeRecursively(); QDir(m_home.path() + "/d").removeRecursively(); wall = QDateTime(QDate(2026, 12, 23), QTime(9, 50)); mono = 5000; }       // miércoles
    void apagado() { Usage u; on(u); QVERIFY(!u.on()); u.record(); u.front("bc-mail", "Correo", "productividad"); pass(600); u.flush(); QCOMPARE(today(u, "bc-mail"), 0); QVERIFY(QDir(Usage::dir()).entryList({"2*"}).isEmpty()); }
    void contar() {
        Usage u; on(u); u.setOn(true); u.record(); u.front("bc-mail", "Correo", "productividad"); pass(1200); u.front("firefox", "Firefox", "productividad"); pass(300); u.front(""); pass(900); u.front("bc-mail"); pass(60); u.flush();
        const QVariantMap r = u.report("uso", wall.date(), false); QCOMPARE(r["total"].toInt(), 1560); QCOMPARE(today(u, "bc-mail"), 1260); const QVariantList b = r["bars"].toList(); QCOMPARE(b.size(), 24); QCOMPARE(b[9].toMap()["total"].toInt(), 600); QCOMPARE(b[10].toMap()["total"].toInt(), 960);
        // Bloqueado, dormido (el reloj monótono no corre) o con el reloj cambiado: no cuenta
        u.away(true); pass(3600); u.away(false); QCOMPARE(today(u, "bc-mail"), 1260); wall = wall.addSecs(7200); u.flush(); QCOMPARE(today(u, "bc-mail"), 1260); pass(10); u.flush(); QCOMPARE(today(u, "bc-mail"), 1270);
        const QVariantMap c = u.report("consultas", wall.date(), false); QCOMPARE(c["total"].toInt(), 2); QCOMPARE(c["apps"].toList()[0].toMap()["name"].toString(), "Correo"); u.note("bc-mail", "Correo"); u.note("bc-mail", "Correo"); QCOMPARE(u.report("avisos", wall.date(), false)["total"].toInt(), 2);
        // Lo guardado se lee igual desde otro proceso (Ajustes)
        u.flush(); Usage v; on(v); QCOMPARE(v.report("uso", wall.date(), false)["apps"], u.report("uso", wall.date(), false)["apps"]); QCOMPARE(QFile::permissions(Usage::configFile()) & (QFile::ReadGroup | QFile::ReadOther), QFile::Permissions());
    }
    void medianoche() {
        wall = QDateTime(QDate(2026, 12, 23), QTime(23, 58)); Usage u; on(u); u.setOn(true); u.record(); u.front("bc-music", "Música", "entretenimiento"); pass(300); u.flush();
        QCOMPARE(u.report("uso", QDate(2026, 12, 23), false)["total"].toInt(), 120); QCOMPARE(u.report("uso", QDate(2026, 12, 24), false)["total"].toInt(), 180); const QVariantMap w = u.report("uso", wall.date(), true); QCOMPARE(w["from"].toDate(), QDate(2026, 12, 21)); QCOMPARE(w["total"].toInt(), 300); QCOMPARE(w["average"].toInt(), 150); QCOMPARE(w["today"].toInt(), 3); QCOMPARE(w["apps"].toList()[0].toMap()["name"].toString(), "Música");
        QFile old(Usage::dir() + "/2026-10-01.json"); QVERIFY(old.open(QIODevice::WriteOnly)); old.close(); pass(86400); u.front("x"); u.flush(); QVERIFY(!old.exists());
    }
    void limite() {
        Usage u; on(u); u.setOn(true); u.setLimit({{"apps", QStringList{"bc-music"}}, {"cats", QStringList()}, {"min", QVariantList{60, 60, 30, 60, 60, 60, 60}}}); QCOMPARE(u.limitFor("bc-music")["min"].toList()[2].toInt(), 30); QVERIFY(u.limitFor("bc-mail").isEmpty());
        u.record(); QSignalSpy warn(&u, &Usage::warned), block(&u, &Usage::blockChanged); u.front("bc-music", "Música", "entretenimiento"); pass(1500); u.flush(); QCOMPARE(warn.size(), 1); QCOMPARE(warn[0][1].toString(), "Música"); QCOMPARE(warn[0][2].toInt(), 5); QVERIFY(u.block().isEmpty()); pass(299); u.flush(); QVERIFY(u.block().isEmpty()); QCOMPARE(warn.size(), 1);
        pass(1); u.flush(); QCOMPARE(u.block()["kind"].toString(), "limite"); QCOMPARE(u.block()["name"].toString(), "Música"); u.front("bc-mail", "Correo", "productividad"); QVERIFY(u.block().isEmpty()); QVERIFY(u.isBlocked("bc-music")); u.front("bc-music"); QVERIFY(!u.block().isEmpty());
        u.ignore(60); QVERIFY(u.block().isEmpty()); pass(61); u.flush(); QVERIFY(!u.block().isEmpty()); u.ignore(-1); pass(4000); u.flush(); QVERIFY(u.block().isEmpty()); wall = QDateTime(QDate(2026, 12, 24), QTime(9, 0)); u.flush(); pass(3599); u.flush(); QVERIFY(u.block().isEmpty()); pass(2); u.flush(); QVERIFY(!u.block().isEmpty());      // el jueves, una hora
        u.removeLimit(u.limitFor("bc-music")["id"].toString()); QVERIFY(u.block().isEmpty()); QVERIFY(u.limits().isEmpty()); QVERIFY(block.size() >= 6);
    }
    void categoria() {        // varias apps gastan el mismo tiempo; las permitidas no cuentan
        Usage u; on(u); u.setOn(true); u.setAllowed({"bc-clock"}); u.setLimit({{"apps", QStringList()}, {"cats", QStringList{"juegos"}}, {"min", QVariantList{20}}}); u.record(); u.front("ajedrez", "Ajedrez", "juegos"); pass(700); u.front("damas", "Damas", "juegos"); pass(500); u.flush(); QVERIFY(!u.block().isEmpty()); QCOMPARE(u.usedToday(u.limits()[0].toMap()), 1200); QVERIFY(u.isBlocked("cartas", "juegos")); QVERIFY(!u.isBlocked("cartas", "social"));
        u.front("bc-mail", "Correo", "productividad"); QVERIFY(u.block().isEmpty()); u.setLimit({{"apps", QStringList()}, {"cats", QStringList{"todas"}}, {"min", QVariantList{20}}}); QVERIFY(!u.block().isEmpty()); u.front("bc-clock", "Reloj", "utilidades"); QVERIFY(u.block().isEmpty()); u.front("bc-settings", "Ajustes", "utilidades"); QVERIFY(u.block().isEmpty());
    }
    void inactividad() {
        const QVariantMap d{{"on", true}, {"from", "22:00"}, {"to", "07:00"}, {"days", QVariantList{1, 1, 1, 1, 0, 0, 1}}}; const auto at = [](int day, int h, int m) { return QDateTime(QDate(2026, 12, day), QTime(h, m)); };
        QVERIFY(!Usage::resting(d, at(23, 21, 59))); QVERIFY(Usage::resting(d, at(23, 22, 0))); QVERIFY(Usage::resting(d, at(24, 6, 59))); QVERIFY(!Usage::resting(d, at(24, 7, 0))); QVERIFY(!Usage::resting(d, at(25, 23, 0))); QVERIFY(Usage::resting(d, at(25, 1, 0)));      // la noche del jueves llega al viernes; la del viernes, no
        wall = at(23, 21, 54); Usage u; on(u); u.setOn(true); u.setDowntime(d); u.record(); QSignalSpy warn(&u, &Usage::warned); u.front("firefox", "Firefox", "productividad"); QCOMPARE(warn.size(), 0); pass(90); u.flush(); QCOMPARE(warn.size(), 1); QCOMPARE(warn[0][0].toString(), "inactividad"); pass(300); u.flush(); QCOMPARE(u.block()["kind"].toString(), "inactividad"); u.front("bc-calculator", "Calculadora"); QVERIFY(u.block().isEmpty()); u.front("firefox"); u.ignore(900); QVERIFY(u.block().isEmpty()); pass(901); u.flush(); QVERIFY(!u.block().isEmpty()); u.away(true); QVERIFY(u.block().isEmpty()); u.away(false);
        // «Por hoy» dura hasta que acaba, aunque cambie el día; con el escritorio delante también se sabe que ha empezado
        u.ignore(-1); QVERIFY(u.shut().isEmpty()); wall = at(24, 1, 0); u.flush(); QVERIFY(u.block().isEmpty()); QVERIFY(!u.isBlocked("firefox")); wall = at(24, 21, 59); u.front(""); u.flush(); QVERIFY(u.shut().isEmpty()); QSignalSpy shut(&u, &Usage::shutChanged); wall = at(27, 22, 1); u.flush(); QCOMPARE(shut.size(), 1); QVERIFY(u.isBlocked("bc-mail")); QVERIFY(!u.isBlocked("bc-settings"));
    }
    void codigo() {
        Usage u; on(u); QVERIFY(u.tryCode("")); QVERIFY(u.setCode("", "2580")); QVERIFY(u.hasCode()); QFile f(Usage::configFile()); QVERIFY(f.open(QIODevice::ReadOnly)); QVERIFY(!f.readAll().contains("2580")); QVERIFY(u.tryCode("2580")); QVERIFY(!u.setCode("1111", "")); for (int i = 0; i < 4; ++i) QVERIFY(!u.tryCode("0000")); QCOMPARE(u.codeWait(), 60); QVERIFY(!u.tryCode("2580")); mono += 60000; QCOMPARE(u.codeWait(), 0); QVERIFY(u.tryCode("2580")); QVERIFY(u.setCode("2580", "")); QVERIFY(!u.hasCode());
    }
    void informe() {
        for (int d = 7; d <= 20; ++d) { UsageDay x; x.apps["a"].name = "A"; x.apps["a"].h[10] = d <= 13 ? 1000 : 1500; QDir().mkpath(Usage::dir()); QFile f(Usage::dir() + "/2026-12-" + QString::number(d).rightJustified(2, '0') + ".json"); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(x.write()); }
        { Usage u; on(u); u.setOn(true); u.record(); QSignalSpy r(&u, &Usage::weeklyReport); u.front("bc-mail", "Correo"); QCOMPARE(r.size(), 1); QCOMPARE(r[0][0].toInt(), 1500); QCOMPARE(r[0][1].toInt(), 50); u.front("x"); QCOMPARE(r.size(), 1); }
        Usage u; on(u); u.record(); QSignalSpy r(&u, &Usage::weeklyReport); u.front("bc-mail"); QCOMPARE(r.size(), 0); const QVariantMap w = u.report("uso", QDate(2026, 12, 16), true); QCOMPARE(w["average"].toInt(), 1500); QCOMPARE(w["percent"].toInt(), 50); QCOMPARE(w["days"].toInt(), 7); QCOMPARE(u.oldest(), QDate(2026, 12, 7));
    }
    void dosProcesos() {      // Ajustes cambia los límites y borra el historial; el panel se entera
        Usage p, a; on(p); on(a); a.watch(); p.record(); a.setOn(true); QTRY_VERIFY(p.on()); p.front("bc-mail", "Correo", "productividad"); pass(120); QSignalSpy s(&a, &Usage::dataChanged); p.flush(); QTRY_VERIFY(s.size() > 0); QCOMPARE(today(a, "bc-mail"), 120); a.setLimit({{"apps", QStringList{"bc-mail"}}, {"min", QVariantList{1}}}); QTRY_VERIFY(!p.block().isEmpty());
        a.clear(); QTRY_VERIFY(p.block().isEmpty()); pass(30); p.flush(); QCOMPARE(today(a, "bc-mail"), 30);
    }
};
QTEST_GUILESS_MAIN(TstUso)
#include "tst_uso.moc"
