#pragma once
#include <QByteArray>
#include <QHash>
#include <QList>
#include <QNetworkAccessManager>
#include <QStringList>
#include <QUrl>

// Cliente WebDAV/CalDAV/CardDAV con espera (para «bc-cuentas», que no tiene ventanas)
struct DavItem {
    QUrl href;
    int status = 200;                                       // el del propio recurso (404: ya no existe)
    QHash<QString, QString> text;                           // propiedad → texto
    QHash<QString, QStringList> kids;                       // propiedad → elementos que lleva dentro (resourcetype…)
    QHash<QString, QStringList> hrefs;                      // propiedad → direcciones que lleva dentro
    QStringList comps;                                      // VEVENT, VTODO…
};
class DavClient {
public:
    struct Reply { int status = 0; QByteArray body; QUrl url; QHash<QByteArray, QByteArray> headers; QString error; bool ok() const { return status >= 200 && status < 300; } };
    QString user, password, bearer;                         // «bearer» manda sobre la contraseña
    bool sent = false;
    Reply send(const QByteArray &verb, const QUrl &url, const QByteArray &body = {}, const QList<QPair<QByteArray, QByteArray>> &headers = {}, int ms = 45000);
    QList<DavItem> propfind(const QUrl &url, const QByteArray &props, int depth, Reply *r = nullptr);
    QList<DavItem> report(const QUrl &url, const QByteArray &xml, int depth, Reply *r = nullptr);
    static QList<DavItem> parse(const QByteArray &xml, const QUrl &base);
    // Solo se manda la contraseña a la misma máquina o a otra de la misma organización
    static bool sameSite(const QString &a, const QString &b);
    static bool secure(const QUrl &u);                      // https, o este mismo equipo
    static QByteArray xml(const QString &t);
private:
    QNetworkAccessManager m_net;
};
