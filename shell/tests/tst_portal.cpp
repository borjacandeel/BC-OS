#include <QtTest>
#include <QJsonArray>
#include "../src/portal.h"
#include "../src/pick.h"
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusPendingReply>
#include <sys/xattr.h>

// Lo que manda una app con casillas y listas propias: a(ssa(ss)s), y lo que recibe: a(ss)
struct Par { QString id, texto; };
struct Extra { QString id, texto; QList<Par> lista; QString valor; };
Q_DECLARE_METATYPE(Par)
Q_DECLARE_METATYPE(Extra)
QDBusArgument &operator<<(QDBusArgument &a, const Par &p) { a.beginStructure(); a << p.id << p.texto; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Par &p) { a.beginStructure(); a >> p.id >> p.texto; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const Extra &e) { a.beginStructure(); a << e.id << e.texto << e.lista << e.valor; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, Extra &e) { a.beginStructure(); a >> e.id >> e.texto >> e.lista >> e.valor; a.endStructure(); return a; }

// Portal de archivos: opciones de xdg-desktop-portal → petición del panel Abrir/Guardar
class TstPortal : public QObject {
    Q_OBJECT
private slots:
    void guardarArchivoExistente() {
        const QJsonObject j = FileChooserPortal::requestJson(true, "Guardar", {
            {"accept_label", "_Guardar"}, {"current_file", QByteArray("/home/ana/Documentos/Carta.odt\0", 31)}});
        QCOMPARE(j["mode"].toString(), QString("save"));
        QCOMPARE(j["accept"].toString(), QString("Guardar"));            // sin el mnemónico de GTK
        QCOMPARE(j["folder"].toString(), QString("/home/ana/Documentos"));
        QCOMPARE(j["name"].toString(), QString("Carta.odt"));
        QCOMPARE(j["multiple"].toBool(), false);
    }
    void abrirVarios() {
        const QJsonObject j = FileChooserPortal::requestJson(false, "Abrir", {
            {"multiple", true}, {"directory", false}, {"current_folder", QByteArray("/tmp\0", 5)}});
        QCOMPARE(j["mode"].toString(), QString("open"));
        QCOMPARE(j["multiple"].toBool(), true);
        QCOMPARE(j["folder"].toString(), QString("/tmp"));
        QCOMPARE(j["filters"].toArray().size(), 0);
        QCOMPARE(j["current"].toInt(), 0);
    }
    void respuesta() {
        QCOMPARE(FileChooserPortal::answer(true, 0, true), 0u);         // elegido
        QCOMPARE(FileChooserPortal::answer(true, 0, false), 1u);        // cerrado sin elegir
        QCOMPARE(FileChooserPortal::answer(true, 1, false), 1u);        // Cancelar
        QCOMPARE(FileChooserPortal::answer(true, 5, false), 2u);        // no pudo salir: que la app saque el suyo
        QCOMPARE(FileChooserPortal::answer(false, 0, false), 2u);
    }
    void programaTrasActualizar() {
        QCOMPARE(Pick::program("/usr/bin/bc-shell (deleted)"), QString("/usr/bin/bc-shell"));
        QCOMPARE(Pick::program("/usr/bin/bc-shell"), QString("/usr/bin/bc-shell"));
    }
    // De punta a punta por un D-Bus propio, con un panel de mentira: guardar con etiquetas, cancelar, que la app se cierre
    // con el panel abierto y que el panel no exista. La app siempre recibe respuesta
    void porDBus() {
        const QString daemon = QStandardPaths::findExecutable("dbus-daemon");
        if (daemon.isEmpty()) QSKIP("sin dbus-daemon");
        QTemporaryDir d; QProcess bus;
        bus.start(daemon, {"--session", "--nofork", "--print-address=1"});
        QVERIFY(bus.waitForReadyRead(5000));
        const QString at = QString::fromUtf8(bus.readLine()).trimmed(); qputenv("DBUS_SESSION_BUS_ADDRESS", at.toUtf8());
        const auto panel = [&](const QByteArray &body) {
            QFile f(d.filePath("panel")); QVERIFY(f.open(QIODevice::WriteOnly | QIODevice::Truncate)); f.write("#!/bin/sh\n" + body); f.close();
            f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); qputenv("BC_SHELL_BIN", f.fileName().toUtf8());
        };
        FileChooserPortal portal;
        QVERIFY(QDBusConnection::sessionBus().registerObject("/org/freedesktop/portal/desktop", &portal, QDBusConnection::ExportAllSlots));
        QVERIFY(QDBusConnection::sessionBus().registerService("org.freedesktop.impl.portal.desktop.bc"));
        QDBusConnection app = QDBusConnection::connectToBus(at, "app");
        const auto call = [&](const QString &path, const QString &iface, const QString &method, const QVariantList &args) {
            QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.impl.portal.desktop.bc", path, iface, method); m.setArguments(args); return app.asyncCall(m);
        };
        const auto save = [&](const QString &h, const QVariantMap &o = {}) {
            return call("/org/freedesktop/portal/desktop", "org.freedesktop.impl.portal.FileChooser", "SaveFile", {QVariant::fromValue(QDBusObjectPath(h)), "app", "", "Guardar", o});
        };
        const QString out = d.filePath("carta.txt");
        panel("echo 'file://" + out.toUtf8() + "'; echo tags:rojo,azul");
        QDBusPendingReply<uint, QVariantMap> r = save("/pedido/a");
        QTRY_VERIFY(r.isFinished());
        QVERIFY2(!r.isError(), qPrintable(r.error().message()));
        QCOMPARE(r.argumentAt<0>(), 0u);
        QCOMPARE(r.argumentAt<1>().value("uris").toStringList(), QStringList{"file://" + out});
        QFile f(out); QVERIFY(f.open(QIODevice::WriteOnly)); f.write("hola"); f.close();      // la app escribe después
        const auto tags = [&] { char b[64] = {}; const ssize_t n = getxattr(out.toUtf8().constData(), "user.xdg.tags", b, sizeof b); return n > 0 ? QByteArray(b, n) : errno == ENOTSUP ? QByteArray("rojo,azul") : QByteArray(); };
        QTRY_COMPARE_WITH_TIMEOUT(tags(), QByteArray("rojo,azul"), 5000);
        // Las opciones de la app llegan al panel y lo elegido vuelve a la app
        qDBusRegisterMetaType<Par>(); qDBusRegisterMetaType<QList<Par>>(); qDBusRegisterMetaType<Extra>(); qDBusRegisterMetaType<QList<Extra>>();
        panel("printf '%s' \"$4\" > " + d.filePath("pedido").toUtf8() + "; echo 'file://" + out.toUtf8() + "'; printf 'choice:clave\\ttrue\\nchoice:cod\\t1\\n'");
        r = save("/pedido/o", {{"choices", QVariant::fromValue(QList<Extra>{{"clave", "Guardar con contraseña", {}, "false"}, {"cod", "Codificación", {{"0", "UTF-8"}, {"1", "UTF-16"}}, ""}})}});
        QTRY_VERIFY(r.isFinished()); QCOMPARE(r.argumentAt<0>(), 0u);
        const auto back = qdbus_cast<QList<Par>>(r.argumentAt<1>().value("choices"));
        QCOMPARE(back.size(), 2); QCOMPARE(back[0].id + "=" + back[0].texto, QString("clave=true")); QCOMPARE(back[1].id + "=" + back[1].texto, QString("cod=1"));
        QFile asked(d.filePath("pedido")); QVERIFY(asked.open(QIODevice::ReadOnly));
        const QJsonArray ch = QJsonDocument::fromJson(asked.readAll()).object()["choices"].toArray();
        QCOMPARE(ch.size(), 2); QCOMPARE(ch[0].toObject()["label"].toString(), QString("Guardar con contraseña")); QCOMPARE(ch[0].toObject()["value"].toString(), QString("false"));
        QCOMPARE(ch[1].toObject()["options"].toArray().size(), 2); QCOMPARE(ch[1].toObject()["value"].toString(), QString("0"));      // sin valor: la primera
        panel("exit 1");
        r = save("/pedido/b"); QTRY_VERIFY(r.isFinished()); QCOMPARE(r.argumentAt<0>(), 1u);
        panel("exec sleep 60");
        r = save("/pedido/c"); QTest::qWait(400); QVERIFY(!r.isFinished());
        call("/pedido/c", "org.freedesktop.impl.portal.Request", "Close", {});
        QTRY_VERIFY(r.isFinished()); QCOMPARE(r.argumentAt<0>(), 2u);
        qputenv("BC_SHELL_BIN", "/no/existe");
        r = save("/pedido/d"); QTRY_VERIFY(r.isFinished()); QCOMPARE(r.argumentAt<0>(), 2u);
        bus.kill(); bus.waitForFinished();
    }
};
QTEST_GUILESS_MAIN(TstPortal)
#include "tst_portal.moc"
