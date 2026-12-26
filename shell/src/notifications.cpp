#include "notifications.h"
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusReply>
#include <QDateTime>
#include <QDebug>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>

static uint idOf(const QVariant &n) { return n.toMap().value("id").toUInt(); }

NotificationQueue::NotificationQueue(QObject *parent) : QObject(parent) {
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, [this] { m_visible = false; emit changed(); });
}

uint NotificationQueue::push(const QString &app, const QString &title, const QString &body, const QString &icon, int timeoutMs,
                             const QStringList &action) {
    return post({{"app", app}, {"title", title}, {"body", body}, {"icon", icon}, {"action", action}}, timeoutMs);
}

int NotificationQueue::indexOf(uint id) const {
    for (int i = 0; id > 0 && i < m_history.size(); ++i) if (idOf(m_history[i]) == id) return i;
    return -1;
}

uint NotificationQueue::post(QVariantMap n, int timeoutMs) {
    const uint asked = n.value("id").toUInt(), id = asked > 0 ? asked : m_next++;
    m_next = qMax(m_next, id + 1);
    const int at = indexOf(id);
    n["id"] = id;
    n["time"] = QDateTime::currentDateTime().toString(Qt::ISODate);
    if (at >= 0) m_history[at] = n;
    else {
        m_history.prepend(n);
        emit arrived(n.value("app").toString());
        while (m_history.size() > 50) m_history.removeLast();
    }
    if (!m_dnd) {
        m_shown = n;
        m_visible = true;
        m_timer.start(timeoutMs > 0 ? timeoutMs : 5000);
    }
    emit changed();
    return id;
}

void NotificationQueue::dismiss() {
    m_timer.stop();
    m_visible = false;
    emit changed();
    emit dismissedByUser();
}

void NotificationQueue::hold(bool on) {
    if (on) m_timer.stop();
    else if (m_visible) m_timer.start(2500);
}

int NotificationQueue::pidOf(const QString &service) {
    const QDBusConnection bus = QDBusConnection::sessionBus();
    if (service.isEmpty() || !bus.isConnected()) return 0;
    const QDBusReply<uint> r = bus.interface()->servicePid(service);
    return r.isValid() ? int(r.value()) : 0;
}

void NotificationQueue::withdraw(uint id, uint reason) {
    const int at = indexOf(id);
    const bool shown = m_visible && idOf(m_shown) == id;
    if (at >= 0) m_history.removeAt(at);
    if (shown) { m_timer.stop(); m_visible = false; }
    if (at < 0 && !shown) return;
    emit changed();
    emit closed(id, reason);
}

void NotificationQueue::removeAt(int i) {
    if (i < 0 || i >= m_history.size()) return;
    const uint id = idOf(m_history.takeAt(i));
    emit changed();
    emit closed(id, 2);
}

void NotificationQueue::clearHistory() {
    const QVariantList gone = std::exchange(m_history, {});
    emit changed();
    for (const QVariant &n : gone) emit closed(idOf(n), 2);
}

bool NotificationQueue::activate(const QString &key) { return m_visible && attend(m_shown, key); }
bool NotificationQueue::activateAt(int i, const QString &key) { return i >= 0 && i < m_history.size() && attend(m_history[i].toMap(), key); }

bool NotificationQueue::attend(const QVariantMap &n, const QString &key) {
    const uint id = n.value("id").toUInt();
    const QString app = n.value("app").toString();
    const QStringList cmd = n.value("action").toStringList();
    const bool answers = n.value("answers").toBool();      // la app espera que se lo digan («default»)
    if (key.isEmpty() && cmd.isEmpty() && !answers && (app.isEmpty() || app == QLatin1String("BC OS"))) return false;
    if (!key.isEmpty()) emit acted(id, key);
    else if (!cmd.isEmpty()) {
        emit ran(cmd);
        if (!QStandardPaths::findExecutable(cmd.first()).isEmpty()) QProcess::startDetached(cmd.first(), cmd.mid(1));
    } else {
        if (answers) emit acted(id, QStringLiteral("default"));
        emit opened(n);
    }
    withdraw(id, 2);
    return true;
}

NotificationServer::NotificationServer(NotificationQueue *queue, QObject *parent) : QObject(parent), m_queue(queue) {
    connect(queue, &NotificationQueue::acted, this, &NotificationServer::ActionInvoked);
    connect(queue, &NotificationQueue::closed, this, &NotificationServer::NotificationClosed);
}

bool NotificationServer::start() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) { qWarning() << "[notificaciones] sin bus de sesión D-Bus"; return false; }
    if (!bus.registerService("org.freedesktop.Notifications")) {
        qWarning() << "[notificaciones] otro servicio ya usa org.freedesktop.Notifications";
        return false;
    }
    return bus.registerObject("/org/freedesktop/Notifications", this,
                              QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals);
}

uint NotificationServer::Notify(const QString &app_name, uint replaces_id, const QString &app_icon, const QString &summary,
                                const QString &body, const QStringList &actions, const QVariantMap &hints, int expire_timeout) {
    QVariantMap n{{"id", replaces_id}, {"app", app_name}, {"title", summary}, {"body", body}, {"icon", app_icon},
                  {"desktop", hints.value("desktop-entry").toString()}};
    if (app_icon.isEmpty()) n["icon"] = hints.value("image-path").toString();
    // Avisos del propio sistema: la pista solo elige entre órdenes conocidas o un archivo que ya existe, nunca trae una orden
    if (hints.value("x-bc-abrir").toString() == QLatin1String("actualizacion")) n["action"] = QStringList{"bc-shell", "--app", "settings", "--open", "actualizacion"};
    else if (const QFileInfo f(hints.value("x-bc-archivo").toString()); f.isAbsolute() && f.exists()) n["action"] = QStringList{"bc-shell", "--app", "files", "--open", f.absoluteFilePath()};
    QVariantList buttons;
    for (int i = 0; i + 1 < actions.size(); i += 2) {
        if (actions[i] == QLatin1String("default")) n["answers"] = true;
        else if (buttons.size() < 2 && !actions[i + 1].isEmpty()) buttons << QVariantMap{{"key", actions[i]}, {"label", actions[i + 1]}};
    }
    n["buttons"] = buttons;
    if (calledFromDBus()) n["service"] = message().service();
    return m_queue->post(n, expire_timeout);
}

void NotificationServer::CloseNotification(uint id) { m_queue->withdraw(id, 3); }

QStringList NotificationServer::GetCapabilities() { return {"actions", "body", "icon-static", "persistence"}; }

QString NotificationServer::GetServerInformation(QString &vendor, QString &version, QString &spec_version) {
    vendor = "BC OS";
    version = "0.3";
    spec_version = "1.2";
    return "BC Shell";
}
