// bc-cuentas: sincroniza el calendario y los recordatorios con iCloud, Google, Nextcloud y otros servidores CalDAV.
// Lo lanzan las apps al cambiar algo y un temporizador cada quince minutos; termina en cuanto acaba.
//   bc-cuentas sincroniza [cuenta]     bc-cuentas baja <cuenta>
//   bc-cuentas alta | clave <cuenta>   (los datos, en JSON por la entrada: la contraseña nunca va en la orden)
//   bc-cuentas correo [una-vez]        (ver mailmain.cpp)     bc-cuentas correo-si <cuenta> [dirección]
//   bc-cuentas nextcloud <servidor> | google   (inicio de sesión en el navegador)
#include "calsync.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <cstdio>

static void say(const QVariantMap &m) { fputs(QJsonDocument(QJsonObject::fromVariantMap(m)).toJson(QJsonDocument::Compact).constData(), stdout); fputc('\n', stdout); fflush(stdout); }
int mailMain(bool once); QVariantMap mailAdd(QVariantMap a, const QString &key); QVariantMap mailTurn(const QString &id, const QString &address, QString key); QVariantMap mailKey(const QVariantMap &a, const QString &key);
int main(int argc, char **argv) {
    QCoreApplication app(argc, argv); const QStringList a = app.arguments(); const QString what = a.value(1);
    QDir().mkpath(JsonStore::dir()); const QString again = JsonStore::dir() + "/.sincroniza-otra-vez";
    QLockFile lock(JsonStore::dir() + "/.sincroniza.lock"); lock.setStaleLockTime(0);
    if (what == "correo") return mailMain(a.value(2) == "una-vez");
    if (what == "sincroniza") {
        // Ya hay una en marcha: que dé otra vuelta al acabar
        if (!lock.tryLock(0)) { QFile f(again); f.open(QIODevice::WriteOnly); return 0; }
        bool ok; int turns = 0; do { QFile::remove(again); CalSync s; ok = s.all(a.value(2)); } while (QFile::exists(again) && ++turns < 5);
        return ok ? 0 : 1;
    }
    QVariantMap in; if (what == "alta" || what == "clave") { QFile f; if (!f.open(0, QIODevice::ReadOnly)) return 2; in = QJsonDocument::fromJson(f.readAll()).object().toVariantMap(); }
    const auto open = [](const QString &url) { say({{"open", url}}); };
    CalSync s;
    if (what == "google" || what == "nextcloud") {
        QVariantMap r = what == "google" ? s.googleLogin(open) : s.nextcloudLogin(a.value(2), open);
        if (r.value("ok").toBool()) { QVariantMap acc{{"type", what}, {"server", r.value("server")}, {"user", r.value("user")}}; if (r.value("oauth").toBool()) acc["oauth"] = true; lock.lock(); r = s.addAccount(acc, r.value("secret").toString()); if (r.value("ok").toBool()) { say(r); s.all(r.value("id").toString()); r = {{"synced", true}}; } }
        say(r); return r.contains("error") ? 1 : 0;
    }
    if (what == "alta") {
        lock.lock(); const QString key = in.take("password").toString(); if (in.value("type") == "correo") { const QVariantMap r = mailAdd(in, key); say(r); return r.value("ok").toBool() ? 0 : 1; }
        const bool mail = in.take("mail").toBool(); const QVariantMap r = s.addAccount(in, key); if (r.value("ok").toBool() && mail) { say({{"step", "correo"}}); QVariantMap m = mailTurn(r.value("id").toString(), {}, key); QVariantMap o = r; o["mail"] = m.value("ok"); o["mailError"] = m.value("error"); say(o); } else say(r);
        if (!r.value("ok").toBool()) return 1;
        s.all(r.value("id").toString()); say({{"synced", true}}); return 0;
    }
    if (what == "correo-si") { const QVariantMap r = mailTurn(a.value(2), a.value(3), {}); say(r); return r.value("ok").toBool() ? 0 : 1; }
    if (what == "clave") { JsonStore acc(JsonStore::dir() + "/cuentas.json"); for (const QVariant &v : acc.list()) if (v.toMap().value("id") == a.value(2) && v.toMap().value("type") == "correo") { const QVariantMap r = mailKey(v.toMap(), in.value("password").toString()); say(r); return r.value("ok").toBool() ? 0 : 1; } }
    if (what == "clave") { lock.lock(); const QString e = s.changeSecret(a.value(2), in.value("password").toString()); say({{"ok", e.isEmpty()}, {"error", e}}); if (!e.isEmpty()) return 1; s.all(a.value(2)); say({{"synced", true}}); return 0; }
    if (what == "baja") { lock.lock(); const bool ok = s.removeAccount(a.value(2)); say({{"ok", ok}}); return ok ? 0 : 1; }
    if (what == "tiene-google") { say({{"ok", !CalSync::googleClient().isEmpty()}}); return 0; }
    fputs("Uso: bc-cuentas sincroniza [cuenta] | alta | clave <cuenta> | baja <cuenta> | nextcloud <servidor> | google\n", stderr); return 2;
}
