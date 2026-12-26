#pragma once
#include <QObject>
#include <QString>

// Apagar, reiniciar, suspender y cerrar sesión. BC_POWER_DRYRUN=1 solo registra la acción (pruebas).
class PowerControl : public QObject {
    Q_OBJECT
public:
    explicit PowerControl(QObject *parent = nullptr) : QObject(parent) {}
    Q_INVOKABLE void poweroff() { run("poweroff"); }
    Q_INVOKABLE void reboot() { run("reboot"); }
    Q_INVOKABLE void suspend() { run("suspend"); }
    Q_INVOKABLE void logout() { run("logout"); }
    // Cerrar sesión, reiniciar o apagar con solo el fondo en pantalla: sigue puesto mientras se cambia de compositor o se apaga
    // («wallpaper»: ver telon.h). hold: solo eso, para salir por cuenta propia
    Q_INVOKABLE void leave(const QString &action, const QString &wallpaper = QString());
    Q_INVOKABLE void hold(const QString &wallpaper = QString());
    // Programa y argumentos de cada acción (vacío si la acción no existe).
    static QStringList commandFor(const QString &action);
signals:
    void executed(const QString &action);

private:
    void run(const QString &action);
};
