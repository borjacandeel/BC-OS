#include "fingerprints.h"
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QTimer>
#include <functional>

static const char *kSvc = "net.reactivated.Fprint";
static void call(QObject *ctx, const QString &path, const char *iface, const char *method, const QVariantList &args, std::function<void(const QDBusMessage &)> done) {
    QDBusMessage m = QDBusMessage::createMethodCall(kSvc, path, iface, method); m.setArguments(args);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 120000), ctx);   // puede pedir contraseña por medio
    QObject::connect(w, &QDBusPendingCallWatcher::finished, ctx, [w, done] { done(w->reply()); w->deleteLater(); });
}
static const char *kDev = "net.reactivated.Fprint.Device";

Fingerprints::Fingerprints(QObject *parent) : QObject(parent) {}

QString Fingerprints::nameOf(const QString &f) {
    static const QHash<QString, const char *> n{{"left-thumb", QT_TR_NOOP("Pulgar izquierdo")}, {"left-index-finger", QT_TR_NOOP("Índice izquierdo")}, {"left-middle-finger", QT_TR_NOOP("Corazón izquierdo")},
        {"left-ring-finger", QT_TR_NOOP("Anular izquierdo")}, {"left-little-finger", QT_TR_NOOP("Meñique izquierdo")}, {"right-thumb", QT_TR_NOOP("Pulgar derecho")}, {"right-index-finger", QT_TR_NOOP("Índice derecho")},
        {"right-middle-finger", QT_TR_NOOP("Corazón derecho")}, {"right-ring-finger", QT_TR_NOOP("Anular derecho")}, {"right-little-finger", QT_TR_NOOP("Meñique derecho")}};
    return n.contains(f) ? tr(n.value(f)) : f;
}

void Fingerprints::refresh() {
    if (!QDBusConnection::systemBus().isConnected()) return;
    call(this, "/net/reactivated/Fprint/Manager", "net.reactivated.Fprint.Manager", "GetDefaultDevice", {}, [this](const QDBusMessage &r) {
        const QString d = r.type() == QDBusMessage::ReplyMessage ? r.arguments().value(0).value<QDBusObjectPath>().path() : QString();
        if (d != m_device) {
            if (!m_device.isEmpty()) QDBusConnection::systemBus().disconnect(kSvc, m_device, kDev, "EnrollStatus", this, SLOT(onStatus(QString, bool)));
            m_device = d;
            if (!d.isEmpty()) QDBusConnection::systemBus().connect(kSvc, d, kDev, "EnrollStatus", this, SLOT(onStatus(QString, bool)));
        }
        if (d.isEmpty()) { m_fingers.clear(); emit changed(); return; }
        call(this, d, kDev, "ListEnrolledFingers", {QString()}, [this](const QDBusMessage &l) {
            m_fingers = l.type() == QDBusMessage::ReplyMessage ? l.arguments().value(0).toStringList() : QStringList(); emit changed(); });
    });
}

void Fingerprints::enroll(const QString &finger) {
    if (m_device.isEmpty() || !m_enrolling.isEmpty()) return;
    m_enrolling = finger; m_done = 0; m_hint.clear(); emit changed();
    call(this, m_device, kDev, "Claim", {QString()}, [this, finger](const QDBusMessage &r) {
        if (r.type() == QDBusMessage::ErrorMessage) { fail(tr("El lector está ocupado o no se dio permiso")); return; }
        const QVariant n = QDBusInterface(kSvc, m_device, kDev, QDBusConnection::systemBus()).property("num-enroll-stages");
        m_stages = qBound(1, n.isValid() ? n.toInt() : 5, 30); emit changed();
        call(this, m_device, kDev, "EnrollStart", {finger}, [this](const QDBusMessage &e) {
            if (e.type() == QDBusMessage::ErrorMessage) { release(); fail(tr("No se pudo empezar a registrar la huella")); } });
    });
}
void Fingerprints::onStatus(const QString &res, bool finished) {
    if (m_enrolling.isEmpty()) return;
    if (res == "enroll-stage-passed") { m_done = qMin(m_done + 1, m_stages); m_hint = tr("Levanta el dedo y vuelve a apoyarlo"); }
    else if (res == "enroll-completed") { m_done = m_stages; m_hint.clear(); }
    else if (res == "enroll-duplicate") m_hint = tr("Esta huella ya está registrada");
    else if (res == "enroll-swipe-too-short") m_hint = tr("Demasiado corto. Pasa el dedo entero");
    else if (res == "enroll-finger-not-centered") m_hint = tr("Centra el dedo en el lector");
    else if (res == "enroll-remove-and-retry" || res == "enroll-retry-scan") m_hint = tr("Levanta el dedo y prueba otra vez");
    else m_hint = tr("No se pudo registrar la huella");
    emit changed();
    if (!finished) return;
    const QString f = m_enrolling; const bool ok = res == "enroll-completed"; const QString h = m_hint;
    release(); m_enrolling.clear(); m_hint = ok ? QString() : h; emit changed();
    if (ok) emit enrolled(f);
    refresh();
}
void Fingerprints::release() {
    const QString d = m_device;
    call(this, d, kDev, "EnrollStop", {}, [this, d](const QDBusMessage &) { call(this, d, kDev, "Release", {}, [](const QDBusMessage &) {}); });
}
void Fingerprints::cancel() { if (m_enrolling.isEmpty()) return; release(); m_enrolling.clear(); m_hint.clear(); emit changed(); }
void Fingerprints::remove(const QString &finger) {
    if (m_device.isEmpty()) return;
    call(this, m_device, kDev, "Claim", {QString()}, [this, finger](const QDBusMessage &r) {
        if (r.type() == QDBusMessage::ErrorMessage) { m_hint = tr("El lector está ocupado o no se dio permiso"); emit changed(); return; }
        call(this, m_device, kDev, "DeleteEnrolledFinger", {finger}, [this](const QDBusMessage &) { call(this, m_device, kDev, "Release", {}, [this](const QDBusMessage &) { refresh(); }); });
    });
}

// ---- Comprobar la huella -----------------------------------------------------------------------
void Fingerprints::verify() {
    if (m_device.isEmpty() || m_fingers.isEmpty() || m_verifying || !m_enrolling.isEmpty()) return;
    m_verifying = true; const QString d = m_device;
    QDBusConnection::systemBus().connect(kSvc, d, kDev, "VerifyStatus", this, SLOT(onVerify(QString, bool)));
    call(this, d, kDev, "Claim", {QString()}, [this, d](const QDBusMessage &r) {
        if (r.type() == QDBusMessage::ErrorMessage) { m_verifying = false; return; }                 // lo tiene otro (la pantalla de bloqueo): queda la contraseña
        if (!m_verifying) { call(this, d, kDev, "Release", {}, [](const QDBusMessage &) {}); return; }
        call(this, d, kDev, "VerifyStart", {QStringLiteral("any")}, [this](const QDBusMessage &e) { if (e.type() == QDBusMessage::ErrorMessage) stopVerify(); });
    });
}
void Fingerprints::stopVerify() {
    if (!m_verifying) return;
    m_verifying = false; const QString d = m_device;
    QDBusConnection::systemBus().disconnect(kSvc, d, kDev, "VerifyStatus", this, SLOT(onVerify(QString, bool)));
    call(this, d, kDev, "VerifyStop", {}, [this, d](const QDBusMessage &) { call(this, d, kDev, "Release", {}, [](const QDBusMessage &) {}); });
}
void Fingerprints::onVerify(const QString &res, bool finished) {
    if (!m_verifying) return;
    if (res == "verify-match") { stopVerify(); emit verified(true); return; }
    if (res != "verify-no-match" && !finished) return;                                               // demasiado corto, mal centrada… sigue leyendo
    emit verified(false);
    if (finished) { stopVerify(); QTimer::singleShot(700, this, [this] { verify(); }); }              // otra oportunidad
}
