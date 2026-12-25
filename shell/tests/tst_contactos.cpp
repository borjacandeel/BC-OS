// Contactos: tarjetas de otros programas, listas, repetidos y sincronización CardDAV entre dos equipos contra el servidor de mentira.
#include "../src/calsync.h"
#include "../src/contacts.h"
#include "../src/ical.h"
#include "../src/vcard.h"
#include <QBuffer>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QtTest>

static QVariantMap one(const char *t, const QString &v) { return {{"t", t}, {"v", v}}; }
static QStringList names(const QVariantList &l) { QStringList o; for (const QVariant &v : l) o << v.toMap().value("name").toString(); return o; }
static QString idOf(const Contacts &c, const QString &n) { for (const QVariant &v : c.items()) if (v.toMap().value("name").toString() == n) return v.toMap().value("id").toString(); return {}; }
static QByteArray jpg(int w, int h, const QColor &c) { QImage i(w, h, QImage::Format_RGB32); i.fill(c); QByteArray b; QBuffer o(&b); o.open(QIODevice::WriteOnly); i.save(&o, "PNG"); return b; }
class TstContactos : public QObject {
    Q_OBJECT
    QProcess m_srv; QString m_url;
    static QByteArray get(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? x.readAll() : QByteArray(); }
    static void put(const QString &f, const QByteArray &d) { QFile x(f); QVERIFY(x.open(QIODevice::WriteOnly)); x.write(d); }
    QJsonObject server() { DavClient d; return QJsonDocument::fromJson(d.send("GET", QUrl(m_url + "/_estado")).body).object().value("cols").toObject().value("/dav/books/ana/contactos/").toObject().value("items").toObject(); }
    void outside(const QJsonObject &o) { DavClient d; QCOMPARE(d.send("POST", QUrl(m_url + "/_pon"), QJsonDocument(o).toJson()).status, 200); }
private slots:
    void initTestCase() { qputenv("BC_CUENTAS", "/no/existe"); m_srv.start("python3", {BC_SRC "/tests/fake_caldav.py", BC_SRC "/tests/festivos.ics"}); QVERIFY(m_srv.waitForReadyRead(8000)); m_url = "http://127.0.0.1:" + QString::fromLatin1(m_srv.readLine()).trimmed(); }
    void cleanupTestCase() { m_srv.kill(); m_srv.waitForFinished(2000); }

    void tarjetaDeApple() {
        const QByteArray in = "BEGIN:VCARD\r\nVERSION:3.0\r\nPRODID:-//Apple Inc.//iOS//EN\r\nN:Vidal;Marta;;Dra.;\r\nFN:Dra. Marta Vidal\r\nNICKNAME:Tita\r\nORG:Taller Norte;Dise\xC3\xB1o\r\nTITLE:Arquitecta\r\nTEL;type=IPHONE;type=CELL;type=VOICE;type=pref:600 11 22 33\r\n"
            "TEL;type=HOME;type=FAX:910000001\r\nitem1.TEL:+34 910 00 00 02\r\nitem1.X-ABLabel:Taller\\, planta 2\r\nEMAIL;type=INTERNET;type=WORK:marta@example.com\r\nitem2.ADR;type=HOME;type=pref:;;Calle Mayor\\, 5\\n2\xC2\xBA A;Alicante;Alicante;03001;Espa\xC3\xB1\x61\r\n"
            "item2.X-ABADR:es\r\nitem3.URL;type=pref:https://example.com\r\nitem3.X-ABLabel:_$!<HomePage>!$_\r\nBDAY;X-APPLE-OMIT-YEAR=1604;VALUE=date:1604-02-29\r\nitem4.X-ABDATE;type=pref:2015-06-20\r\nitem4.X-ABLabel:_$!<Anniversary>!$_\r\n"
            "X-SOCIALPROFILE;type=mastodon;x-user=tita:https://example.social/@tita\r\nNOTE:Una nota\\nde dos l\xC3\xADneas\r\nX-RARO:se queda\r\nUID:ABC-1\r\nEND:VCARD\r\n";
        const QList<IcalComp> l = VCard::split(in); QCOMPARE(l.size(), 1); IcalComp c = l.first(); QVariantMap m = VCard::read(c);
        QCOMPARE(m.value("name").toString(), "Dra. Marta Vidal"); QCOMPARE(m.value("last").toString(), "Vidal"); QCOMPARE(m.value("org").toString(), "Taller Norte"); QCOMPARE(m.value("dept").toString(), "Diseño"); QCOMPARE(m.value("bday").toString(), "--02-29");
        QCOMPARE(m.value("phones").toList(), (QVariantList{one("iphone", "600 11 22 33"), one("fax-casa", "910000001"), one("Taller, planta 2", "+34 910 00 00 02")})); QCOMPARE(m.value("emails").toList(), QVariantList{one("trabajo", "marta@example.com")});
        const QVariantMap a = m.value("addresses").toList().first().toMap(); QCOMPARE(a.value("street").toString(), "Calle Mayor, 5\n2º A"); QCOMPARE(a.value("zip").toString(), "03001"); QCOMPARE(m.value("urls").toList(), QVariantList{one("web", "https://example.com")}); QCOMPARE(m.value("dates").toList(), QVariantList{one("aniversario", "2015-06-20")});
        QCOMPARE(m.value("social").toList().first().toMap().value("v").toString(), "tita"); QCOMPARE(m.value("note").toString(), "Una nota\nde dos líneas");
        // Cambiar un teléfono no toca lo demás, ni lo que BC OS no entiende
        QVariantList t = m.value("phones").toList(); t[1] = one("trabajo", "910000009"); m["phones"] = t; VCard::apply(c, m, {"phones"}); const QByteArray out = c.toBytes();
        QVERIFY(out.contains("X-RARO:se queda")); QVERIFY(out.contains("TYPE=IPHONE;TYPE=CELL;TYPE=VOICE;TYPE=PREF:600 11 22 33") || out.contains("TYPE=IPHONE;TYPE=CELL;TYPE=VOICE;TYPE=pref:600 11 22 33")); QVERIFY(out.contains("TEL;TYPE=WORK:910000009")); QVERIFY(!out.contains("910000001")); QVERIFY(out.contains("item1.X-ABLABEL:Taller\\, planta 2")); QVERIFY(out.contains("item2.X-ABADR:es"));
        const QVariantMap back = VCard::read(VCard::split(out).first()); for (const QString &k : VCard::fields()) QCOMPARE(back.value(k), m.value(k));
        // Nada de lo escrito puede colar otra línea
        m["last"] = "X\r\nNOTE:colada"; m["emails"] = QVariantList{one("a\nTEL:1", "b\nTEL:2")}; VCard::apply(c, m, {"last", "emails"}); QCOMPARE(c.toBytes().count("\r\nNOTE"), 1); QVERIFY(!c.toBytes().contains("\nTEL:"));
    }
    void tarjetasAntiguas() {
        const QList<IcalComp> l = VCard::split("BEGIN:VCARD\r\nVERSION:2.1\r\nN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:N=C3=BA=C3=B1ez;In=C3=A9s;;;\r\nFN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:In=C3=A9s N=C3=BA=\r\n=C3=B1ez\r\nTEL;CELL;PREF:600000001\r\nTEL;WORK:600000002\r\nEND:VCARD\r\n"
            "BEGIN:VCARD\nVERSION:4.0\nFN:Hugo Serra\nTEL;VALUE=uri;TYPE=\"cell,voice\";PREF=1:tel:+34-600-000-003\nEMAIL;TYPE=home:hugo@example.com\nBDAY:19900305\nEND:VCARD\nBEGIN:VCARD\nVERSION:3.0\nFN:Talleres Ruiz\nORG:Talleres Ruiz\nX-ABShowAs:COMPANY\nEND:VCARD\nbasura"); QCOMPARE(l.size(), 3);
        const QVariantMap a = VCard::read(l[0]), b = VCard::read(l[1]), c = VCard::read(l[2]); QCOMPARE(a.value("name").toString(), "Inés Núñez"); QCOMPARE(a.value("phones").toList(), (QVariantList{one("movil", "600000001"), one("trabajo", "600000002")}));
        QCOMPARE(b.value("last").toString(), "Serra"); QCOMPARE(b.value("phones").toList(), QVariantList{one("movil", "+34-600-000-003")}); QCOMPARE(b.value("bday").toString(), "1990-03-05"); QVERIFY(c.value("company").toBool()); QCOMPARE(c.value("name").toString(), "Talleres Ruiz");
    }
    void libreta() {
        QTemporaryDir d; Contacts c(nullptr, d.path()); const QString a = c.save({{"first", "Marta"}, {"last", "Vidal"}, {"phones", QVariantList{one("movil", "+34 600 11 22 33"), one("casa", " ")}}, {"emails", QVariantList{one("casa", "marta@example.com")}}, {"bday", "1990-12-28"}}), b = c.save({{"first", "Álvaro"}, {"last", "Ñíguez"}}), z = c.save({{"company", true}, {"org", "Ñam Ñam"}});
        c.save({{"first", "Ana"}, {"last", "Núñez"}, {"bday", "--01-02"}}); c.save({{"first", "Óscar"}}); QCOMPARE(names(c.items()), (QStringList{"Ana Núñez", "Ñam Ñam", "Álvaro Ñíguez", "Óscar", "Marta Vidal"})); QStringList let; for (const QVariant &v : c.items()) let << v.toMap().value("letter").toString(); QCOMPARE(let, (QStringList{"N", "Ñ", "Ñ", "O", "V"}));
        c.setOrder("nombre"); QCOMPARE(names(c.items()).first(), "Álvaro Ñíguez"); QCOMPARE(c.get(a).value("phones").toList().size(), 1); QCOMPARE(c.who("600112233").value("name").toString(), "Marta Vidal"); QCOMPARE(c.who("MARTA@example.com").value("id").toString(), a); QVERIFY(c.who("nadie@example.com").isEmpty());
        const QVariantList cu = c.birthdays("2026-12-24", 14); QCOMPARE(names(cu), (QStringList{"Marta Vidal", "Ana Núñez"})); QCOMPARE(cu[0].toMap().value("age").toInt(), 36); QCOMPARE(cu[1].toMap().value("date").toString(), "2027-01-02");
        // Listas
        const QString g = c.newGroup("Amistades", {}); c.addTo(g, {a, b, a}); QCOMPARE(c.groups().first().toMap().value("uids").toStringList().size(), 2); c.takeFrom(g, {b}); c.renameGroup(g, "Gente"); QCOMPARE(names(c.groups()), QStringList{"Gente"}); QCOMPARE(c.items().size(), 5);
        // Borrar y deshacer
        c.setMe(a); c.remove({a, z}); QCOMPARE(c.items().size(), 3); QCOMPARE(c.me(), QString()); QVERIFY(c.undoable()); c.undo(); QCOMPARE(c.items().size(), 5); QCOMPARE(c.get(a).value("name").toString(), "Marta Vidal");
        // Repetidos
        const QString r = c.save({{"first", "Marta"}, {"last", "Vidal"}, {"job", "Arquitecta"}, {"phones", QVariantList{one("trabajo", "600112233"), one("trabajo", "910000002")}}}); QCOMPARE(c.repeated().size(), 1); QCOMPARE(c.repeated().first().toStringList().size(), 2); c.unite({a, r}); QCOMPARE(c.items().size(), 5); QCOMPARE(c.get(a).value("phones").toList().size(), 2); QCOMPARE(c.get(a).value("job").toString(), "Arquitecta"); QVERIFY(c.repeated().isEmpty());
        // Foto, exportar e importar en otro equipo
        put(d.path() + "/f.png", jpg(900, 600, Qt::red)); const QString p = c.photoFrom(d.path() + "/f.png"); QCOMPARE(QImage(p).size(), QSize(512, 512)); QVariantMap m = c.get(a); m["photo"] = p; c.save(m); QCOMPARE(c.get(a).value("photo").toString(), p); QVERIFY(c.take({a, b}, d.path() + "/x.vcf"));
        QTemporaryDir e; Contacts o(nullptr, e.path()); QVariantMap res = o.bring(d.path() + "/x.vcf"); QCOMPARE(res.value("added").toInt(), 2); QCOMPARE(QImage(o.get(idOf(o, "Marta Vidal")).value("photo").toString()).size(), QSize(512, 512)); res = o.bring(d.path() + "/x.vcf"); QCOMPARE(res.value("added").toInt() + res.value("updated").toInt(), 0); QVERIFY(o.bring(d.path() + "/f.png").value("error").toBool()); QVERIFY(c.card(a).contains("TEL:+34 600 11 22 33"));
    }
    void sincroniza() {
        QTemporaryDir da, db, keys; qputenv("BC_CLAVES", (keys.path() + "/claves.json").toUtf8()); CalSync a(da.path()), b(db.path()); const QVariantMap acc{{"type", "caldav"}, {"server", m_url}, {"user", "ana"}};
        const QVariantMap r = a.addAccount(acc, "clave"); QVERIFY2(r.value("ok").toBool(), r.value("error").toString().toUtf8()); QVERIFY(b.addAccount(acc, "clave").value("ok").toBool()); QVERIFY(a.all()); QVERIFY(b.all());
        Contacts A(nullptr, da.path()), B(nullptr, db.path()); const auto both = [&] { QVERIFY2(a.all(), get(da.path() + "/cuentas-estado.json")); QVERIFY2(b.all(), get(db.path() + "/cuentas-estado.json")); QVERIFY2(a.all(), get(da.path() + "/cuentas-estado.json")); }; const auto fresh = [&] { QTest::qWait(250); };
        fresh(); QCOMPARE(A.books().size(), 2); const QString bk = A.books().at(1).toMap().value("id").toString(); QCOMPARE(A.books().at(1).toMap().value("name").toString(), "Contactos"); A.setBook(bk); const QString id = A.save({{"first", "Marta"}, {"last", "Vidal"}, {"phones", QVariantList{one("movil", "600112233")}}}); A.save({{"first", "Local"}, {"book", ""}}); both(); fresh();
        QCOMPARE(names(B.items()), QStringList{"Marta Vidal"}); QCOMPARE(server().size(), 1); const QString bid = idOf(B, "Marta Vidal");
        // Los dos cambian campos distintos a la vez: se quedan los dos cambios
        QVariantMap m = A.get(id); m["job"] = "Arquitecta"; A.save(m); m = B.get(bid); m["note"] = "Vecina"; m["emails"] = QVariantList{one("casa", "marta@example.com")}; B.save(m); both(); QVERIFY(b.all()); fresh();
        for (const QVariantMap &x : {A.get(id), B.get(bid)}) { QCOMPARE(x.value("job").toString(), "Arquitecta"); QCOMPARE(x.value("note").toString(), "Vecina"); QCOMPARE(x.value("emails").toList().size(), 1); QCOMPARE(x.value("phones").toList().size(), 1); QVERIFY(!x.value("pending").toBool()); }
        // Una lista y una foto viajan; lo de otro programa entra; lo borrado se va en los dos
        const QString g = A.newGroup("Vecinos", bk); A.addTo(g, {id}); put(da.path() + "/f.png", jpg(80, 80, Qt::blue)); m = A.get(id); m["photo"] = A.photoFrom(da.path() + "/f.png"); A.save(m); outside({{"path", "/dav/books/ana/contactos/x.vcf"}, {"data", "BEGIN:VCARD\r\nVERSION:3.0\r\nUID:x\r\nN:Serra;Hugo;;;\r\nFN:Hugo Serra\r\nEND:VCARD\r\n"}}); both(); fresh();
        QCOMPARE(names(B.items()), (QStringList{"Hugo Serra", "Marta Vidal"})); QCOMPARE(names(B.groups()), QStringList{"Vecinos"}); QCOMPARE(B.groups().first().toMap().value("uids").toStringList().size(), 1); QVERIFY(QFile::exists(B.get(bid).value("photo").toString()));
        B.remove({idOf(B, "Hugo Serra")}); QCOMPARE(B.items().size(), 1); QVERIFY(b.all()); QVERIFY(a.all()); fresh(); QCOMPARE(names(A.items()), (QStringList{"Local", "Marta Vidal"})); QCOMPARE(server().size(), 2);
        B.undo(); both(); fresh(); QVERIFY(names(A.items()).contains("Hugo Serra"));
        // Sin contactos: se quitan los suyos de aquí, no del servidor
        const QString account = r.value("id").toString(); JsonStore s(da.path() + "/cuentas.json"); s.edit([&](QVariantList &l) { QVariantMap x = l[0].toMap(); x["contacts"] = false; l[0] = x; return true; }); QVERIFY(a.all()); fresh(); QCOMPARE(names(A.items()), QStringList{"Local"}); QVERIFY(server().size() >= 3); QVERIFY(a.removeAccount(account)); fresh(); QCOMPARE(names(A.items()), QStringList{"Local"});
    }
    // Contra un servidor de verdad, a mano: BC_REAL="http://127.0.0.1:5232/ ana clave"
    void servidorReal() {
        const QStringList w = qEnvironmentVariable("BC_REAL").split(' ', Qt::SkipEmptyParts); if (w.size() < 3) QSKIP("sin BC_REAL"); QTemporaryDir da, db, keys; qputenv("BC_CLAVES", (keys.path() + "/claves.json").toUtf8()); CalSync a(da.path()), b(db.path()); const QVariantMap acc{{"type", w.value(3, "caldav")}, {"server", w[0]}, {"user", w[1]}};
        QVERIFY(a.addAccount(acc, w[2]).value("ok").toBool()); QVERIFY(b.addAccount(acc, w[2]).value("ok").toBool()); QVERIFY2(a.all(), get(da.path() + "/cuentas-estado.json")); Contacts A(nullptr, da.path()), B(nullptr, db.path()); QVERIFY2(A.books().size() > 1, get(da.path() + "/libretas.json")); A.setBook(A.books().at(1).toMap().value("id").toString());
        const QString id = A.save({{"first", "Inés"}, {"last", "Ñu; «coma, y punto»"}, {"note", "a\nb " + QString(300, u'ñ')}, {"addresses", QVariantList{QVariantMap{{"t", "casa"}, {"street", "C/ Mayor, 5\n2º"}, {"zip", "03001"}}}}, {"dates", QVariantList{one("aniversario", "--06-20")}}, {"bday", "--02-29"}}); QVERIFY2(a.all(), get(da.path() + "/cuentas-estado.json")); QVERIFY(b.all()); QTest::qWait(300);
        const QString bid = B.items().value(0).toMap().value("id").toString(); QVariantMap x = A.get(id), y = B.get(bid); for (const QString &k : VCard::fields()) QCOMPARE(y.value(k), x.value(k)); y["job"] = "Médica"; B.save(y); x["nick"] = "Ine"; A.save(x); QVERIFY(b.all()); QVERIFY2(a.all(), get(da.path() + "/cuentas-estado.json")); QVERIFY(a.all()); QTest::qWait(300); QCOMPARE(A.get(id).value("job").toString(), "Médica"); QCOMPARE(A.get(id).value("nick").toString(), "Ine");
        A.remove({id}); QVERIFY(a.all()); QVERIFY(b.all()); QTest::qWait(300); QVERIFY(B.items().isEmpty());
    }
};
int main(int argc, char **argv) { qputenv("TZ", "Europe/Madrid"); qputenv("QT_QPA_PLATFORM", "offscreen"); qunsetenv("BC_CALDAV_PRUEBA"); for (const char *v : {"http_proxy", "HTTP_PROXY"}) qunsetenv(v); QGuiApplication app(argc, argv); TstContactos t; return QTest::qExec(&t, argc, argv); }
#include "tst_contactos.moc"
