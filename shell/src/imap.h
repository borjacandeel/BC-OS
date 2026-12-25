#pragma once
#include "mime.h"
#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <functional>

class QSslSocket;

// Conexión de correo con cifrado (IMAP y SMTP): se usa con espera, desde un hilo propio.
class MailLink {
public:
    enum Mode { Tls, StartTls, Plain };                       // Plain: solo pruebas y este mismo equipo
    explicit MailLink();
    ~MailLink();
    bool open(const QString &host, int port, Mode mode);      // con StartTls, aún en claro: cifrar con secure()
    bool secure();
    bool write(const QByteArray &d);
    bool line(QByteArray &out, int ms = 60000);               // sin \r\n
    bool bytes(QByteArray &out, qint64 n, int ms = 60000);
    int peek(int ms);                                         // hay datos: 1; nada: 0; caída: -1. Duerme de verdad (sin sondeos)
    void close();
    void poke();                                              // despierta a peek() desde otro hilo
    bool encrypted() const;
    QString error;                                            // red | certificado | sin-cifrado
    QByteArray certificate;                                   // el que no vale, en DER (para «Confiar»)
    QByteArray trust;                                         // SHA-256 de un certificado que el usuario acepta
private:
    QSslSocket *m_s; QByteArray m_buf; std::function<void()> m_poke; QObject *m_owner; class QMutex *m_lock; bool m_poked = false;
    bool fill(int ms); bool check(bool ok);
};

struct ImapValue {
    enum Kind { Nil, Atom, String, List } kind = Nil; QByteArray s; QList<ImapValue> l;
    const ImapValue &at(qsizetype i) const { static const ImapValue none; return i >= 0 && i < l.size() ? l[i] : none; }
    qint64 num() const { return s.toLongLong(); }
    static ImapValue parse(const QByteArray &d, qsizetype &i);      // un valor a partir de i (con los literales dentro)
    static ImapValue line(const QByteArray &d);                     // toda la respuesta, como lista
};
struct ImapBox { QString path, name; QByteArray sep, use; bool pick = true; };      // use: inbox, sent, drafts, trash, junk, archive, all, flagged
struct ImapState { quint32 validity = 0, next = 0; quint64 mod = 0; int exists = 0; bool ok = false; };
struct ImapMessage {
    quint32 uid = 0; quint64 mod = 0; QStringList flags; QDateTime received; qint64 size = 0;
    QString subject; QDateTime date; QList<MailAddress> from, replyTo, to, cc, bcc; QByteArray id, inReplyTo, references, unsubscribe; bool oneClick = false, bulk = false;
    MimePart body; bool full = false;                         // solo la estructura; full: trae las cabeceras
};

class Imap {
public:
    MailLink link;
    QString error;                                            // clave | red | certificado | servidor | …
    QString said;                                             // lo que contestó el servidor
    bool open(const QString &host, int port, MailLink::Mode mode);
    bool login(const QString &user, const QString &secret, bool oauth = false);
    bool can(const QByteArray &cap) const { return m_caps.contains(cap); }
    QList<ImapBox> boxes();
    ImapState select(const QString &path, bool force = false);
    ImapState status(const QString &path, int *unseen = nullptr);
    bool fetch(const QByteArray &uids, bool headers, const std::function<void(const ImapMessage &)> &on, const QByteArray &extra = {});
    QByteArray part(quint32 uid, const QString &section, qint64 first = 0, qint64 n = 0);       // tal cual llega (sin descodificar)
    QHash<QString, QByteArray> sections(quint32 uid, const QStringList &want);
    QHash<quint32, QByteArray> parts(const QByteArray &uids, const QString &section, qint64 n);  // la misma parte de varios
    QList<quint32> uids(const QByteArray &search = "ALL");
    QList<quint32> search(const QString &text);
    bool store(const QByteArray &uids, const QByteArray &flags, bool add);
    QHash<quint32, quint32> move(const QByteArray &uids, const QString &to, bool *ok = nullptr);  // uid viejo → nuevo, si el servidor lo dice
    bool expunge(const QByteArray &uids);
    quint32 append(const QString &path, const QByteArray &raw, const QByteArray &flags, bool *ok = nullptr);
    bool create(const QString &path); bool rename(const QString &a, const QString &b); bool remove(const QString &path);
    // Espera novedades (IDLE): true si las hay; false si se acabó el tiempo o despertaron la conexión. down: se cayó
    bool idle(int ms, bool *down);
    std::function<bool()> hurry;                              // al cerrar sin nada pendiente: cortar sin esperar al servidor
    bool noop();
    void bye();
    static QString fromUtf7(const QByteArray &s); static QByteArray toUtf7(const QString &s);
    static QByteArray set(QList<quint32> uids);               // 1:4,9
    static MimePart structure(const ImapValue &v, const QString &section = QString());
    static QByteArray quote(const QByteArray &s);
private:
    int m_tag = 0; QList<QByteArray> m_caps; QString m_box; ImapState m_state;
    using On = std::function<void(const ImapValue &)>;
    bool run(const QByteArray &cmd, const On &on = {}, const QList<QByteArray> &literals = {});
    bool read(QByteArray &out, int ms = 90000);               // una respuesta entera, con sus literales
    void caps(const ImapValue &v, qsizetype from);
    QByteArray m_code;                                        // [CÓDIGO …] de la última respuesta
};

class Smtp {
public:
    MailLink link; QString error, said;
    bool open(const QString &host, int port, MailLink::Mode mode);
    bool login(const QString &user, const QString &secret, bool oauth = false);
    bool send(const QString &from, const QStringList &to, const QByteArray &raw);
    void bye();
private:
    QStringList m_ext; int say(const QByteArray &cmd, QStringList *lines = nullptr); bool hello();
};
