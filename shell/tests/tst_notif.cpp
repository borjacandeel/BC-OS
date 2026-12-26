#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QSignalSpy>
#include <QtTest>
#include "../src/notifications.h"

class TstNotif : public QObject {
    Q_OBJECT
private slots:
    void colaYNoMolestar() {
        NotificationQueue q;
        QVERIFY(!q.visible());
        q.push("app", "Hola", "cuerpo", "", 5000);
        QVERIFY(q.visible());
        QCOMPARE(q.title(), QString("Hola"));
        q.dismiss();
        QVERIFY(!q.visible());
        q.setDnd(true);
        q.push("app", "Silencio", "x", "", 5000);
        QVERIFY(!q.visible());
        QCOMPARE(q.history().size(), 2);
    }
    // La orden de un aviso no se pierde porque llegue otro después: sigue en el Centro de notificaciones
    void cadaAvisoConSuOrden() {
        NotificationQueue q;
        QSignalSpy ran(&q, &NotificationQueue::ran);
        q.push("BC OS", "Actualizaciones disponibles", "3", "", 5000, {"orden-que-no-existe", "--actualizar"});
        q.push("app", "Otro", "x", "", 5000);
        QVERIFY(q.activateAt(1));
        QCOMPARE(ran.size(), 1);
        QCOMPARE(ran.at(0).at(0).toStringList(), QStringList({"orden-que-no-existe", "--actualizar"}));
        QCOMPARE(q.history().size(), 1);        // atendido: sale de la lista
        q.push("BC OS", "Actualizaciones disponibles", "3", "", 5000, {"orden-que-no-existe"});
        QVERIFY(q.activate());
        QVERIFY(!q.visible());
        QCOMPARE(ran.size(), 2);
        QCOMPARE(q.history().size(), 1);
    }
    // Pulsar un aviso abre su app y lo quita (y con él, el globo rojo del Dock); los del sistema sin orden llevan al Centro
    void pulsarAbreSuApp() {
        NotificationQueue q;
        QSignalSpy opened(&q, &NotificationQueue::opened);
        q.push("BC OS", "BC OS está al día", "", "", 5000);
        QVERIFY(!q.activate());
        QCOMPARE(q.history().size(), 1);
        q.push("Tienda", "Operación completada", "", "", 5000);
        QVERIFY(q.activate());
        QCOMPARE(opened.size(), 1);
        QCOMPARE(opened.at(0).at(0).toMap().value("app").toString(), QString("Tienda"));
        QVERIFY(!q.visible());
        QCOMPARE(q.history().size(), 1);
    }
    // Dos con el mismo texto y la misma orden son dos: antes se quitaba el primero que coincidiera
    void quitaElSuyo() {
        NotificationQueue q;
        q.push("Recordatorios", "Uno", "", "", 5000, {"orden-que-no-existe"});
        q.push("Recordatorios", "Dos", "", "", 5000, {"orden-que-no-existe"});
        QVERIFY(q.activateAt(1));
        QCOMPARE(q.history().size(), 1);
        QCOMPARE(q.history().at(0).toMap().value("title").toString(), QString("Dos"));
        QVERIFY(q.visible());                   // el globo era el otro: se queda
    }
    // Con el puntero encima no se va
    void conElPunteroEspera() {
        NotificationQueue q;
        q.push("app", "Hola", "", "", 60);
        q.hold(true);
        QTest::qWait(150);
        QVERIFY(q.visible());
        q.hold(false);
        QVERIFY(q.visible());
        QTRY_VERIFY_WITH_TIMEOUT(!q.visible(), 4000);
    }
    // Una descarga que avanza manda siempre el mismo aviso: se actualiza en su sitio, y la app lo puede retirar
    void laAppLoActualizaYLoRetira() {
        NotificationQueue q;
        NotificationServer s(&q);
        QSignalSpy arrived(&q, &NotificationQueue::arrived), closed(&s, &NotificationServer::NotificationClosed), acted(&s, &NotificationServer::ActionInvoked);
        const uint id = s.Notify("Descargas", 0, "", "Bajando", "10 %", {}, {}, 5000);
        const uint otro = s.Notify("Chat", 0, "", "Hola", "", {"default", "Abrir", "responder", "Responder"}, {{"desktop-entry", "chat"}}, 5000);
        QCOMPARE(s.Notify("Descargas", id, "", "Bajando", "90 %", {}, {}, 5000), id);
        QCOMPARE(q.history().size(), 2);
        QCOMPARE(q.history().at(1).toMap().value("body").toString(), QString("90 %"));
        QCOMPARE(arrived.size(), 2);            // cuenta como dos avisos, no como tres
        s.CloseNotification(id);
        QCOMPARE(q.history().size(), 1);
        QVERIFY(!q.visible());
        QCOMPARE(closed.at(0).at(0).toUInt(), id);
        QCOMPARE(closed.at(0).at(1).toUInt(), 3u);
        QCOMPARE(q.history().at(0).toMap().value("buttons").toList().size(), 1);
        QVERIFY(q.activateAt(0, "responder"));
        QCOMPARE(acted.at(0).at(0).toUInt(), otro);
        QCOMPARE(acted.at(0).at(1).toString(), QString("responder"));
        s.Notify("Chat", 0, "", "Hola", "", {"default", ""}, {}, 5000);
        QVERIFY(q.activate());
        QCOMPARE(acted.at(1).at(1).toString(), QString("default"));
        QVERIFY(q.history().isEmpty());
        QVERIFY(s.GetCapabilities().contains("actions"));
    }
    void servicioDbus() {
        if (!QDBusConnection::sessionBus().isConnected()) QSKIP("sin bus de sesión");
        NotificationQueue q;
        NotificationServer s(&q);
        QVERIFY(s.start());
        QDBusInterface i("org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications");
        QVERIFY(i.isValid());
        QDBusReply<uint> r = i.call("Notify", "prueba", 0u, "", "Título", "Texto", QStringList(), QVariantMap(), 3000);
        QVERIFY(r.isValid());
        QCOMPARE(r.value(), 1u);
        QVERIFY(q.visible());
        QCOMPARE(q.body(), QString("Texto"));
        QDBusReply<QStringList> caps = i.call("GetCapabilities");
        QVERIFY(caps.value().contains("body"));
    }
};
QTEST_MAIN(TstNotif)
#include "tst_notif.moc"
