#pragma once
#include <QByteArray>
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>

// Lo que ya hay en Firefox, leído de su perfil en este equipo y sin internet: sus contraseñas (para traerlas) y los iconos
// de las webs. NSS y SQLite se cargan solo entonces; los dos vienen con Firefox.
namespace FirefoxData {
struct Login { QString url, user, password; qint64 created = 0, modified = 0; };
QStringList profiles(const QString &file);                                           // perfiles con ese archivo, el más usado primero
QList<Login> logins(const QString &profile, const QString &master, QString *error);  // error: "sin-nss", "maestra", "ilegible"
QHash<QString, QByteArray> icons(const QStringList &hosts);                          // PNG o SVG
}
