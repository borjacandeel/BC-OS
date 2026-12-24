#pragma once
#include <QString>
#include <QMap>

// Contraseñas en el llavero del sistema (org.freedesktop.secrets): nunca en archivos de BC OS. Llamadas con espera: se usa
// desde «bc-cuentas» y desde hilos aparte, no desde el de la interfaz.
class Keychain {
public:
    using Attrs = QMap<QString, QString>;
    // Vacío si no está; «error» dice por qué no se ha podido mirar (sin llavero, el usuario no lo ha abierto…)
    static QString read(const Attrs &a, QString *error = nullptr);
    static bool write(const QString &label, const Attrs &a, const QString &secret, QString *error = nullptr);
    static bool remove(const Attrs &a, QString *error = nullptr);
    static Attrs account(const QString &id, const QString &what = QStringLiteral("clave")) { return {{"application", "bc-os"}, {"account", id}, {"what", what}}; }
};
