#pragma once
#include <QByteArray>
#include <QList>
#include <QString>
#include <QVariantMap>

// Mensajes IPP (RFC 8010) mínimos para hablar con CUPS por su socket: impresoras, tinta, trabajos y opciones, con valores
// estructurados y sin depender de libcups ni del idioma de «lpstat».
namespace Ipp {
enum Op { GetPrinters = 0x4002, GetDefault = 0x4001, GetJobs = 0x000A, GetPrinterAttributes = 0x000B };
struct Request {
    QByteArray body;
    Request(int op, const QString &user);
    void uri(const QByteArray &name, const QString &v) { attr(0x45, name, v.toUtf8()); }
    void keywords(const QByteArray &name, const QList<QByteArray> &v);
    void keyword(const QByteArray &name, const QByteArray &v) { attr(0x44, name, v); }
    void boolean(const QByteArray &name, bool v) { attr(0x22, name, QByteArray(1, v ? 1 : 0)); }
    void attr(char tag, const QByteArray &name, const QByteArray &v);
    QByteArray data() const { return body + char(0x03); }
};
struct Response { bool ok = false; int status = -1; QList<QVariantMap> printers, jobs; };   // un valor o QVariantList si hay varios
Response parse(const QByteArray &data);
Response send(const Request &r, const QString &path = QStringLiteral("/"), int timeoutMs = 4000);  // bloquea: llamar desde un hilo aparte
QString socketPath();
}
