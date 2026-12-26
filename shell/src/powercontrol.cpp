#include "powercontrol.h"
#include "telon.h"
#include <QDebug>
#include <QProcess>
#include <QProcessEnvironment>

QStringList PowerControl::commandFor(const QString &action) {
    if (action == "poweroff") return {"systemctl", "poweroff"};
    if (action == "reboot") return {"systemctl", "reboot"};
    if (action == "suspend") return {"systemctl", "suspend"};
    // Con Hyprland «swaymsg exit» no hacía nada (configuración en Lua: las órdenes van por «eval»)
    if (action == "logout" && !qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) 
        return {"sh", "-c", "hyprctl eval 'hl.dispatch(hl.dsp.exit())'; sleep 2; pkill -u \"$(id -u)\" -x Hyprland"};   // si no atiende, señal de cierre
    if (action == "logout") return {"swaymsg", "exit"};
    return {};
}

void PowerControl::hold(const QString &wallpaper) {
    if (qEnvironmentVariable("BC_POWER_DRYRUN") != "1") Telon::hold(wallpaper);
}

void PowerControl::leave(const QString &action, const QString &wallpaper) {
    if (qEnvironmentVariable("BC_POWER_DRYRUN") == "1" || (action != "reboot" && action != "poweroff")) { hold(wallpaper); run(action); return; }
    // Al apartar la pantalla, la sesión deja de estar delante y ya no podría apagar: primero se pide, con un permiso de espera
    // para que el sistema no empiece a cerrar hasta que la imagen esté sujeta. Si lo deniega (o falla), no se sujeta nada
    QProcess::startDetached("systemd-inhibit", {"--what=shutdown", "--mode=delay", "--who=BC OS", "--why=Fondo en pantalla", "sh", "-c",
                                                "systemctl \"$0\" && exec \"$1\" queda", action, Telon::tool()});
    emit executed(action);
}

void PowerControl::run(const QString &action) {
    const QStringList c = commandFor(action);
    if (c.isEmpty()) return;
    if (qEnvironmentVariable("BC_POWER_DRYRUN") == "1") {
        qInfo() << "[power] simulado:" << c.join(' ');
    } else {
        QProcess::startDetached(c.first(), c.mid(1));
    }
    emit executed(action);
}
