#include "shellcontrol.h"
#include "applink.h"
#include "usablearea.h"
#include <QJsonDocument>
#include <QColor>
#include <QCoreApplication>
#include <QFileInfo>
#include <QRegularExpression>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusUnixFileDescriptor>
#include <QDebug>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>

bool ShellControl::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.registerService("org.bcos.Shell")) { qWarning() << "[shell] no se pudo registrar org.bcos.Shell"; return false; }
    return bus.registerObject("/org/bcos/Shell", this, QDBusConnection::ExportAllSlots);
}

// Botón de encendido del equipo: systemd apagaba al instante, con todo abierto. Mientras viva el panel, lo atiende él (la tecla
// le llega por el compositor) y pregunta. Si el panel no está, vuelve a apagar
void ShellControl::guardPowerKey() {
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "Inhibit");
    m << "handle-power-key" << "BC OS" << "Pregunta antes de apagar" << "block";
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m));
    QObject::connect(w, &QDBusPendingCallWatcher::finished, w, [w] {
        static QDBusUnixFileDescriptor fd;       // abierto mientras dure el proceso
        const QDBusPendingReply<QDBusUnixFileDescriptor> r = *w; w->deleteLater();
        if (r.isError()) qWarning() << "[shell] botón de encendido:" << r.error().message(); else fd = r.value();
    });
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

void ShellControl::invokeApp(const QString &app, const QString &action, int pid) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.bcos.App." + app + (pid > 0 ? QStringLiteral(".p%1").arg(pid) : QString()), "/org/bcos/App", "org.bcos.App", "Invoke");
    m << action;
    QDBusConnection::sessionBus().asyncCall(m);
}

AppActions::AppActions(const QString &name, QObject *parent) : QObject(parent), m_name(name) {}

static QString ownName(const QString &app) { return QStringLiteral("org.bcos.App.%1.p%2").arg(app).arg(QCoreApplication::applicationPid()); }
bool AppActions::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected() || !bus.registerService(ownName(m_name))) return false;
    // El nombre sin más es de la primera; las demás esperan turno, por si esa se cierra
    bus.interface()->registerService("org.bcos.App." + m_name, QDBusConnectionInterface::QueueService);
    m_on = bus.registerObject("/org/bcos/App", this, QDBusConnection::ExportAllSlots);
    if (m_on && !m_showing.isEmpty()) AppLink::show(m_name, m_showing);
    return m_on;
}
void AppActions::leave() {
    if (!m_on) return;
    m_on = false;
    AppLink::show(m_name, {});
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.interface()->unregisterService("org.bcos.App." + m_name); bus.unregisterService(ownName(m_name));
}
void AppActions::setShowing(const QString &s) {
    if (s == m_showing) return;
    m_showing = s; emit showingChanged();
    if (m_on) AppLink::show(m_name, s);
}

bool FolderService::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    return bus.isConnected() && bus.registerObject("/org/freedesktop/FileManager1", this, QDBusConnection::ExportAllSlots) && bus.registerService("org.freedesktop.FileManager1");
}
// Solo lo que está en este equipo; como mucho diez, para que nadie llene la pantalla de ventanas
static QStringList localPaths(const QStringList &uris) {
    QStringList out;
    for (const QString &u : uris) if (const QString p = QUrl(u).toLocalFile(); p.startsWith('/') && !out.contains(p) && out.size() < 10) out << QDir::cleanPath(p);
    return out;
}
void FolderService::ShowFolders(const QStringList &uris, const QString &) { for (const QString &p : localPaths(uris)) emit wanted(p); }
void FolderService::ShowItems(const QStringList &uris, const QString &) {
    QMap<QString, QStringList> by;          // una ventana por carpeta
    for (const QString &p : localPaths(uris)) by[QFileInfo(p).absolutePath()] << p;
    for (const QStringList &l : std::as_const(by)) emit wanted("mostrar:" + l.join('\n'));
}
void FolderService::ShowItemProperties(const QStringList &uris, const QString &) { for (const QString &p : localPaths(uris)) emit wanted("info:" + p); }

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
QRectF WindowControl::zoomArea(const QRectF &area, const QRectF &rest) {
    if (area.width() > 100) return area;
    const QString exe = qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE") ? QString() : QStandardPaths::findExecutable("hyprctl");
    if (exe.isEmpty()) return rest;
    QProcess p; p.start(exe, {"-j", "monitors"});
    if (!p.waitForFinished(500)) return rest;
    for (const QJsonValue &m : QJsonDocument::fromJson(p.readAllStandardOutput()).array())
        if (m.toObject().value("focused").toBool()) return monitorArea(m.toObject());
    return rest;
}
void WindowControl::setGeometry(int x, int y, int w, int h, bool glide) {
    if (w < 100 || h < 100) return;   // x, y pueden ser negativos (sombra fuera de la pantalla)
    if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) {
        const QString exe = QStandardPaths::findExecutable("hyprctl");
        if (exe.isEmpty()) return;
        const QString win = QString("pid:%1").arg(QCoreApplication::applicationPid());
        QProcess::startDetached(exe, {"--batch", QString("dispatch resizewindowpixel exact %1 %2,%3 ; dispatch movewindowpixel exact %4 %5,%3").arg(w).arg(h).arg(win).arg(x).arg(y)});
        return;
    }
    swayForSelf((smooth() && glide ? QStringLiteral("bc_morph, ") : QString()) + QString("resize set %1 %2, move absolute position %3 %4").arg(w).arg(h).arg(x).arg(y));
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
