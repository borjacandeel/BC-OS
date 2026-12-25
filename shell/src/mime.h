#pragma once
#include <QByteArray>
#include <QDateTime>
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>

// Mensajes de correo: leerlos (RFC 5322, MIME, cabeceras codificadas, cualquier juego de caracteres) y escribirlos.
struct MailAddress {
    QString name, mail;
    QString show() const { return name.isEmpty() ? mail : name; }
    bool operator==(const MailAddress &o) const { return mail.compare(o.mail, Qt::CaseInsensitive) == 0; }
};
struct MimePart {
    QByteArray type = "text/plain", encoding, id, disposition, charset;
    QString file, section;                                  // nombre del archivo; número de parte en IMAP («1.2»)
    qint64 size = 0;                                        // en el servidor, sin descodificar
    bool flowed = false, delsp = false;
    QByteArray body;                                        // ya descodificado (vacío si solo se conoce la estructura)
    QList<MimePart> kids;
    bool multi() const { return type.startsWith("multipart/"); }
    QString text() const;                                   // body con su juego de caracteres
};
// Lo que se enseña de un mensaje
struct MailBody {
    QString html, plain;
    QList<MimePart> files;                                  // adjuntos de verdad
    QList<MimePart> inlined;                                // imágenes que el HTML usa por cid:
};
struct MailDraft {
    MailAddress from; QList<MailAddress> to, cc, bcc; QString subject, html, plain;
    QByteArray id, replyTo, inReplyTo, references; QDateTime date;
    struct File { QString name; QByteArray type, data, cid; }; QList<File> files;
};

namespace Mime {
QString decode(const QByteArray &bytes, const QByteArray &charset);             // cualquier juego de caracteres (iconv)
QByteArray untransfer(const QByteArray &body, const QByteArray &encoding);      // base64, quoted-printable, uuencode
QString words(const QByteArray &header);                                        // =?utf-8?B?…?= → texto
QByteArray word(const QString &t, int used = 0);                                // texto → cabecera segura, plegada
QList<MailAddress> addresses(const QByteArray &header);
QByteArray write(const QList<MailAddress> &l, int used = 0);
QList<QPair<QByteArray, QByteArray>> headers(const QByteArray &raw, qsizetype *end = nullptr);      // desplegadas, nombre en minúsculas
QByteArray header(const QByteArray &raw, const QByteArray &name);
void fields(const QByteArray &header, QByteArray &value, QHash<QByteArray, QString> &params);       // «text/plain; charset=…» (RFC 2231)
MimePart parse(const QByteArray &raw);
MailBody pick(const MimePart &root);                                            // qué parte se enseña y qué son adjuntos
QDateTime date(const QByteArray &h);
QByteArray date(const QDateTime &d);
QByteArray build(const MailDraft &d, bool withBcc = false);
QByteArray newId(const QString &mail);
QString plain(const QString &html);                                             // HTML → texto (búsqueda, vista previa, versión sin formato)
QString snippet(const QString &plain, int n = 180);                             // dos líneas, sin citas ni enlaces kilométricos
QString html(const QString &plain);                                             // texto → HTML con enlaces y citas por niveles
QString unflow(const QString &t, bool delsp);                                   // format=flowed
QString subjectKey(const QString &s);                                           // sin «Re:», «RV:», «Fwd:»…
}
