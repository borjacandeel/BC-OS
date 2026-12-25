#pragma once
#include "imap.h"
#include "mailstore.h"
#include <QMutex>
#include <QThread>
#include <QWaitCondition>
#include <atomic>

// Lo que habla con los servidores de correo (dentro de «bc-cuentas correo»): un hilo por cuenta para recibir y ordenar, y otro
// para enviar. Todo lo que cuentan va a la base; hacia fuera solo salen avisos cortos.
struct MailServer { QString host, user; int port = 0; MailLink::Mode mode = MailLink::Tls; QByteArray trust; };
struct MailAccount {
    QString id, type, name, address, person; MailServer in, out;
    static MailAccount from(const QVariantMap &account);            // vacío (sin in.host) si esa cuenta no tiene correo
    bool valid() const { return !in.host.isEmpty(); }
    bool keepsSent() const { return in.host.endsWith("gmail.com") || in.host.endsWith("googlemail.com"); }      // Gmail guarda sola la copia de lo enviado
};
using MailTell = std::function<void(const QVariantMap &)>;

class MailWorker : public QThread {
public:
    MailWorker(const MailAccount &a, const QString &secret, MailTell tell, bool once, QObject *parent = nullptr);
    ~MailWorker() override { stop(); wait(); }
    void ask(const QVariantMap &c);                                 // desde cualquier hilo
    void stop();
    QString id() const { return m_a.id; }
    QString error() const { return m_error; }
protected:
    void run() override;
private:
    MailAccount m_a; QString m_secret; MailTell m_tell; bool m_once; std::atomic<bool> m_stop{false}; Imap *m_imap = nullptr; MailStore *m_s = nullptr; QString m_error;
    QMutex m_lock; QWaitCondition m_wake; QList<QVariantMap> m_asked; qint64 m_watch = 0;
    bool connectNow(); bool serve(); bool pending(); void ops(); bool sync(MailBox b, bool deep); void syncAll(bool all); void snippets(const MailBox &b); void bodies(const MailBox &b);
    bool fetchBody(qint64 id, bool pictures); bool fetchFile(const QVariantMap &c); void find(const QVariantMap &c); bool gone() const { return m_stop || m_imap->error == "red"; }
    void changed(qint64 box = 0, bool fresh = false);
};
class MailSender : public QThread {
public:
    MailSender(QList<MailAccount> l, QHash<QString, QString> secrets, MailTell tell, QObject *parent = nullptr);
    ~MailSender() override { finish(); wait(); }
    void poke(); void finish();                                     // finish: manda lo que queda y termina
    void setAccounts(const QList<MailAccount> &l, const QHash<QString, QString> &secrets);
protected:
    void run() override;
private:
    QList<MailAccount> m_l; QHash<QString, QString> m_secrets; MailTell m_tell; QMutex m_lock; QWaitCondition m_wake; bool m_end = false, m_go = false;
};
namespace MailSetup {
// Busca los servidores a partir de la dirección (autoconfiguración de Mozilla, SRV y nombres habituales) y prueba a entrar
QVariantMap find(const QString &address);                                                     // {in:{host,port,mode,user}, out:{…}} o {error}
QVariantMap test(const MailAccount &a, const QString &secret);                                // {ok} o {error, where, cert}
}
