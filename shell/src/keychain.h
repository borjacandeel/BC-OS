#pragma once
#include <QList>
#include <QMap>
#include <QString>
#include <QStringList>
#include <functional>

class QObject;

// Contraseñas en el llavero del sistema (org.freedesktop.secrets): nunca en archivos de BC OS. Llamadas con espera: se usa
// desde «bc-cuentas» y desde hilos aparte, no desde el de la interfaz.
class Keychain {
public:
    using Attrs = QMap<QString, QString>;
    // Vacío si no está; «error» dice por qué no se ha podido mirar (sin llavero, el usuario no lo ha abierto…)
    static QString read(const Attrs &a, QString *error = nullptr);
    static bool write(const QString &label, const Attrs &a, const QString &secret, QString *error = nullptr);
    static QStringList readAll(const Attrs &a, QString *error = nullptr);         // todas las que llevan esos atributos, de una vez
    static bool remove(const Attrs &a, QString *error = nullptr);
    // Desde la interfaz: en un hilo aparte, y la respuesta (vacía si no está) llega cuando «who» siga vivo
    static void ask(QObject *who, const Attrs &a, std::function<void(const QString &)> done);
    static void keep(const QString &label, const Attrs &a, const QString &secret);
    static Attrs account(const QString &id, const QString &what = QStringLiteral("clave")) { return {{"application", "bc-os"}, {"account", id}, {"what", what}}; }
};
