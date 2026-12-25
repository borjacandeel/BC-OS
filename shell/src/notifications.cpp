#include "notifications.h"
#include <QProcess>
#include <QStandardPaths>
#include <QDBusConnection>
#include <QDateTime>
#include <QDebug>

NotificationQueue::NotificationQueue(QObject *parent) : QObject(parent) {
    m_timer.setSingleShot(true);
    connect(&m_timer, &QTimer::timeout, this, [this] { m_visible = false; emit changed(); });
}

void NotificationQueue::push(const QString &app, const QString &title, const QString &body, const QString &icon, int timeoutMs,
                             const QStringList &action) {
    QVariantMap h{{"app", app}, {"title", title}, {"body", body}, {"icon", icon},
                  {"time", QDateTime::currentDateTime().toString(Qt::ISODate)}, {"action", action}};
    m_history.prepend(h);
    emit arrived(app);
    while (m_history.size() > 50) m_history.removeLast();
    if (!m_dnd) {
        m_app = app; m_title = title; m_body = body; m_icon = icon; m_action = action;
        m_visible = true;
        m_timer.start(timeoutMs > 0 ? timeoutMs : 5000);
    }
    emit changed();
}

void NotificationQueue::dismiss() {
    m_timer.stop();
    m_visible = false;
    emit changed();
    emit dismissedByUser();
}

NotificationServer::NotificationServer(NotificationQueue *queue, QObject *parent) : QObject(parent), m_queue(queue) {}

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
                                const QString &body, const QStringList &, const QVariantMap &hints, int expire_timeout) {
    const uint id = replaces_id > 0 ? replaces_id : m_nextId++;
    // Avisos del propio sistema (bc-autoactualizar): la pista solo elige entre órdenes conocidas, nunca trae una orden
    QStringList action;
    if (hints.value("x-bc-abrir").toString() == QLatin1String("actualizacion")) action = {"bc-shell", "--app", "settings", "--open", "actualizacion"};
    m_queue->push(app_name, summary, body, app_icon, expire_timeout, action);
    return id;
}

void NotificationServer::CloseNotification(uint id) {
    m_queue->dismiss();
    emit NotificationClosed(id, 3);
}

QStringList NotificationServer::GetCapabilities() { return {"body"}; }

QString NotificationServer::GetServerInformation(QString &vendor, QString &version, QString &spec_version) {
    vendor = "BC OS";
    version = "0.2";
    spec_version = "1.2";
    return "BC Shell";
}

bool NotificationQueue::activate() {
    if (m_action.isEmpty()) return false;
    const QStringList cmd = m_action;
    m_action.clear();
    // Atendido: también sale del Centro de notificaciones, como en macOS
    for (int i = 0; i < m_history.size(); ++i)
        if (m_history[i].toMap().value("action").toStringList() == cmd) { m_history.removeAt(i); break; }
    dismiss();
    run(cmd);
    return true;
}

bool NotificationQueue::activateAt(int i) {
    if (i < 0 || i >= m_history.size()) return false;
    const QStringList cmd = m_history[i].toMap().value("action").toStringList();
    if (cmd.isEmpty()) return false;
    m_history.removeAt(i);
    if (m_visible && m_action == cmd) { m_action.clear(); dismiss(); } else emit changed();
    run(cmd);
    return true;
}

void NotificationQueue::run(const QStringList &cmd) {
    emit ran(cmd);
    if (!QStandardPaths::findExecutable(cmd.first()).isEmpty()) QProcess::startDetached(cmd.first(), cmd.mid(1));
}
