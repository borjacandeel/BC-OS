#include "shellcontrol.h"
#include <QColor>
#include <QCoreApplication>
#include <QFileInfo>
#include <QRegularExpression>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDebug>
#include <QProcess>
#include <QStandardPaths>

bool ShellControl::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.registerService("org.bcos.Shell")) { qWarning() << "[shell] no se pudo registrar org.bcos.Shell"; return false; }
    return bus.registerObject("/org/bcos/Shell", this, QDBusConnection::ExportAllSlots);
}

void ShellControl::SetOption(const QString &key, const QString &value) {
    if (key == "widgets") { if (value != "0" && value != "1") return; }
    else if (key == "mode") { if (!QStringList{"relax", "focus", "night", "-"}.contains(value)) return; }
    else if (key == "accent") { if (!QColor::isValidColorName(value)) return; }
    else if (key == "wallpaper") {
        // Solo imágenes reales y sin caracteres que cambiarían el significado de la orden de sway
        static const QRegularExpression bad(R"([\"\\;,$\n'`])");
        if (value != "-" && (value.contains(bad) || !QFileInfo(value).isFile())) return;
    } else return;
    emit optionChanged(key, value);
}

void ShellControl::invokeApp(const QString &app, const QString &action) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.bcos.App." + app, "/org/bcos/App", "org.bcos.App", "Invoke");
    m << action;
    QDBusConnection::sessionBus().asyncCall(m);
}

AppActions::AppActions(const QString &name, QObject *parent) : QObject(parent), m_name(name) {}

bool AppActions::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.registerService("org.bcos.App." + m_name)) return false;
    return bus.registerObject("/org/bcos/App", this, QDBusConnection::ExportAllSlots);
}

void NotificationClient::push(const QString &app, const QString &title, const QString &body, const QString &icon, int timeoutMs) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                                    "org.freedesktop.Notifications", "Notify");
    m << app << uint(0) << icon << title << body << QStringList() << QVariantMap() << timeoutMs;
    QDBusConnection::sessionBus().asyncCall(m);
}

static void swayForSelf(const QString &verb) {
    const QString exe = QStandardPaths::findExecutable("swaymsg");
    if (exe.isEmpty()) return;
    QProcess::startDetached(exe, {QString("[pid=%1] %2").arg(QCoreApplication::applicationPid()).arg(verb)});
}
void WindowControl::minimize() { swayForSelf("move scratchpad"); }
void WindowControl::toggleFullscreen() { swayForSelf("fullscreen toggle"); }
void WindowControl::setGeometry(int x, int y, int w, int h) {
    if (w < 100 || h < 100) return;   // x, y pueden ser negativos (sombra fuera de la pantalla)
    if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) {
        const QString exe = QStandardPaths::findExecutable("hyprctl");
        if (exe.isEmpty()) return;
        const QString win = QString("pid:%1").arg(QCoreApplication::applicationPid());
        QProcess::startDetached(exe, {"--batch", QString("dispatch resizewindowpixel exact %1 %2,%3 ; dispatch movewindowpixel exact %4 %5,%3").arg(w).arg(h).arg(win).arg(x).arg(y)});
        return;
    }
    swayForSelf(QString("resize set %1 %2, move absolute position %3 %4").arg(w).arg(h).arg(x).arg(y));
}

bool NotificationClient::quickLook(const QStringList &paths, int index, const QRectF &r, bool full) {
    auto *bi = QDBusConnection::sessionBus().interface();
    if (!bi || !bi->isServiceRegistered("org.bcos.Shell")) return false;
    QDBusMessage m = QDBusMessage::createMethodCall("org.bcos.Shell", "/org/bcos/Shell", "org.bcos.Shell", "QuickLook");
    m << QCoreApplication::applicationName() << paths << index << r.x() << r.y() << r.width() << r.height() << full;
    QDBusConnection::sessionBus().asyncCall(m);
    return true;
}
void NotificationClient::quickLookKey(const QString &key) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.bcos.Shell", "/org/bcos/Shell", "org.bcos.Shell", "QuickLookKey");
    m << key; QDBusConnection::sessionBus().asyncCall(m);
}
void NotificationClient::sendNearby(const QStringList &paths) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.bcos.Shell", "/org/bcos/Shell", "org.bcos.Shell", "SendNearby");
    m << paths; QDBusConnection::sessionBus().asyncCall(m);
}
