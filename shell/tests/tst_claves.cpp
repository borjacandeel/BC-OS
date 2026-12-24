#include "../src/firefoxdata.h"
#include "../src/otp.h"
#include "../src/passwords.h"
#include "../src/qrcode.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QtTest>

class TestClaves : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir;
    std::unique_ptr<Passwords> demo(const QJsonArray &a) {
        const QString f = m_dir.filePath(QString("d%1.json").arg(qrand())); QFile o(f); if (!o.open(QIODevice::WriteOnly)) return {}; o.write(QJsonDocument(a).toJson()); o.close();
        qputenv("BC_CLAVES_DEMO", f.toUtf8()); auto p = std::make_unique<Passwords>(); qunsetenv("BC_CLAVES_DEMO"); return p;
    }
    static int qrand() { static int n = 0; return ++n; }
    static QVariantMap row(const Passwords &p, const QString &id) { for (const QVariant &v : p.items()) if (v.toMap().value("id") == id) return v.toMap(); return {}; }
private slots:
    void codigos() {
        // Los valores de la norma (RFC 6238, apéndice B)
        const QByteArray s = "1234567890";
        const QList<QPair<QString, QByteArray>> keys{{"SHA1", s.repeated(2)}, {"SHA256", (s.repeated(4)).left(32)}, {"SHA512", s.repeated(7).left(64)}};
        const QList<qint64> when{59, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000};
        const QStringList want{"94287082", "07081804", "14050471", "89005924", "69279037", "65353130", "46119246", "68084774", "67062674", "91819424", "90698825", "77737706", "90693936", "25091201", "99943326", "93441116", "38618901", "47863826"};
        for (int k = 0; k < 3; ++k) for (int i = 0; i < when.size(); ++i) { Otp o; o.secret = keys[k].second; o.algorithm = keys[k].first; o.digits = 8; QCOMPARE(o.code(when[i]), want[k * 6 + i]); }
        Otp a = Otp::parse("otpauth://totp/Ejemplo:yo%40ejemplo.es?secret=JBSWY3DPEHPK3PXP&issuer=Ejemplo&algorithm=SHA256&digits=8&period=60");
        QVERIFY(a.ok()); QCOMPARE(a.issuer, QString("Ejemplo")); QCOMPARE(a.account, QString("yo@ejemplo.es")); QCOMPARE(a.digits, 8); QCOMPARE(a.period, 60);
        const Otp b = Otp::parse(a.url()); QCOMPARE(b.secret, a.secret); QCOMPARE(b.account, a.account); QCOMPARE(b.algorithm, a.algorithm); QCOMPARE(b.code(1000000), a.code(1000000));
        QCOMPARE(Otp::parse(" jbsw y3dp-ehpk 3pxp ").code(59), Otp::parse("JBSWY3DPEHPK3PXP").code(59));
        for (const char *bad : {"", "hola", "https://ejemplo.es", "otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP", "otpauth://totp/x", "otpauth://totp/x?secret=1!", "otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&algorithm=MD5"}) QVERIFY2(!Otp::parse(bad).ok(), bad);
        for (int n = 1; n < 40; ++n) { QByteArray d; for (int i = 0; i < n; ++i) d.append(char(i * 37 + n)); QCOMPARE(Otp::base32(Otp::toBase32(d)), d); }
    }
    void qr() {
        const QString exe = QStandardPaths::findExecutable("zbarimg"); if (exe.isEmpty()) QSKIP("sin zbarimg");
        QStringList texts{"A", Passwords::wifiQr("Mi casa; \"5G\"", "a\\b:c,d", "WPA2"), "otpauth://totp/Ejemplo:yo%40ejemplo.es?secret=JBSWY3DPEHPK3PXP&issuer=Ejemplo"};
        for (int n : {14, 15, 60, 120, 230, 300, 480, 700, 1000, 1300}) { QString t; for (int i = 0; i < n; ++i) t += QChar('a' + (i * 7 + n) % 26); texts << t; }
        for (const QString &t : texts) {
            const QrMatrix m = QrMatrix::encode(t.toUtf8()); QVERIFY(m.side >= 21);
            QImage i((m.side + 8) * 5, (m.side + 8) * 5, QImage::Format_RGB32); i.fill(Qt::white); QPainter p(&i);
            for (int y = 0; y < m.side; ++y) for (int x = 0; x < m.side; ++x) if (m.at(x, y)) p.fillRect((x + 4) * 5, (y + 4) * 5, 5, 5, Qt::black);
            p.end(); const QString f = m_dir.filePath("qr.png"); QVERIFY(i.save(f));
            QProcess z; z.start(exe, {"-q", "--raw", f}); QVERIFY(z.waitForFinished(20000)); QCOMPARE(QString::fromUtf8(z.readAllStandardOutput()).trimmed(), t);
        }
        QCOMPARE(QrMatrix::encode(QByteArray(5000, 'x')).side, 0);
    }
    void leeQr() {
        if (QStandardPaths::findExecutable("zbarimg").isEmpty()) QSKIP("sin zbarimg");
        const QString url = "otpauth://totp/Ejemplo:yo%40ejemplo.es?secret=JBSWY3DPEHPK3PXP&issuer=Ejemplo";
        const auto draw = [this](const QString &t, const char *name) { const QrMatrix m = QrMatrix::encode(t.toUtf8()); QImage i(900, 700, QImage::Format_RGB32); i.fill(QColor("#e8e8ee")); QPainter p(&i); p.fillRect(300, 200, (m.side + 8) * 4, (m.side + 8) * 4, Qt::white);
            for (int y = 0; y < m.side; ++y) for (int x = 0; x < m.side; ++x) if (m.at(x, y)) p.fillRect(300 + (x + 4) * 4, 200 + (y + 4) * 4, 4, 4, Qt::black); p.end(); const QString f = m_dir.filePath(name); i.save(f); return f; };
        auto p = demo({}); QSignalSpy s(p.get(), &Passwords::scanned);
        p->scanImage(draw(url, "bien.png")); QVERIFY(s.wait(20000)); QCOMPARE(s.at(0).at(0).toString(), url);
        p->scanImage(draw("https://ejemplo.es", "otro.png")); QVERIFY(s.wait(20000)); QCOMPARE(s.at(1).at(1).toString(), QString("otro"));
        QImage blank(300, 300, QImage::Format_RGB32); blank.fill(Qt::white); blank.save(m_dir.filePath("nada.png")); p->scanImage(m_dir.filePath("nada.png")); QVERIFY(s.wait(20000)); QCOMPARE(s.at(2).at(1).toString(), QString("vacio"));
    }
    void fuerza() {
        for (const char *p : {"123456", "contraseña", "Verano", "hola1234", "Contraseña1", "P4ssw0rd!", "qwerty12", "RealMadrid2024", "aaaaaaaaaa", "abcdefgh1", "abcabcabc", "13579135791", "gato22pe", "libros2019", "Gatito22!", "k3$X"}) QVERIFY2(!Passwords::weakness(p).isEmpty(), p);
        for (const char *p : {"correcto-caballo-pila", "tR9#mQ2$vL7x", "hudfeq-Xybza4-nimwok", "El gato de mi vecina 7"}) QVERIFY2(Passwords::weakness(p).isEmpty(), p);
        QSet<QString> seen;
        for (int i = 0; i < 400; ++i) for (const char *k : {"segura", "simple", "facil"}) {
            const QString p = Passwords::generate(k); QVERIFY2(Passwords::weakness(p).isEmpty(), qPrintable(p)); QVERIFY(!seen.contains(p)); seen.insert(p);
            QVERIFY(p.contains(QRegularExpression("[a-z]")) && p.contains(QRegularExpression("[0-9]")) && p.count(QRegularExpression("[A-Z]")) == 1);
            QCOMPARE(int(p.size()), k[1] == 'i' ? 20 : k[0] == 's' ? 20 : 27); QCOMPARE(int(p.count('-')), k[1] == 'i' ? 0 : 2);
        }
    }
    void fichas() {
        const qint64 day = 86400000, now = QDateTime::currentMSecsSinceEpoch();
        auto p = demo({QJsonObject{{"id", "a"}, {"sites", QJsonArray{"https://www.ejemplo.es/entrar"}}, {"user", "yo"}, {"password", "misma-Clave-de-dos-93"}, {"otp", "JBSWY3DPEHPK3PXP"}},
                       QJsonObject{{"id", "b"}, {"title", "Banco"}, {"user", "yo"}, {"password", "misma-Clave-de-dos-93"}}, QJsonObject{{"id", "c"}, {"title", "Vieja"}, {"password", "x"}, {"deleted", double(now - 31 * day)}}});
        QCOMPARE(p->state(), QString("abierta")); QCOMPARE(p->items().size(), 2);          // la que llevaba más de 30 días en Eliminadas se va
        QCOMPARE(row(*p, "a").value("title").toString(), QString("ejemplo.es")); QCOMPARE(row(*p, "a").value("issues").toStringList(), QStringList{"repetida"}); QVERIFY(!row(*p, "a").contains("password"));
        QCOMPARE(p->code("a", 59000).value("code").toString(), Otp::parse("JBSWY3DPEHPK3PXP").code(59)); QCOMPARE(p->code("a", 59000).value("left").toDouble(), 1.0);
        const QString id = p->save({{"sites", QStringList{"tienda.es"}}, {"user", "yo"}, {"password", "hola1234"}}); QVERIFY(!id.isEmpty()); QCOMPARE(row(*p, id).value("issues").toStringList(), QStringList{"comun"});
        const qint64 first = p->get(id).value("modified").toLongLong(); QTest::qWait(5); p->save({{"id", id}, {"notes", "algo"}}); QCOMPARE(p->get(id).value("modified").toLongLong(), first);      // solo cuenta cambiar la contraseña
        p->save({{"id", id}, {"password", "tR9#mQ2$vL7x"}}); QVERIFY(p->get(id).value("modified").toLongLong() > first); QVERIFY(row(*p, id).value("issues").toStringList().isEmpty()); QCOMPARE(p->get(id).value("notes").toString(), QString("algo"));
        p->trash({"b"}); QVERIFY(row(*p, "b").value("deleted").toLongLong() > 0); QVERIFY(row(*p, "a").value("issues").toStringList().isEmpty()); p->trash({"b"}, false); QCOMPARE(row(*p, "b").value("deleted").toLongLong(), 0LL);
        p->lock(); QVERIFY(p->items().isEmpty()); QVERIFY(p->get("a").isEmpty()); QVERIFY(p->code("a").isEmpty()); QVERIFY(p->save({{"title", "x"}}).isEmpty());
    }
    void csv() {
        const QString safari = "Title,URL,Username,Password,Notes,OTPAuth\n\"ejemplo.es (yo@ejemplo.es)\",https://ejemplo.es/,yo@ejemplo.es,\"a,b\"\"c\",\"dos\nlíneas\",otpauth://totp/x?secret=JBSWY3DPEHPK3PXP\n";
        const QString chrome = "name,url,username,password,note\nejemplo.es,https://ejemplo.es/entrar,yo@ejemplo.es,\"a,b\"\"c\",\nBanco,https://banco.es,1234,zeta,\n";
        const QString firefox = "\"url\",\"username\",\"password\",\"httpRealm\",\"formActionOrigin\",\"guid\",\"timeCreated\",\"timeLastUsed\",\"timePasswordChanged\"\r\n\"https://foro.es\",\"yo\",\"p1\",,\"https://foro.es\",\"{1}\",\"1\",\"2\",\"3\"\r\n";
        const QString bitwarden = "folder,favorite,type,name,notes,fields,reprompt,login_uri,login_username,login_password,login_totp\n,,login,Correo,,,0,https://correo.es,yo,p2,JBSWY3DPEHPK3PXP\n,,note,Nota,solo texto,,0,,,,\n";
        auto l = Passwords::readCsv(safari); QCOMPARE(l.size(), 1); QCOMPARE(l[0].value("password").toString(), QString("a,b\"c")); QCOMPARE(l[0].value("notes").toString(), QString("dos\nlíneas")); QVERIFY(!l[0].contains("title")); QVERIFY(l[0].contains("otp"));
        QCOMPARE(Passwords::readCsv(chrome).size(), 2); QCOMPARE(Passwords::readCsv(chrome)[1].value("title").toString(), QString("Banco"));
        QCOMPARE(Passwords::readCsv(firefox).size(), 1); QCOMPARE(Passwords::readCsv(firefox)[0].value("password").toString(), QString("p1"));
        QCOMPARE(Passwords::readCsv(bitwarden).size(), 1); QVERIFY(Passwords::readCsv(bitwarden)[0].contains("otp"));
        QVERIFY(Passwords::readCsv("a,b\n1,2\n").isEmpty()); QVERIFY(Passwords::readCsv("").isEmpty());
        auto p = demo({}); QCOMPARE(p->add(l), 1); QCOMPARE(p->add(Passwords::readCsv(chrome)), 1); QCOMPARE(p->add(l), 0);      // la de ejemplo.es ya estaba, aunque Chrome la llame de otra manera
        const auto again = Passwords::readCsv(Passwords::writeCsv(l)); QCOMPARE(again.size(), 1); for (const char *k : {"password", "notes", "user", "otp", "sites"}) QCOMPARE(again[0].value(k), l[0].value(k));
    }
    void filtradas() {
        // Servidor de mentira: se mira que solo salgan cinco letras de la huella
        QTcpServer s; QVERIFY(s.listen(QHostAddress::LocalHost)); QStringList asked;
        connect(&s, &QTcpServer::newConnection, &s, [&] { QTcpSocket *c = s.nextPendingConnection(); connect(c, &QTcpSocket::readyRead, c, [&asked, c] { const QString q = QString::fromLatin1(c->readAll()).section(' ', 1, 1); asked << q;
            const QByteArray b = q == "/range/5BAA6" ? "0018A45C4D1DEF81644B54AB7F969B88D65:0\r\n1E4C9B93F3F0682250B6CF8331B7EE68FD8:9545824\r\n" : "003D68EB55068C33ACE09247EE4C639306B:3\r\n";
            c->write("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: " + QByteArray::number(b.size()) + "\r\n\r\n" + b); c->disconnectFromHost(); }); });
        qputenv("BC_FILTRADAS", "http://127.0.0.1:" + QByteArray::number(s.serverPort()));
        auto p = demo({QJsonObject{{"id", "a"}, {"title", "A"}, {"password", "password"}}, QJsonObject{{"id", "b"}, {"title", "B"}, {"password", "tR9#mQ2$vL7x"}}});
        p->checkLeaks(); QVERIFY(p->checking()); QTRY_VERIFY(!p->checking()); qunsetenv("BC_FILTRADAS");
        QCOMPARE(asked.size(), 2); for (const QString &a : asked) QCOMPARE(int(a.size()), 12);
        QVERIFY(row(*p, "a").value("issues").toStringList().contains("filtrada")); QVERIFY(!row(*p, "b").value("issues").toStringList().contains("filtrada"));
    }
    void llavero() {
        // El de verdad (gnome-keyring), si lo hay: dbus-run-session -- sh -c 'echo clave | gnome-keyring-daemon --unlock --components=secrets; BC_LLAVERO=1 ./tst_claves llavero'
        if (qEnvironmentVariableIsEmpty("BC_LLAVERO")) QSKIP("sin llavero de pruebas");
        QString id, id2;
        { Passwords p; QSignalSpy bad(&p, &Passwords::failed); p.opened(); QTRY_COMPARE_WITH_TIMEOUT(p.state(), QString("abierta"), 20000); const int n = p.items().size();
          id = p.save({{"title", "Señal ñ €"}, {"sites", QStringList{"ejemplo.es"}}, {"user", "yo"}, {"password", "clave-MUY-secreta-31337"}, {"notes", "a\nb"}}); id2 = p.save({{"title", "Otra"}, {"password", "z9"}});
          p.save({{"id", id}, {"password", "clave-MUY-secreta-31338"}}); QCOMPARE(int(p.items().size()), n + 2); QTest::qWait(50); QVERIFY(bad.isEmpty()); }
        { Passwords p; p.opened(); QTRY_COMPARE_WITH_TIMEOUT(p.state(), QString("abierta"), 20000); QCOMPARE(p.get(id).value("password").toString(), QString("clave-MUY-secreta-31338")); QCOMPARE(p.get(id).value("title").toString(), QString("Señal ñ €"));
          QCOMPARE(p.get(id2).value("password").toString(), QString("z9")); p.erase({id2}); }
        { Passwords p; p.opened(); QTRY_COMPARE_WITH_TIMEOUT(p.state(), QString("abierta"), 20000); QVERIFY(p.get(id2).isEmpty()); QVERIFY(!p.get(id).isEmpty()); p.lock(); QVERIFY(p.get(id).isEmpty()); }
    }
    void firefox() {
        if (qEnvironmentVariableIsEmpty("BC_FIREFOX")) QSKIP("sin perfil de pruebas");
        const QStringList d = FirefoxData::profiles("logins.json"); QCOMPARE(d.size(), 1); QString e; auto l = FirefoxData::logins(d[0], "", &e);
        if (qEnvironmentVariable("BC_FIREFOX") == "maestra") { QCOMPARE(e, QString("maestra")); e.clear(); l = FirefoxData::logins(d[0], "maestra1", &e); }
        QCOMPARE(e, QString()); QCOMPARE(l.size(), 2); QCOMPARE(l[0].url, QString("https://ejemplo.es")); QCOMPARE(l[0].user, QString("yo@ejemplo.es")); QCOMPARE(l[0].password, QString("cláve ñ 1")); QCOMPARE(l[1].password, QString("dos")); QVERIFY(l[0].modified > 0);
        const auto i = FirefoxData::icons({"ejemplo.es", "foro.es", "nadie.es"}); QCOMPARE(i.value("ejemplo.es"), QByteArray("GRANDE")); QCOMPARE(i.value("foro.es"), QByteArray("FORO")); QVERIFY(!i.contains("nadie.es"));
    }
    void anfitrion() {
        QCOMPARE(Passwords::host("https://www.ejemplo.es/a?b"), QString("ejemplo.es")); QCOMPARE(Passwords::host("ejemplo.es"), QString("ejemplo.es")); QCOMPARE(Passwords::host("Caja fuerte"), QString()); QCOMPARE(Passwords::host("banco"), QString());
        QCOMPARE(Passwords::wifiQr("Casa", "a;b", "WPA3"), QString("WIFI:T:WPA;S:Casa;P:a\\;b;;")); QCOMPARE(Passwords::wifiQr("Bar", "", ""), QString("WIFI:T:nopass;S:Bar;;"));
    }
};
QTEST_MAIN(TestClaves)
#include "tst_claves.moc"
