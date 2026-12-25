#pragma once
#include "db.h"
#include "imap.h"
#include <QSet>
#include <QVariant>

// El correo guardado en este equipo (~/.local/share/bc/correo): buzones, mensajes, conversaciones, textos, búsqueda y lo que
// queda por hacer en el servidor. Cada hilo usa el suyo; SQLite se encarga de que no se pisen.
struct MailBox { qint64 id = 0; QString account, path, name, sep; QByteArray use; bool pick = true; quint32 validity = 0, next = 0, first = 0; quint64 mod = 0; int total = 0, unseen = 0; qint64 synced = 0; };
struct MailItem {
    qint64 id = 0, box = 0, sbox = 0, thread = 0, date = 0, size = 0; quint32 uid = 0; int flags = 0, color = 0, files = 0, state = 0;
    QString account, mid, subject, who, mail, snippet, references, unsubscribe; QVariantList to, cc, bcc, reply;
};
struct MailThread { qint64 thread = 0, id = 0, date = 0; int count = 0, unseen = 0, flagged = 0; };
struct MailOut { qint64 msg = 0, at = 0; QString account, sender, error; QStringList to; int tries = 0; qint64 answers = 0, forwards = 0, draft = 0; };
struct MailOp { qint64 id = 0; QString kind; QVariantMap data; int tries = 0; };

class MailStore {
public:
    enum Flag { Seen = 1, Flagged = 2, Answered = 4, Draft = 8, Forwarded = 16, Deleted = 32, Junk = 64, Bulk = 128, OneClick = 256 };
    explicit MailStore(const QString &dir = QString());
    static QString dir();
    QString folder() const { return m_dir; }
    Db db;
    // Buzones
    QList<MailBox> boxes(const QString &account = QString());
    MailBox box(qint64 id); MailBox box(const QString &account, const QByteArray &use);
    void saveBoxes(const QString &account, const QList<ImapBox> &l);
    void saveBox(const MailBox &b);
    // Mensajes
    qint64 put(const MailBox &b, const ImapMessage &m);                                // nuevo o al día
    qint64 twin(qint64 id);                                                            // el mismo mensaje, ya bajado en otro buzón
    void setFlags(qint64 box, quint32 uid, const QStringList &flags, const QSet<qint64> &skip);
    MailItem item(qint64 id); QList<MailItem> items(const QList<qint64> &ids);
    void drop(const QList<qint64> &ids); void dropBox(qint64 box, bool andBox);
    QList<quint32> uids(qint64 box);
    void saveBody(qint64 id, const MailBody &b);
    bool body(qint64 id, MailBody *b);
    MimePart structure(qint64 id); void saveStructure(qint64 id, const MimePart &p);
    QByteArray inlineData(qint64 id, const QByteArray &cid, QByteArray *type = nullptr);
    void saveInline(qint64 id, const QByteArray &cid, const QByteArray &type, const QByteArray &data);
    // Mensajes escritos aquí: borradores, los que están saliendo y las copias de enviados hasta que las tiene el servidor
    qint64 putLocal(const QString &account, const QByteArray &use, const QByteArray &raw, int flags);
    QByteArray raw(qint64 id); void dropRaw(qint64 id);
    MailBox outbox(const QString &account);
    void queue(const MailOut &o); QList<MailOut> out(); void unqueue(qint64 msg); void outFailed(qint64 msg, const QString &error, qint64 again);
    // Conversaciones
    QList<MailThread> threads(const QList<qint64> &boxes, int must = 0, int mustNot = 0, bool group = true, int limit = 0, const QStringList &from = {});
    QList<MailThread> search(const QString &text, const QList<qint64> &boxes, bool group = true, int limit = 2000);
    QList<qint64> conversation(qint64 thread, qint64 around);                          // sin repetidos, de la más antigua a la más nueva
    int recount(const QString &account);                                               // sin leer por buzón
    // Lo que falta por hacer en el servidor
    void op(const QString &account, const QString &kind, const QVariantMap &data);
    QList<MailOp> ops(const QString &account); void done(qint64 op); void failed(qint64 op);
    QSet<qint64> busy(const QString &account);                                         // mensajes con cambios sin subir
    void forget(const QString &account);
    static int bits(const QStringList &flags, int *color); static QByteArray names(int flags, int color);
    static QStringList ids(const QByteArray &header); static QVariantList people(const QList<MailAddress> &l); static QList<MailAddress> people(const QVariantList &l);
private:
    QString m_dir; qint64 thread(const QString &account, const QStringList &ids);
    static QByteArray json(const QVariantList &l); static QVariantList list(const QByteArray &b); static QByteArray in(qsizetype n);
};
