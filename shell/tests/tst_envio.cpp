#include "../src/nearbyshare.h"
#include <QDir>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QJsonDocument>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QTest>

// Envío cercano entre dos equipos simulados (dos servicios en 127.0.0.1), con TLS de verdad
class TstEnvio : public QObject {
    Q_OBJECT
    QTemporaryDir d;
    static QByteArray bytes(int n) { QByteArray b(n, 0); for (int i = 0; i < n; ++i) b[i] = char(i * 31 + i / 257); return b; }
    static void put(const QString &p, const QByteArray &b) { QDir().mkpath(QFileInfo(p).absolutePath()); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(b); }
    static QByteArray get(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<no está>"); }
    static QJsonObject card(const NearbyShare &n, const QString &print = {}) { return {{"alias", n.alias()}, {"fingerprint", print.isEmpty() ? n.fingerprint() : print}, {"port", n.port()}, {"protocol", "https"}, {"deviceType", "desktop"}}; }
private slots:
    void initTestCase() { if (QStandardPaths::findExecutable("openssl").isEmpty()) QSKIP("sin openssl"); QVERIFY(d.isValid()); }
    void nombres() {
        QCOMPARE(NearbyShare::safeName("../../etc/passwd"), QString("etc/passwd")); QCOMPARE(NearbyShare::safeName("/abs/.bashrc"), QString("abs/bashrc"));
        QCOMPARE(NearbyShare::safeName("..\\..\\x.txt"), QString("x.txt")); QCOMPARE(NearbyShare::safeName("..."), QString("archivo"));
        QVERIFY(NearbyShare::safeName(QString(400, 'a') + ".jpg").toUtf8().size() <= 200); QVERIFY(NearbyShare::safeName(QString(400, 'a') + ".jpg").endsWith(".jpg"));
    }
    void envioCompleto() {
        const QString in = d.filePath("entra"), src = d.filePath("sale"); QDir().mkpath(in);
        NearbyShare a(nullptr, d.filePath("ca"), d.filePath("na"), 53460), b(nullptr, d.filePath("cb"), in, 53470);
        b.setReceiving(true, "Equipo B"); a.startSearch(); QVERIFY(!a.fingerprint().isEmpty()); QVERIFY(a.fingerprint() != b.fingerprint());
        a.addDevice(card(b), QHostAddress("127.0.0.1")); QCOMPARE(a.devices().size(), 1);
        const QByteArray big = bytes(5 * 1024 * 1024 + 7), small = "hola ñ";
        put(src + "/Foto grande ñ.jpg", big); put(src + "/Carpeta/sub/nota.txt", small); put(src + "/Carpeta/vacio.txt", {}); put(in + "/Foto grande ñ.jpg", "ya estaba");
        QSignalSpy offer(&b, &NearbyShare::offerChanged), done(&b, &NearbyShare::received);
        a.send(b.fingerprint(), {src + "/Foto grande ñ.jpg", src + "/Carpeta"});
        QTRY_COMPARE_WITH_TIMEOUT(offer.size(), 1, 8000);
        QCOMPARE(b.offer()["count"].toInt(), 3); QCOMPARE(a.outgoing()["state"].toString(), QString("esperando"));
        QCOMPARE(QDir(in).entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size(), 1);      // nada en disco antes de aceptar
        b.answer(true);
        QTRY_COMPARE_WITH_TIMEOUT(done.size(), 1, 20000);
        QTRY_COMPARE_WITH_TIMEOUT(a.outgoing()["state"].toString(), QString("hecho"), 5000);
        QCOMPARE(get(in + "/Foto grande ñ 2.jpg"), big); QCOMPARE(get(in + "/Foto grande ñ.jpg"), QByteArray("ya estaba")); QCOMPARE(get(in + "/Carpeta/sub/nota.txt"), small); QVERIFY(QFileInfo::exists(in + "/Carpeta/vacio.txt"));
        QCOMPARE(b.incoming()["state"].toString(), QString("hecho"));
        // Rechazar
        a.clearSend(); a.send(b.fingerprint(), {src + "/Carpeta/sub/nota.txt"}); QTRY_VERIFY_WITH_TIMEOUT(!b.offer().isEmpty(), 8000); b.answer(false);
        QTRY_COMPARE_WITH_TIMEOUT(a.outgoing()["state"].toString(), QString("rechazado"), 5000);
        // Si no se recibe, se rechaza sin preguntar
        b.startSearch(); b.setReceiving(false, {}); a.clearSend(); a.send(b.fingerprint(), {src + "/Carpeta/sub/nota.txt"});
        QTRY_COMPARE_WITH_TIMEOUT(a.outgoing()["state"].toString(), QString("rechazado"), 8000); QVERIFY(b.offer().isEmpty());
    }
    void suplantacion() {      // el certificado no es el de la huella anunciada: no se manda nada
        NearbyShare a(nullptr, d.filePath("ca"), d.filePath("na"), 53460), b(nullptr, d.filePath("cb"), d.filePath("entra"), 53470);
        b.setReceiving(true, "B"); a.startSearch(); a.addDevice(card(b, QString(64, 'a')), QHostAddress("127.0.0.1"));
        put(d.filePath("x.txt"), "secreto"); a.send(QString(64, 'a'), {d.filePath("x.txt")});
        QTRY_COMPARE_WITH_TIMEOUT(a.outgoing()["state"].toString(), QString("error"), 8000); QVERIFY(b.offer().isEmpty());
    }
    void ataques() {           // subir sin permiso, con ficha falsa o más datos de los anunciados
        const QString in = d.filePath("entra2"); QDir().mkpath(in);
        NearbyShare b(nullptr, d.filePath("cb"), in, 53480); b.setReceiving(true, "B");
        QNetworkAccessManager net; const QString base = "https://127.0.0.1:53480/api/localsend/v2/";
        auto post = [&](const QString &p, const QByteArray &body) { QNetworkRequest r{QUrl(base + p)}; r.setHeader(QNetworkRequest::ContentTypeHeader, "application/json"); r.setAttribute(QNetworkRequest::Http2AllowedAttribute, false);
            auto *y = net.post(r, body); y->ignoreSslErrors(); return y; };
        auto code = [](QNetworkReply *r) { QSignalSpy s(r, &QNetworkReply::finished); if (!r->isFinished()) s.wait(8000); return r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(); };
        QCOMPARE(code(post("upload?sessionId=x&fileId=y&token=z", "datos")), 403);
        QCOMPARE(code(post("prepare-upload", "no es json")), 400); QCOMPARE(code(post("nada", "{}")), 404);
        auto *r = post("prepare-upload", R"({"info":{"alias":"X"},"files":{"f1":{"id":"f1","fileName":"../../fuera.txt","size":4,"fileType":"text/plain"}}})");
        QTRY_VERIFY_WITH_TIMEOUT(!b.offer().isEmpty(), 8000); b.answer(true); QCOMPARE(code(r), 200);
        const QJsonObject o = QJsonDocument::fromJson(r->readAll()).object(); const QString s = o["sessionId"].toString(), t = o["files"].toObject()["f1"].toString();
        QCOMPARE(code(post("upload?sessionId=" + s + "&fileId=f1&token=falsa", "abcd")), 403);
        QCOMPARE(code(post("upload?sessionId=" + s + "&fileId=f1&token=" + t, "demasiado largo")), 400); QVERIFY(QDir(in).entryList(QDir::Files | QDir::Hidden).isEmpty());
        QCOMPARE(code(post("upload?sessionId=" + s + "&fileId=f1&token=" + t, "abcd")), 200); QCOMPARE(get(in + "/fuera.txt"), QByteArray("abcd")); QVERIFY(!QFileInfo::exists(d.filePath("fuera.txt")));
        QCOMPARE(code(post("upload?sessionId=" + s + "&fileId=f1&token=" + t, "abcd")), 403);       // la sesión ya se cerró
    }
};
QTEST_GUILESS_MAIN(TstEnvio)
#include "tst_envio.moc"
