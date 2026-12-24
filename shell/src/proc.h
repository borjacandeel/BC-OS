#pragma once
#include <QCoreApplication>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QStandardPaths>
#include <QThreadPool>
#include <functional>

// Un programa en segundo plano, en un hilo aparte: lanzarlo duplica el proceso entero y en el hilo de la interfaz costaba
// fotogramas. done(código, salida, errores) llega al hilo de «owner» y solo si sigue vivo; código −1: no se pudo ejecutar.
namespace Proc {
using Done = std::function<void(int, const QString &, const QString &)>;
inline void run(QObject *owner, const QString &prog, const QStringList &args, Done done, int timeoutMs = 20000, const QByteArray &input = {}, bool english = true) {
    const QString exe = prog.startsWith('/') ? prog : QStandardPaths::findExecutable(prog, {}).isEmpty() ? QStandardPaths::findExecutable(prog, {"/usr/sbin", "/usr/bin"}) : QStandardPaths::findExecutable(prog);
    QPointer<QObject> self(owner);
    if (exe.isEmpty()) { QMetaObject::invokeMethod(QCoreApplication::instance(), [self, done] { if (self) done(-1, {}, {}); }, Qt::QueuedConnection); return; }
    static QThreadPool *pool = [] { auto *tp = new QThreadPool(QCoreApplication::instance()); tp->setMaxThreadCount(4); return tp; }();
    pool->start([self, exe, args, done, timeoutMs, input, english] {
        QProcess p;
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        if (english) env.insert("LC_ALL", "C.UTF-8");      // salida fija, sin depender del idioma
        p.setProcessEnvironment(env);
        p.start(exe, args);
        int code = -1; QString out, err;
        if (p.waitForStarted(3000)) {
            if (!input.isEmpty()) p.write(input);
            p.closeWriteChannel();
            if (p.waitForFinished(timeoutMs)) code = p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1;
            else { p.kill(); p.waitForFinished(1000); }
            out = QString::fromUtf8(p.readAllStandardOutput()); err = QString::fromUtf8(p.readAllStandardError());
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, done, code, out, err] { if (self) done(code, out, err); }, Qt::QueuedConnection);
    });
}
}
