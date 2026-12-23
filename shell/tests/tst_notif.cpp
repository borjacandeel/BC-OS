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
        QVERIFY(!q.activate());                 // el globo visible no tiene orden
        QVERIFY(!q.activateAt(0));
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
