// «bc-cuentas correo»: el correo, en su propio programa. Mientras la app está abierta, recibe órdenes por la entrada y cuenta
// lo que pasa por la salida (una línea de JSON cada vez); al cerrarla, termina de enviar y se va. «correo una-vez» lo hace el
// temporizador cada quince minutos.
#include "calsync.h"
#include "mailsync.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QSaveFile>
#include <QSocketNotifier>
#include <QTimer>
#include <csignal>
#include <cstdio>
#include <fcntl.h>
#include <unistd.h>

namespace {
class MailMain : public QObject {
public:
    MailMain(bool once) : m_once(once), m_accounts(JsonStore::dir() + "/cuentas.json"), m_lock(MailStore::dir() + "/.bloqueo") { m_lock.setStaleLockTime(0); m_write.setSingleShot(true); m_write.setInterval(300); connect(&m_write, &QTimer::timeout, this, [this] { writeState(); }); }
    int start() {
        QDir().mkpath(MailStore::dir()); if (!m_lock.tryLock(m_once ? 0 : 60000)) return 0; m_store = std::make_unique<MailStore>(); if (!m_store->db.ok()) { tell({{"e", "state"}, {"error", "programa"}}); return 1; }
        load(); if (m_once) { if (m_workers.isEmpty()) { writeState(); return 0; } return QCoreApplication::exec(); }
        connect(&m_accounts, &JsonStore::changed, this, [this] { load(); }); m_accounts.watch();
        fcntl(0, F_SETFL, fcntl(0, F_GETFL) | O_NONBLOCK); auto *n = new QSocketNotifier(0, QSocketNotifier::Read, this); connect(n, &QSocketNotifier::activated, this, [this, n] { char b[8192]; ssize_t r; while ((r = ::read(0, b, sizeof b)) > 0) m_in.append(b, r); qsizetype e; while ((e = m_in.indexOf('\n')) >= 0) { const QVariantMap c = QJsonDocument::fromJson(m_in.left(e)).object().toVariantMap(); m_in.remove(0, e + 1); command(c); } if (r == 0) { n->setEnabled(false); quit(); } });
        return QCoreApplication::exec();
    }
private:
    bool m_once; JsonStore m_accounts; QLockFile m_lock; std::unique_ptr<MailStore> m_store; QHash<QString, MailWorker *> m_workers; MailSender *m_sender = nullptr; QByteArray m_in; QTimer m_write; QVariantList m_new; QHash<QString, QVariantMap> m_known; QMutex m_out;
    MailTell teller() { return [this](const QVariantMap &m) { QMetaObject::invokeMethod(this, [this, m] { tell(m); }, Qt::QueuedConnection); }; }
    void tell(const QVariantMap &m) {
        const QString e = m.value("e").toString(); if (!m_once) { fputs(QJsonDocument(QJsonObject::fromVariantMap(m)).toJson(QJsonDocument::Compact).constData(), stdout); fputc('\n', stdout); fflush(stdout); }
        if (e == "new") { QList<qint64> ids; for (const QVariant &v : m.value("ids").toList()) ids << v.toLongLong(); for (const MailItem &i : m_store->items(ids)) if (!(i.flags & MailStore::Seen)) m_new << QVariantMap{{"id", i.id}, {"a", i.account}, {"who", i.who}, {"mail", i.mail}, {"subject", i.subject}, {"text", i.snippet}, {"t", i.date}}; while (m_new.size() > 20) m_new.removeFirst(); }
        if (e == "new" || e == "changed" || e == "state") m_write.start(); if (e == "sent" && m.value("ok").toBool()) if (auto *w = m_workers.value(m.value("a").toString())) w->ask({{"c", "ops"}});
    }
    // Lo que miran el Dock y los avisos sin abrir la base: cuántos hay sin leer y los últimos que han llegado
    void writeState() {
        const qint64 n = m_store->db.number("SELECT coalesce(sum(unseen),0) FROM box WHERE use='inbox'"); QJsonObject o{{"unread", double(n)}, {"new", QJsonArray::fromVariantList(m_new)}}; const QByteArray d = QJsonDocument(o).toJson(QJsonDocument::Compact); const QString p = MailStore::dir() + "/estado.json"; QFile f(p); if (f.open(QIODevice::ReadOnly) && f.readAll() == d) return; f.close();
        QSaveFile s(p); if (s.open(QIODevice::WriteOnly)) { s.setPermissions(QFile::ReadOwner | QFile::WriteOwner); s.write(d); s.commit(); }
    }
    void load() {
        QStringList keep; QList<MailAccount> l; QHash<QString, QString> secrets; for (const QVariant &v : m_accounts.list()) {
            const QVariantMap c = v.toMap(); const MailAccount a = MailAccount::from(c); if (!a.valid()) continue; QVariantMap what = c; for (const char *k : {"name", "calendars", "reminders", "contacts", "color", "signature", "signatures"}) what.remove(k); keep << a.id; QString e; const bool same = m_known.value(a.id) == what && m_workers.contains(a.id); const QString s = CalSync::secret(a.id, &e); l << a; secrets[a.id] = s;
            if (same && s == m_secrets.value(a.id)) continue; m_known[a.id] = what; delete m_workers.take(a.id); if (s.isEmpty()) { tell({{"e", "state"}, {"a", a.id}, {"error", e.isEmpty() ? QStringLiteral("clave") : e}}); continue; }
            auto *w = new MailWorker(a, s, teller(), m_once, this); m_workers[a.id] = w; connect(w, &QThread::finished, this, [this] { if (!m_once) return; for (auto *x : std::as_const(m_workers)) if (!x->isFinished()) return; quit(); }); w->start();
        }
        m_secrets = secrets; for (const QString &id : m_workers.keys()) if (!keep.contains(id)) delete m_workers.take(id);
        bool gone = false; QStringList had; m_store->db.each("SELECT DISTINCT account FROM box", {}, [&](const Db::Row &r) { had << r.s(0); }); for (const QString &a : std::as_const(had)) if (!keep.contains(a)) { m_store->forget(a); gone = true; } if (gone) tell({{"e", "changed"}});       // sin la cuenta, su correo no se queda en el equipo
        if (!m_sender) { m_sender = new MailSender(l, secrets, teller(), this); m_sender->start(); } else m_sender->setAccounts(l, secrets);
    }
    QHash<QString, QString> m_secrets;
    void command(const QVariantMap &c) {
        const QString k = c.value("c").toString(); if (k == "send") { m_sender->poke(); return; } if (k == "seen") { m_new.clear(); m_write.start(); return; }
        QString a = c.value("a").toString(); if (a.isEmpty()) { if (k == "body" || k == "file") a = m_store->item(c.value("id").toLongLong()).account; else if (k == "box" || k == "more") a = m_store->box(c.value("id").toLongLong()).account; }
        if (!a.isEmpty()) { if (auto *w = m_workers.value(a)) w->ask(c); else if (k == "body" || k == "file") tell({{"e", k}, {"id", c.value("id")}, {"s", c.value("s")}, {"ok", false}, {"error", "red"}}); } else for (auto *w : std::as_const(m_workers)) w->ask(c);
    }
    void quit() { if (m_sender) { m_sender->finish(); m_sender->wait(); } QCoreApplication::processEvents(); for (auto *w : std::as_const(m_workers)) w->stop(); qDeleteAll(m_workers); m_workers.clear(); QCoreApplication::processEvents(); writeState(); m_lock.unlock(); QCoreApplication::exit(0); }
};
}
// ---- Alta de cuentas ----------------------------------------------------------------------------------------------------------------------------
static QString mailLabel(const QVariantMap &a) { return "BC OS: " + a.value("name").toString() + " (" + a.value("user").toString() + ")"; }
// Una cuenta solo de correo: se buscan los servidores por la dirección, se prueba a entrar y a enviar, y se guarda
QVariantMap mailAdd(QVariantMap a, const QString &key) {
    const QString address = a.value("address").toString().trimmed(); a["user"] = a.value("user").toString().trimmed().isEmpty() ? address : a.value("user").toString().trimmed(); a["address"] = address; a["mail"] = true; a["type"] = "correo"; JsonStore acc(JsonStore::dir() + "/cuentas.json");
    for (const QVariant &v : acc.list()) { const QVariantMap o = v.toMap(); if (o.value("mail").toBool() && (o.value("address").toString().isEmpty() ? o.value("user") : o.value("address")).toString().compare(address, Qt::CaseInsensitive) == 0) return {{"ok", false}, {"error", "repetida"}}; }
    const bool manual = a.contains("imap"); if (!manual) { const QVariantMap f = MailSetup::find(address); if (f.contains("error")) return {{"ok", false}, {"error", f.value("error")}, {"where", "buscar"}}; a["imap"] = f.value("in"); a["smtp"] = f.value("out"); }
    const QVariantMap r = MailSetup::test(MailAccount::from(a), key); if (!r.value("ok").toBool()) { QVariantMap o = r; o["ok"] = false; o["imap"] = a.value("imap"); o["smtp"] = a.value("smtp"); return o; }
    a["id"] = JsonStore::newId(); a["calendars"] = a["reminders"] = a["contacts"] = false; if (a.value("name").toString().isEmpty()) { const QString d = address.section('@', 1), n = d.section('.', 0, 0); static const QHash<QString, QString> known{{"gmail", "Gmail"}, {"yahoo", "Yahoo"}, {"icloud", "iCloud"}, {"me", "iCloud"}, {"gmx", "GMX"}, {"aol", "AOL"}, {"zoho", "Zoho"}, {"fastmail", "Fastmail"}, {"proton", "Proton"}, {"ionos", "IONOS"}}; a["name"] = known.value(n, d); } a["person"] = a.value("sender"); a.remove("password");
    QString e; if (!CalSync::saveSecret(a.value("id").toString(), mailLabel(a), key, &e)) return {{"ok", false}, {"error", e.isEmpty() ? QStringLiteral("sin-llavero") : e}}; if (!acc.edit([&](QVariantList &l) { l << a; return true; })) return {{"ok", false}, {"error", "disco"}};
    return {{"ok", true}, {"id", a.value("id")}, {"name", a.value("name")}};
}
// iCloud, Google…: ¿la contraseña que ya se ha puesto vale también para el correo? (→ activa el correo de esa cuenta)
QVariantMap mailTurn(const QString &id, const QString &address, QString key) {
    JsonStore acc(JsonStore::dir() + "/cuentas.json"); QVariantMap a; for (const QVariant &v : acc.list()) if (v.toMap().value("id") == id) a = v.toMap(); if (a.isEmpty()) return {{"ok", false}, {"error", "sin-cuenta"}}; if (!address.isEmpty()) a["address"] = address; a["mail"] = true;
    const MailAccount m = MailAccount::from(a); if (a.value("oauth").toBool()) return {{"ok", false}, {"error", "clave-app"}}; if (a.value("type") == "icloud") { static const QStringList own{"icloud.com", "me.com", "mac.com"}; if (!own.contains(m.address.section('@', 1).toLower())) return {{"ok", false}, {"error", "direccion"}}; } if (!m.valid()) return {{"ok", false}, {"error", "sin-correo"}};
    if (key.isEmpty()) key = CalSync::secret(id); const QVariantMap r = MailSetup::test(m, key); if (!r.value("ok").toBool()) return r; acc.edit([&](QVariantList &l) { for (QVariant &v : l) { QVariantMap c = v.toMap(); if (c.value("id") != id) continue; c["mail"] = true; if (!address.isEmpty()) c["address"] = address; v = c; } return true; }); return {{"ok", true}, {"id", id}};
}
QVariantMap mailKey(const QVariantMap &a, const QString &key) { const QVariantMap r = MailSetup::test(MailAccount::from(a), key); if (!r.value("ok").toBool()) return r; QString e; if (!CalSync::saveSecret(a.value("id").toString(), mailLabel(a), key, &e)) return {{"ok", false}, {"error", e.isEmpty() ? QStringLiteral("sin-llavero") : e}}; return {{"ok", true}, {"id", a.value("id")}}; }
int mailMain(bool once) { signal(SIGPIPE, SIG_IGN); MailMain m(once); return m.start(); }
