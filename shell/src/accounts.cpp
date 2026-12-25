#include "accounts.h"
#include <QDateTime>
#include <QDesktopServices>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QUrl>

static int rowOf(const QVariantList &l, const QString &id) { for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("id").toString() == id) return i; return -1; }
Accounts::Accounts(QObject *parent) : QObject(parent) {}
Accounts::~Accounts() { if (m_job) { m_job->disconnect(this); m_job->kill(); m_job->waitForFinished(500); } if (m_sync) { m_sync->disconnect(this); m_sync->waitForFinished(100); } }
void Accounts::ready() {
    if (m_acc) return;
    m_acc = new JsonStore(JsonStore::dir() + "/cuentas.json", this); m_state = new JsonStore(JsonStore::dir() + "/cuentas-estado.json", this);
    connect(m_acc, &JsonStore::changed, this, &Accounts::changed); connect(m_state, &JsonStore::changed, this, [this] { emit changed(); check(); });
    m_acc->watch(); m_state->watch();
}
QVariantList Accounts::list() {
    ready(); QVariantList o;
    for (const QVariant &v : m_acc->list()) { QVariantMap m = v.toMap(); const int i = rowOf(m_state->list(), m.value("id").toString()); const QVariantMap s = i < 0 ? QVariantMap() : m_state->list()[i].toMap(); m["error"] = s.value("error").toString(); m["last"] = s.value("last").toString(); o << m; }
    return o;
}
QVariantMap Accounts::get(const QString &id) { const QVariantList l = list(); const int i = rowOf(l, id); return i < 0 ? QVariantMap() : l[i].toMap(); }
bool Accounts::google() {
    for (const QString &f : {qEnvironmentVariable("BC_GOOGLE"), QStringLiteral("/etc/bc/google.json"), QStringLiteral("/usr/share/bc/google.json")}) if (!f.isEmpty() && QFile::exists(f)) return true;
    return false;
}
void Accounts::run(const QStringList &args, const QByteArray &input) {
    if (m_job) return;
    m_job = new QProcess(this); m_told = false; m_job->setProcessChannelMode(QProcess::ForwardedErrorChannel); emit busyChanged();
    connect(m_job, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_job && m_job->canReadLine()) {
            const QVariantMap o = QJsonDocument::fromJson(m_job->readLine()).object().toVariantMap();
            if (o.contains("open")) { const QUrl u(o.value("open").toString()); emit opened(u.toString()); QDesktopServices::openUrl(u); }
            else if (o.contains("ok") && !m_told) { m_told = true; m_found = {{"imap", o.value("imap")}, {"smtp", o.value("smtp")}, {"where", o.value("where")}, {"cert", o.value("cert")}, {"said", o.value("said")}, {"mailError", o.value("mailError")}}; emit foundChanged(); m_acc->reload(); emit done(o.value("ok").toBool(), o.value("id").toString(), o.value("error").toString());
                if (o.value("ok").toBool() && o.contains("id")) QProcess::startDetached("systemctl", {"--user", "start", "bc-cuentas.timer"}); }      // la primera cuenta: que empiece ya a sincronizar sola
        }
    });
    const auto end = [this] { if (!m_job) return; QProcess *p = m_job; m_job = nullptr; p->deleteLater(); if (!m_told) { m_told = true; emit done(false, {}, "programa"); } emit busyChanged(); m_acc->reload(); m_state->reload(); emit changed(); };
    connect(m_job, &QProcess::finished, this, end); connect(m_job, &QProcess::errorOccurred, this, [end](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) end(); });
    ready(); m_job->start(SyncKick::helper(), args); m_job->write(input); m_job->closeWriteChannel();
}
void Accounts::add(const QVariantMap &a, const QString &p) { QVariantMap m = a; m["password"] = p; run({"alta"}, QJsonDocument(QJsonObject::fromVariantMap(m)).toJson(QJsonDocument::Compact)); }
void Accounts::browse(const QString &type, const QString &server) { run(type == "google" ? QStringList{"google"} : QStringList{"nextcloud", server}, {}); }
void Accounts::password(const QString &id, const QString &p) { run({"clave", id}, QJsonDocument(QJsonObject{{"password", p}}).toJson(QJsonDocument::Compact)); }
void Accounts::set(const QString &id, const QVariantMap &c) {
    ready(); bool sync = false;
    if (m_acc->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; QVariantMap m = l[i].toMap(); for (const char *k : {"name", "calendars", "reminders", "contacts", "mail", "address", "sender"}) if (c.contains(k)) { sync |= QStringList{"calendars", "reminders", "contacts"}.contains(QLatin1String(k)); m[k] = c.value(k); } l[i] = m; return true; })) { emit changed(); if (sync) this->sync(); }
}
void Accounts::mailOn(const QString &id, const QString &address) { run({"correo-si", id, address}, {}); }
void Accounts::remove(const QString &id) { run({"baja", id}, {}); }
void Accounts::cancel() { if (!m_job) return; m_told = true; m_job->kill(); }
void Accounts::sync() {
    ready(); if (m_sync || m_acc->list().isEmpty() || !QFile::exists(SyncKick::helper())) return;
    m_sync = new QProcess(this); emit busyChanged();
    const auto end = [this] { if (!m_sync) return; m_sync->deleteLater(); m_sync = nullptr; emit busyChanged(); };
    connect(m_sync, &QProcess::finished, this, end); connect(m_sync, &QProcess::errorOccurred, this, [end](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) end(); });
    m_sync->start(SyncKick::helper(), {"sincroniza"}); m_sync->closeWriteChannel();
}
void Accounts::refresh() {
    ready(); QDateTime last;
    for (const QVariant &v : m_state->list()) { const QDateTime t = QDateTime::fromString(v.toMap().value("tried").toString(), Qt::ISODate); if (!last.isValid() || t < last) last = t; }
    if (!last.isValid() || last.secsTo(QDateTime::currentDateTimeUtc()) > 120) sync();
}
void Accounts::check() {
    if (!m_warn) return;
    for (const QVariant &v : list()) { const QVariantMap m = v.toMap(); const QString id = m.value("id").toString(); if (m.value("error") != "clave") { m_warned.removeAll(id); continue; } if (m_warned.contains(id)) continue; m_warned << id; emit signInNeeded(id, m.value("name").toString()); }
}
void Accounts::watchErrors() { ready(); m_warn = true; check(); }
QString Accounts::typeName(const QString &t) { return t == "icloud" ? QStringLiteral("iCloud") : t == "google" ? QStringLiteral("Google") : t == "nextcloud" ? QStringLiteral("Nextcloud") : t == "ics" ? tr("Calendario por suscripción") : t == "correo" ? tr("Otra cuenta de correo") : tr("Otra cuenta CalDAV"); }
QString Accounts::errorText(const QString &e) {
    if (e.isEmpty()) return {};
    if (e == "clave") return tr("El usuario o la contraseña no son correctos.");
    if (e == "sin-conexion") return tr("No hay conexión con el servidor.");
    if (e == "no-existe") return tr("No encuentro ese servidor. Revisa la dirección.");
    if (e == "sin-servidor") return tr("Escribe la dirección del servidor.");
    if (e == "certificado") return tr("El certificado del servidor no es válido: la conexión no sería segura.");
    if (e == "sin-cifrar") return tr("Ese servidor no cifra la conexión. Usa una dirección que empiece por https://.");
    if (e == "sin-calendarios") return tr("En esa dirección no hay calendarios.");
    if (e == "permiso") return tr("El servidor no te deja hacer eso.");
    if (e == "sin-crear") return tr("El servidor no deja crear calendarios: el nuevo se queda en este equipo.");
    if (e == "sin-llavero") return tr("No se puede abrir el llavero, donde se guarda la contraseña. Actualiza el sistema con «sudo bc-actualizar» y vuelve a iniciar sesión.");
    if (e == "llavero-cerrado") return tr("Hay que abrir el llavero para usar la contraseña de esta cuenta.");
    if (e == "repetida") return tr("Esa cuenta ya está añadida.");
    if (e == "no-es-calendario") return tr("Esa dirección no es de un calendario.");
    if (e == "no-es-nextcloud") return tr("En esa dirección no hay un Nextcloud.");
    if (e == "caducado" || e == "cancelado") return tr("No se ha terminado de iniciar sesión en el navegador.");
    if (e == "direccion") return tr("Escribe tu dirección de correo entera.");
    if (e == "sin-servidores") return tr("No encuentro los servidores de correo de esa dirección. Escríbelos aquí: suelen estar en la ayuda de tu proveedor.");
    if (e == "microsoft") return tr("Outlook y Hotmail ya no dejan entrar con contraseña desde otras apps de correo. De momento solo se pueden usar en la web.");
    if (e == "clave-app") return tr("Para el correo hace falta una contraseña de aplicación. Elimina la cuenta y vuelve a añadirla con una.");
    if (e == "sin-imap" || e == "sin-correo") return tr("Esa cuenta no tiene el correo por IMAP activado.");
    if (e == "sin-smtp") return tr("El servidor de salida no deja enviar con esta cuenta.");
    if (e == "programa") return tr("Falta el programa que sincroniza las cuentas. Actualiza el sistema con «sudo bc-actualizar».");
    if (e.startsWith("servidor")) return tr("El servidor ha fallado (%1). Se volverá a intentar.").arg(e.section(' ', 1));
    return tr("No se ha podido completar.");
}
