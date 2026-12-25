#include <QtTest>
#include "../src/speechtext.h"
#include "../src/dictation.h"
#include <QTcpServer>
#include <QTcpSocket>

// «palabra palabra | palabra» → tiempos: | es una pausa corta (0,4 s) y || una larga (1 s)
static QList<SpeechWord> say(const QString &s, double t = 0) {
    QList<SpeechWord> l; for (const QString &w : s.split(' ', Qt::SkipEmptyParts)) { if (w == "|") t += .4; else if (w == "||") t += 1; else { l << SpeechWord{w, t, t + .3}; t += .32; } } return l;
}
static QString full(const QString &s, const QString &lang = "es", bool punct = true) { SpeechText t(lang, punct); QString o = t.commit(say(s)); return o + t.finish(); }

class TstDictado : public QObject {
    Q_OBJECT
private slots:
    void texto_data() {
        QTest::addColumn<QString>("dicho"); QTest::addColumn<QString>("escrito");
        const auto t = [](const char *a, const char *b) { QTest::newRow(a) << QString::fromUtf8(a) << QString::fromUtf8(b); };
        t("hola marta coma qué tal estás", "Hola marta, qué tal estás");
        t("hola marta || qué tal estás", "Hola marta. ¿Qué tal estás?");
        t("fotos de la cabaña", "Fotos de la cabaña");
        t("mañana llego tarde | empezad sin mí || llevaré el postre", "Mañana llego tarde, empezad sin mí. Llevaré el postre.");
        t("voy a la | tienda", "Voy a la tienda");                                     // pausa para pensar
        t("voy al cine || con marta", "Voy al cine con marta");
        t("quedamos en el punto de encuentro", "Quedamos en el punto de encuentro");
        t("está hecho punto mañana lo envío punto", "Está hecho. Mañana lo envío.");
        t("está hecho punto y aparte mañana más", "Está hecho.\nMañana más");
        t("querida ana dos puntos nueva línea te escribo desde jaca", "Querida ana:\nTe escribo desde jaca");
        t("abrir interrogación vienes cerrar interrogación", "¿Vienes?");
        t("dónde está el tren punto en la vía dos", "¿Dónde está el tren? En la vía dos");
        t("lucía arroba correo punto es", "Lucía@correo.es");
        t("mi web es taller guion norte punto com", "Mi web es taller-norte.com");
        t("quiero que coma verdura", "Quiero que coma verdura");
        t("compra pan coma leche coma huevos", "Compra pan, leche, huevos");
        t("abrir paréntesis o no cerrar paréntesis", "(O no)");
        t("esto es vece o ese", "Esto es BC OS");
        // Cifras
        t("tengo dos perros y quince gatos", "Tengo dos perros y 15 gatos");
        t("nací en mil novecientos noventa y uno", "Nací en 1991");
        t("en dos mil veintiséis", "En 2026");
        t("cuesta doce mil quinientos euros", "Cuesta 12.500\u00a0€");
        t("cuesta cinco euros", "Cuesta 5\u00a0€");
        t("sube un tres coma cinco por ciento", "Sube un 3,5\u00a0%");
        t("el cinco de enero", "El 5 de enero");
        t("son dos millones de personas", "Son 2 millones de personas");
        t("llama al seiscientos doce treinta y cuatro cincuenta y seis setenta y ocho", "Llama al 612 34 56 78");
        t("el código es siete tres cero nueve uno dos", "El código es 730912");
        t("uno dos tres probando", "Uno dos tres probando");
        t("un momento", "Un momento");
        // Horas
        t("quedamos a las ocho", "Quedamos a las 8");
        t("llego a las cinco y media", "Llego a las 5:30");
        t("sobre las siete menos cuarto", "Sobre las 6:45");
        t("el tren sale a las diez y veinte", "El tren sale a las 10:20");
        t("a las nueve quince", "A las 9:15");
        t("a la una y cuarto", "A la 1:15");
        t("las dos hermanas", "Las dos hermanas");
    }
    void texto() { QFETCH(QString, dicho); QFETCH(QString, escrito); QCOMPARE(full(dicho), escrito); }
    void trozos() {             // lo que llega en varias veces se une bien
        SpeechText t; QCOMPARE(t.commit(say("hola marta")), "Hola marta"); QCOMPARE(t.commit(say("ya he llegado", 2)), ". Ya he llegado"); QCOMPARE(t.commit(say("coma pero no veo a nadie", 3.2)), ", pero no veo a nadie"); QCOMPARE(t.finish(), ".");
    }
    void previo() { SpeechText t; t.commit(say("hola marta")); QCOMPARE(t.preview("ya he"), "ya he"); QCOMPARE(t.preview(""), ""); SpeechText u; QCOMPARE(u.preview("cómo estás"), "¿Cómo estás"); QCOMPARE(u.commit(say("bien")), "Bien"); }
    void sinPuntuacion() { QCOMPARE(full("hola marta || qué tal estás", "es", false), "Hola marta qué tal estás"); }
    void otrosIdiomas() {
        QCOMPARE(full("hello comma how are you question mark i'm fine period", "en"), "Hello, how are you? I'm fine."); QCOMPARE(full("bonjour virgule à demain point", "fr"), "Bonjour, à demain."); QCOMPARE(full("ciao punto e a capo a presto", "it"), "Ciao.\nA presto");
    }

    // ---- Escuchar y escribir, con un «wtype» de mentira que apunta lo que escribe ----------------
    void initTestCase() {
        QVERIFY(m_home.isValid()); qputenv("XDG_CONFIG_HOME", (m_home.path() + "/c").toUtf8()); qputenv("XDG_DATA_HOME", (m_home.path() + "/d").toUtf8()); qputenv("WAYLAND_DISPLAY", "wayland-prueba");
        QDir().mkpath(m_home.path() + "/bin"); QFile w(m_home.path() + "/bin/wtype"); QVERIFY(w.open(QIODevice::WriteOnly)); w.write("#!/bin/sh\n[ \"$1\" = -- ] && shift\nsleep 0.02\nprintf %s \"$1\" >> \"" + m_home.path().toUtf8() + "/escrito\"\n"); w.close(); w.setPermissions(QFile::Permissions(0x7755));
        if (!qEnvironmentVariableIsSet("BC_VOSK")) qputenv("BC_VOSK", (m_home.path() + "/bin/wtype").toUtf8());      // solo para que cuente como instalado
        qputenv("PATH", (m_home.path() + "/bin:").toUtf8() + qgetenv("PATH"));
    }
    void orden() { QCOMPARE(Dictation::typeCommand("- hola"), (QStringList{"wtype", "--", "- hola"})); }
    void ajustes() {
        Dictation a, b; b.watch(); QVERIFY(!a.on()); QVERIFY(!a.ready()); QSignalSpy s(&b, &Dictation::changed); a.setPunctuation(false); a.setLang("fr"); a.setLang("xx"); QCOMPARE(a.lang(), "fr"); QTRY_COMPARE(b.lang(), "fr"); QVERIFY(!b.punctuation()); a.setLang("es"); a.setPunctuation(true); QTRY_COMPARE(b.lang(), "es");
    }
    void sinIdioma() { Dictation d; d.begin(); QCOMPARE(d.state(), ""); QVERIFY(d.error() == "motor" || d.error() == "modelo"); }
    void descargaMala() {       // lo que llega no es lo esperado: no se instala nada
        QTcpServer web; QVERIFY(web.listen(QHostAddress::LocalHost)); connect(&web, &QTcpServer::newConnection, &web, [&] { auto *c = web.nextPendingConnection(); connect(c, &QTcpSocket::readyRead, c, [c] { c->readAll(); c->write("HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\nhola"); c->disconnectFromHost(); }); });
        qputenv("BC_DICTADO_WEB", "http://127.0.0.1:" + QByteArray::number(web.serverPort()) + "/"); Dictation d; d.setOn(true); QCOMPARE(d.loading(), "es"); QTRY_COMPARE(d.loading(), ""); QCOMPARE(d.problem(), "archivo"); QVERIFY(!Dictation::installed("es")); QVERIFY(!d.on());
        web.close(); d.setOn(true); QTRY_COMPARE(d.problem(), "red"); QVERIFY(QDir(m_home.path() + "/d/bc/dictado").entryList(QDir::Files | QDir::Hidden).isEmpty());
    }
    // Con un ayudante de mentira: sin micrófono avisa (aunque el modelo siga cargando) y, si se desconecta a medias, escribe lo entendido
    void sinMicrofono_data() { QTest::addColumn<QByteArray>("dice"); QTest::addColumn<QString>("escribe"); QTest::newRow("no hay") << QByteArray("E mic\nL\nT {\"text\":\"\"}\nF\n") << QString();
                               QTest::newRow("a medias") << QByteArray("L\nN 0.5\nT {\"result\":[{\"word\":\"hola\",\"start\":0,\"end\":0.4}]}\nE mic\nF\n") << QString("Hola"); }
    void sinMicrofono() {
        QFETCH(QByteArray, dice); QFETCH(QString, escribe); const QString f = m_home.path() + "/bin/oido"; QFile w(f); QVERIFY(w.open(QIODevice::WriteOnly)); w.write("#!/bin/sh\n[ \"$1\" ] || exit\nprintf '" + QByteArray(dice).replace("\n", "\\n") + "'\n"); w.close(); w.setPermissions(QFile::Permissions(0x7755));
        QDir().mkpath(m_home.path() + "/d/bc/dictado/ca/am"); QFile m(m_home.path() + "/d/bc/dictado/ca/am/final.mdl"); QVERIFY(m.open(QIODevice::WriteOnly)); m.close(); qputenv("BC_DICTADO", f.toUtf8());
        Dictation d; d.setLang("ca"); QString all; connect(&d, &Dictation::wrote, &d, [&](const QString &s) { all += s; }); d.begin(); QTRY_COMPARE(d.state(), ""); QCOMPARE(d.error(), "mic"); QCOMPARE(all.trimmed(), escribe); d.setLang("es"); qunsetenv("BC_DICTADO");
    }
    // De verdad, con libvosk, un modelo y una grabación: BC_VOSK, BC_MODELO y BC_DICTADO_AUDIO
    void deVerdad() {
        if (qEnvironmentVariableIsEmpty("BC_MODELO")) QSKIP("sin BC_MODELO"); QDir().mkpath(m_home.path() + "/d/bc/dictado"); QFile::link(qEnvironmentVariable("BC_MODELO"), m_home.path() + "/d/bc/dictado/es");
        Dictation d; QVERIFY(d.supported()); QVERIFY(Dictation::installed("es")); QString all; connect(&d, &Dictation::wrote, &d, [&](const QString &s) { all += s; }); QSignalSpy levels(&d, &Dictation::levelChanged), texts(&d, &Dictation::textChanged);
        QElapsedTimer t; t.start(); d.toggle(); QCOMPARE(d.state(), "abriendo"); QTRY_COMPARE_WITH_TIMEOUT(d.state(), "oyendo", 8000); qInfo() << "listo en" << t.elapsed() << "ms"; QTest::qWait(qEnvironmentVariableIntValue("BC_ESPERA") ? qEnvironmentVariableIntValue("BC_ESPERA") : 9000);
        t.restart(); d.toggle(); QTRY_COMPARE_WITH_TIMEOUT(d.state(), "", 5000); qInfo() << "acaba en" << t.elapsed() << "ms" << levels.size() << "niveles" << texts.size() << "textos"; qInfo().noquote() << all; QVERIFY(all.size() > 20); QVERIFY(levels.size() > 40); QCOMPARE(d.text(), "");
        QFile f(m_home.path() + "/escrito"); QTRY_VERIFY(f.exists() && f.size() == all.toUtf8().size()); QVERIFY(f.open(QIODevice::ReadOnly)); QCOMPARE(QString::fromUtf8(f.readAll()), all);
        d.toggle(); QTest::qWait(300); d.cancel(); QCOMPARE(d.state(), "");
    }
private:
    QTemporaryDir m_home;
};
QTEST_GUILESS_MAIN(TstDictado)
#include "tst_dictado.moc"
