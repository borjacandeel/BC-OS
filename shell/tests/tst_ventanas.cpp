// Ventanas de las apps de BC, con las apps de verdad: cada orden llega a la suya, y pedir lo que ya está abierto la trae
#include "../src/applink.h"
#include "../src/shellcontrol.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QDir>
#include <QGuiApplication>
#include <QProcess>
#include <QTemporaryDir>
#include <QtTest>

class T : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir; QList<QProcess *> m_all; ShellControl m_panel; QStringList m_focus;
    QString at(const QString &n) const { return m_dir.filePath(n); }
    QProcess *run(const QString &app, const QString &open = {}) {
        auto *p = new QProcess(this); auto e = QProcessEnvironment::systemEnvironment(); e.insert("BC_UNICA", "1"); e.insert("HOME", at("casa")); p->setProcessEnvironment(e);
        QStringList a{"--app", app}; if (!open.isEmpty()) a << "--open" << open;
        p->start(qEnvironmentVariable("BC_SHELL"), a); m_all << p; return p;
    }
    static bool up(const QString &app, QProcess *p) { return QDBusConnection::sessionBus().interface()->isServiceRegistered(QString("org.bcos.App.%1.p%2").arg(app).arg(p->processId())); }
    QByteArray saved() const { QProcess g; g.start("grep", {"-rh", "hecho", at("casa")}); g.waitForFinished(); return g.readAllStandardOutput(); }
private slots:
    void initTestCase() {
        for (const char *d : {"casa", "uno", "dos", "tres"}) QDir().mkpath(at(d));
        QVERIFY(m_panel.start()); connect(&m_panel, &ShellControl::focusRequested, this, [this](const QString &a, int pid) { m_focus << a + ':' + QString::number(pid); });
    }
    void cleanupTestCase() { for (QProcess *p : std::as_const(m_all)) { p->kill(); p->waitForFinished(3000); } }
    // Con dos ventanas de Archivos, los menús actuaban sobre la primera aunque estuviera detrás la otra
    void cadaOrdenASuVentana() {
        QProcess *a = run("files", at("uno")); QTRY_VERIFY_WITH_TIMEOUT(AppLink::showing("files", at("uno")) == a->processId(), 30000);
        QProcess *b = run("files", at("dos")); QTRY_VERIFY_WITH_TIMEOUT(AppLink::showing("files", at("dos")) == b->processId(), 30000);
        QVERIFY(up("files", a) && up("files", b));
        const auto made = [this](const char *d) { return QDir(at(d)).entryList(QDir::Dirs | QDir::NoDotAndDotDot).size(); };
        m_panel.invokeApp("files", "newFolder", int(b->processId())); QTRY_COMPARE_WITH_TIMEOUT(made("dos"), 1, 5000); QCOMPARE(made("uno"), 0);
        // La que ya enseña esa carpeta se trae; otra carpeta, ventana nueva
        QProcess *c = run("files", at("dos") + '/'); QVERIFY(c->waitForFinished(20000)); QCOMPARE(c->exitCode(), 0);
        QTRY_COMPARE(m_focus, QStringList{"bc-files:" + QString::number(b->processId())}); m_focus.clear();
        QProcess *d = run("files", at("tres")); QTRY_VERIFY_WITH_TIMEOUT(AppLink::showing("files", at("tres")) == d->processId(), 30000); QVERIFY(m_focus.isEmpty());
        // Al cerrarla deja de contar enseguida, aunque aún se esté yendo
        m_panel.invokeApp("files", "close", int(b->processId())); QTRY_VERIFY_WITH_TIMEOUT(AppLink::showing("files", at("dos")) == 0, 5000); QVERIFY(b->waitForFinished(5000)); QVERIFY(!up("files", b));
    }
    // Ajustes, Calendario, Contactos…: una sola ventana, que atiende lo que se le pide
    void unaSolaVentana() {
        QProcess *a = run("reminders"); QTRY_VERIFY_WITH_TIMEOUT(up("reminders", a), 30000);
        QProcess *b = run("reminders", "hecho"); QVERIFY(b->waitForFinished(20000)); QCOMPARE(b->exitCode(), 0);
        QTRY_COMPARE(m_focus, QStringList{"bc-reminders:" + QString::number(a->processId())}); m_focus.clear();
        QTRY_VERIFY_WITH_TIMEOUT(saved().contains("hecho"), 8000);      // y ha ido a la vista pedida
        m_panel.invokeApp("reminders", "close", int(a->processId())); QVERIFY(a->waitForFinished(8000));
        QProcess *c = run("reminders"); QTRY_VERIFY_WITH_TIMEOUT(up("reminders", c), 30000); QVERIFY(m_focus.isEmpty());          // cerrada: se abre otra
    }
};
int main(int argc, char **argv) {
    qputenv("QT_QPA_PLATFORM", "offscreen"); QTemporaryDir run; qputenv("XDG_RUNTIME_DIR", run.path().toUtf8());
    QGuiApplication app(argc, argv); T t; return QTest::qExec(&t, argc, argv);
}
#include "tst_ventanas.moc"
