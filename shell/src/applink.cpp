#include "applink.h"
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <QStandardPaths>

// Correo lleva su propia puerta: también sigue vivo sin ventana mientras se escribe un mensaje
static const QStringList kOne{"settings", "calendar", "contacts", "reminders", "notes", "photos", "music", "store", "monitor", "calculator", "clock", "passwords", "camera", "backup"};
static const QStringList kMany{"files", "preview"};

QString AppLink::dir() {
    const QString d = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    return d.isEmpty() ? QString() : d + "/bc-viendo";
}
void AppLink::show(const QString &app, const QString &what) {
    if (dir().isEmpty()) return;
    const QString f = dir() + '/' + app + '.' + QString::number(QCoreApplication::applicationPid());
    if (what.isEmpty()) { QFile::remove(f); return; }
    QDir().mkpath(dir());
    if (QFile o(f); o.open(QIODevice::WriteOnly)) o.write(what.toUtf8());
}
static bool alive(qint64 pid) {
    QFile c(QStringLiteral("/proc/%1/cmdline").arg(pid));
    return c.open(QIODevice::ReadOnly) && c.readAll().split('\0').value(0).endsWith("bc-shell");
}
qint64 AppLink::showing(const QString &app, const QString &what) {
    if (what.isEmpty() || dir().isEmpty()) return 0;
    for (const QFileInfo &fi : QDir(dir()).entryInfoList({app + ".*"}, QDir::Files)) {
        const qint64 pid = fi.suffix().toLongLong(); QFile f(fi.filePath());
        if (!alive(pid)) { QFile::remove(fi.filePath()); continue; }
        if (pid != QCoreApplication::applicationPid() && f.open(QIODevice::ReadOnly) && QString::fromUtf8(f.readAll()) == what) return pid;
    }
    return 0;
}
qint64 AppLink::reuse(const QString &app, const QString &open) {
    if (!kOne.contains(app) && !kMany.contains(app)) return 0;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return 0;
    qint64 pid = 0;
    if (kOne.contains(app)) {
        const QString name = "org.bcos.App." + app;
        const QDBusReply<uint> r = bus.interface()->servicePid(name);
        if (!r.isValid() || r.value() == QCoreApplication::applicationPid()) return 0;
        pid = r.value();
        if (!open.isEmpty()) { QDBusMessage m = QDBusMessage::createMethodCall(name, "/org/bcos/App", "org.bcos.App", "Open"); m << open; bus.asyncCall(m); }
    } else {
        // «mostrar:<archivo>» e «info:<archivo>»: la ventana que ya enseña su carpeta lo elige ella misma
        static const QRegularExpression ask("^(mostrar|info):");
        const bool item = app == "files" && open.contains(ask);
        QString what = item ? QFileInfo(open.section(':', 1).section('\n', 0, 0)).absolutePath() : open; what.remove(QRegularExpression("^(icons|list|columns|gallery):")).remove(QRegularExpression("^file://"));
        if (what.size() > 1 && what.endsWith('/')) what.chop(1);
        pid = showing(app, what);
        if (!pid) return 0;
        if (item) { QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.bcos.App.files.p%1").arg(pid), "/org/bcos/App", "org.bcos.App", "Open"); m << open; bus.asyncCall(m); }
    }
    QDBusMessage f = QDBusMessage::createMethodCall("org.bcos.Shell", "/org/bcos/Shell", "org.bcos.Shell", "Action");
    f << QStringLiteral("focus:bc-%1:%2").arg(app).arg(pid);
    // El proceso que solo venía a avisar acaba enseguida: la orden tiene que haber salido antes
    bus.call(f, QDBus::NoBlock); bus.interface()->isServiceRegistered("org.bcos.Shell");
    return pid;
}
