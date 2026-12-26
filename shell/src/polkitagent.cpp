#include "polkitagent.h"
#include <QRegularExpression>
#include <QCoreApplication>
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QFile>
#include <QFileInfo>
#include <QLocale>
#include <QLocalSocket>
#include <QProcess>
#include <QTimer>
#include <pwd.h>
#include <unistd.h>

static const char *kPath = "/es/bcos/PolkitAgent";
static const char *kSkip = "/run/bc-huella/";           // un archivo con el uid de quien se identifica = «esta vez, contraseña» (lo lee /usr/lib/bc/sin-huella)
static QString skipFile(const QString &user) { const passwd *pw = getpwnam(user.toLocal8Bit().constData()); return kSkip + QString::number(pw ? pw->pw_uid : getuid()); }

QDBusArgument &operator<<(QDBusArgument &a, const PolkitSubject &s) { a.beginStructure(); a << s.kind << s.details; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, PolkitSubject &s) { a.beginStructure(); a >> s.kind >> s.details; a.endStructure(); return a; }

PolkitAgent::PolkitAgent(QObject *parent) : QObject(parent) {
    qRegisterMetaType<PolkitSubject>(); qRegisterMetaType<QList<PolkitSubject>>();
    qDBusRegisterMetaType<PolkitSubject>(); qDBusRegisterMetaType<QList<PolkitSubject>>(); qDBusRegisterMetaType<QMap<QString, QString>>();
}
PolkitAgent::~PolkitAgent() { if (!m_user.isEmpty()) QFile::remove(skipFile(m_user)); }

void PolkitAgent::start() {
    auto bus = QDBusConnection::systemBus();
    if (!bus.isConnected() || !bus.registerObject(kPath, this, QDBusConnection::ExportAllSlots)) return;
    auto *w = new QDBusServiceWatcher("org.freedesktop.PolicyKit1", bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(w, &QDBusServiceWatcher::serviceOwnerChanged, this, [this](const QString &, const QString &, const QString &now) { m_registered = false; if (!now.isEmpty()) registerAgent(); });
    registerAgent();
}

void PolkitAgent::registerAgent() {
    if (m_registered) return;
    PolkitSubject s;
    if (const QString id = qEnvironmentVariable("XDG_SESSION_ID"); !id.isEmpty()) s = {"unix-session", {{"session-id", id}}};
    else {      // sin sesión de logind en el entorno: este proceso y sus hijos
        QFile f("/proc/self/stat"); quint64 t = 0;
        if (f.open(QIODevice::ReadOnly)) { const QByteArray l = f.readAll(); t = l.mid(l.lastIndexOf(')') + 2).split(' ').value(19).toULongLong(); }
        s = {"unix-process", {{"pid", uint(QCoreApplication::applicationPid())}, {"start-time", t}, {"uid", int(getuid())}}};
    }
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.PolicyKit1", "/org/freedesktop/PolicyKit1/Authority", "org.freedesktop.PolicyKit1.Authority", "RegisterAuthenticationAgent");
    m << QVariant::fromValue(s) << QLocale::system().name() + ".UTF-8" << QString(kPath);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        const QDBusPendingReply<> r = *w; w->deleteLater(); m_registered = !r.isError();
        if (r.isError()) qWarning() << "[polkit] no se pudo registrar el agente:" << r.error().message();
    });
}

void PolkitAgent::BeginAuthentication(const QString &action, const QString &message, const QString &, const QMap<QString, QString> &details,
                                      const QString &cookie, const QList<PolkitSubject> &ids) {
    setDelayedReply(true);
    // ¿Quién se identifica? El usuario de la sesión si puede; si no, el primer administrador de la lista
    QString user; const uint me = getuid();
    for (const PolkitSubject &s : ids) {
        if (s.kind != "unix-user") continue;
        const uint uid = s.details.value("uid").toUInt();
        const passwd *pw = getpwuid(uid);
        if (pw && (user.isEmpty() || uid == me)) user = QString::fromLocal8Bit(pw->pw_name);
    }
    QString app;
    const auto read = [](const QString &pid, const char *what) { QFile f("/proc/" + pid + '/' + what); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); };
    // Quien lo pide es el programa, no el servicio que lo hace («udisksd», «NetworkManager»…)
    for (const char *k : {"polkit.subject-pid", "polkit.caller-pid"}) if (const QString pid = details.value(k); app.isEmpty() && !pid.isEmpty()) app = asker(read(pid, "comm"), read(pid, "cmdline"));
    if (user.isEmpty()) { QDBusConnection::systemBus().send(QDBusContext::message().createErrorReply("org.freedesktop.PolicyKit1.Error.Failed", "No hay ningún administrador")); return; }
    m_queue.append({QDBusContext::message(), wording(action, message, details), app, cookie, user});
    if (!m_active) next();
}
QString PolkitAgent::asker(const QByteArray &comm, const QByteArray &cmdline) {
    const QString c = QString::fromUtf8(comm).trimmed(); if (c != "bc-shell") return c;
    const QList<QByteArray> a = cmdline.split('\0'); const int i = a.indexOf("--app"); return i > 0 && i + 1 < a.size() ? "bc-" + QString::fromUtf8(a[i + 1]) : c;
}
// Hay textos del sistema sin traducir (los de udisks, por ejemplo): se dicen en el idioma de BC OS y sin rutas técnicas
QString PolkitAgent::wording(const QString &action, const QString &message, const QMap<QString, QString> &details) {
    if (!message.startsWith("Authentication is required") || QLocale().language() == QLocale::English) return message;
    if (!action.startsWith("org.freedesktop.udisks2.")) return tr("Hace falta tu permiso para hacer este cambio.");
    QString d; for (const char *k : {"device.name", "drive", "device"}) if (d.isEmpty()) d = details.value(k);
    d.remove(QRegularExpression("\\s*\\(/dev/[^)]*\\)")); d.remove(QRegularExpression("^/dev/(mapper/)?")); const QString w = action.section('.', 3);
    if (w.contains("mount") || w.contains("unlock")) return tr("Hace falta tu permiso para abrir el disco «%1».").arg(d);
    if (w.contains("eject") || w.contains("power-off")) return tr("Hace falta tu permiso para expulsar el disco «%1».").arg(d);
    return tr("Hace falta tu permiso para hacer cambios en el disco «%1».").arg(d);
}
void PolkitAgent::next() {
    if (m_queue.isEmpty()) return;
    const Request r = m_queue.takeFirst();
    m_msg = r.msg; m_message = r.message; m_app = r.app; m_cookie = r.cookie; m_user = r.user; m_tries = 0; m_active = true;
    QFile::remove(skipFile(m_user));
    setState("comprobando"); runHelper();
}

void PolkitAgent::runHelper() {
    stopHelper(); m_buf.clear(); m_prompt = false;
    auto read = [this](QIODevice *d) { connect(d, &QIODevice::readyRead, this, [this, d] {
        m_buf += d->readAll();
        for (int i; m_io == d && (i = int(m_buf.indexOf('\n'))) >= 0;) { const QByteArray l = m_buf.left(i); m_buf.remove(0, i + 1); onLine(l); } }); };
    const QString sock = qEnvironmentVariable("BC_POLKIT_SOCKET", "/run/polkit/agent-helper.socket");
    if (QFileInfo::exists(sock)) {                       // polkit ≥ 127: ayudante por socket, sin setuid
        auto *s = new QLocalSocket(this); m_io = s; read(s);
        connect(s, &QLocalSocket::connected, this, [this, s] { s->write(m_user.toUtf8() + '\n' + m_cookie.toUtf8() + '\n'); });
        auto end = [this, s] { if (m_io == s) { m_io = nullptr; s->deleteLater(); onLine("FAILURE"); } };
        connect(s, &QLocalSocket::disconnected, this, end);
        connect(s, &QLocalSocket::errorOccurred, this, [end](QLocalSocket::LocalSocketError e) { if (e != QLocalSocket::PeerClosedError) end(); });
        s->connectToServer(sock);
        return;
    }
    QString exe = qEnvironmentVariable("BC_POLKIT_HELPER");
    for (const char *c : {"/usr/lib/polkit-1/polkit-agent-helper-1", "/usr/libexec/polkit-agent-helper-1"}) if (exe.isEmpty() && QFileInfo::exists(c)) exe = c;
    auto *p = new QProcess(this); m_io = p; read(p);
    connect(p, &QProcess::finished, this, [this, p] { if (m_io == p) { m_io = nullptr; p->deleteLater(); onLine("FAILURE"); } });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart && m_io == p) { m_io = nullptr; p->deleteLater(); finish(false, "No hay ayudante de polkit"); } });
    p->start(exe, {m_user}); p->write(m_cookie.toUtf8() + '\n');   // el identificador va por la entrada: no se ve en la lista de procesos
}
void PolkitAgent::stopHelper() {
    QObject *o = m_io; m_io = nullptr; m_pending.clear();
    if (!o) return;
    o->disconnect(this);
    if (auto *p = qobject_cast<QProcess *>(o); p && p->state() != QProcess::NotRunning) { connect(p, &QProcess::finished, p, &QObject::deleteLater); p->kill(); return; }
    if (auto *s = qobject_cast<QLocalSocket *>(o)) s->abort();
    o->deleteLater();
}

QString PolkitAgent::unescape(const QByteArray &l) {
    QByteArray o;
    for (int i = 0; i < l.size(); ++i) {
        if (l[i] != '\\' || i + 1 >= l.size()) { o += l[i]; continue; }
        const char c = l[++i];
        if (c >= '0' && c <= '7') { int v = 0, n = 0; while (n < 3 && i < l.size() && l[i] >= '0' && l[i] <= '7') { v = v * 8 + (l[i] - '0'); ++i; ++n; } --i; o += char(v); }
        else o += c == 'n' ? '\n' : c == 't' ? '\t' : c == 'r' ? '\r' : c == 'b' ? '\b' : c == 'f' ? '\f' : c == 'v' ? '\v' : c;
    }
    return QString::fromUtf8(o).trimmed();
}
bool PolkitAgent::isFingerPrompt(const QString &t) {
    for (const char *w : {"finger", "huella", "dedo", "swipe"}) if (t.contains(QLatin1String(w), Qt::CaseInsensitive)) return true;
    return false;
}

void PolkitAgent::onLine(const QByteArray &line) {
    if (!m_active) return;
    if (line.startsWith("PAM_PROMPT_ECHO_OFF") || line.startsWith("PAM_PROMPT_ECHO_ON")) {
        m_prompt = true;
        if (!m_pending.isEmpty()) { const QString p = m_pending; m_pending.clear(); answer(p); return; }   // se escribió mientras esperaba la huella
        setState("clave", m_state == "huella" ? QString() : m_hint);
    } else if (line.startsWith("PAM_TEXT_INFO") || line.startsWith("PAM_ERROR_MSG")) {
        const QString t = unescape(line.mid(line.indexOf(' ') + 1));
        if (line.startsWith("PAM_ERROR_MSG") && m_state == "huella") emit rejected();
        // Los textos del lector llegan en inglés: aquí se muestran siempre en español claro
        if (line.startsWith("PAM_ERROR_MSG") && m_state == "huella") setState("huella", tr("No se ha reconocido. Prueba otra vez"));
        else if (isFingerPrompt(t)) setState("huella");
        else setState(m_state, t);
    } else if (line == "SUCCESS") {
        stopHelper(); finish(true);
    } else if (line.startsWith("FAILURE")) {
        stopHelper();
        if (++m_tries >= 3) { emit rejected(); finish(false); return; }
        emit rejected(); m_state = "clave"; m_hint = tr("La contraseña no es correcta"); runHelper();   // el aviso sale cuando ya se puede escribir otra vez
    }
}

void PolkitAgent::answer(const QString &password) {
    if (!m_active || m_state == "bien") return;
    if (!m_prompt) { m_pending = password; if (m_state == "huella") usePassword(); m_pending = password; return; }
    m_prompt = false;
    const QByteArray d = password.toUtf8() + '\n';
    if (auto *io = qobject_cast<QIODevice *>(m_io)) io->write(d);
    setState("comprobando");
}
void PolkitAgent::usePassword() {
    if (!m_active || m_state == "bien") return;
    QFile f(skipFile(m_user)); if (f.open(QIODevice::WriteOnly)) f.close();
    setState("clave"); runHelper();
}
void PolkitAgent::cancel() { if (!m_active) return; stopHelper(); finish(false, QStringLiteral("cancelled")); }

void PolkitAgent::finish(bool ok, const QString &error) {
    QFile::remove(skipFile(m_user));
    m_pending.clear();
    if (m_msg.type() == QDBusMessage::MethodCallMessage) {
        auto bus = QDBusConnection::systemBus();
        if (error == "cancelled") bus.send(m_msg.createErrorReply("org.freedesktop.PolicyKit1.Error.Cancelled", "Cancelado por el usuario"));
        else if (!error.isEmpty()) bus.send(m_msg.createErrorReply("org.freedesktop.PolicyKit1.Error.Failed", error));
        else bus.send(m_msg.createReply());               // acertada o no: polkit ya lo sabe por su ayudante
        m_msg = {};
    }
    if (ok) { setState("bien"); emit granted(); }
    // La ventana enseña el «correcto» un instante; la app ya sigue con lo suyo
    QTimer::singleShot(ok ? 650 : 0, this, [this] { m_active = false; m_hint.clear(); emit changed(); next(); });
}
void PolkitAgent::CancelAuthentication(const QString &cookie) {
    if (m_active && cookie == m_cookie) { cancel(); return; }
    for (int i = 0; i < m_queue.size(); ++i) if (m_queue[i].cookie == cookie) {
        QDBusConnection::systemBus().send(m_queue[i].msg.createErrorReply("org.freedesktop.PolicyKit1.Error.Cancelled", "Cancelado")); m_queue.removeAt(i); return; }
}
void PolkitAgent::demo(const QString &s) {
    m_active = !s.isEmpty(); m_message = tr("Se necesita autorización para instalar programas"); m_app = "bc-store";
    const passwd *pw = getpwuid(getuid()); m_user = pw ? QString::fromLocal8Bit(pw->pw_name) : QString(); setState(s);
}
