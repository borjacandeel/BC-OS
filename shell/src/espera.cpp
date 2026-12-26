#include "espera.h"
#include <QCoreApplication>
#include <QEventLoop>
#include <QFile>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <malloc.h>
#include <unistd.h>
#include <vector>

static const QStringList kApps{"files", "monitor", "settings", "store", "calculator", "notes", "preview", "reminders", "calendar", "music", "photos", "backup", "passwords", "camera", "mail", "contacts", "clock"};

Espera::~Espera() { qDeleteAll(m_parts); }

void Espera::warm() {
    // Lo común a todas (Theme, iconos, cristal, menús, letra), creado de verdad; y las apps más usadas, solo compiladas
    auto *c = new QQmlComponent(m_engine, QUrl("qrc:/BCShell/Preparado.qml"), m_engine);
    m_parts << c;
    if (QObject *o = c->create()) delete o;
    else qWarning() << "[espera]" << c->errorString();
    for (const char *n : {"FilesApp", "SettingsApp", "SettingsGeneral", "PreviewApp", "NotesApp"})
        m_parts << new QQmlComponent(m_engine, QUrl(QStringLiteral("qrc:/BCShell/%1.qml").arg(n)), m_engine);
}

bool Espera::wait(const QString &path, const QString &lang, bool reduced) {
    warm();
    malloc_trim(0);
    QLocalSocket s;
    QEventLoop loop;
    bool ok = false;
    QByteArray buf;
    QObject::connect(&s, &QLocalSocket::disconnected, &loop, [&] { loop.quit(); });
    QObject::connect(&s, &QLocalSocket::readyRead, &loop, [&] {
        buf += s.readAll();
        if (!buf.endsWith('\n')) return;
        const QList<QByteArray> f = buf.trimmed().split('\t');
        m_app = QString::fromUtf8(f.value(0));
        m_open = QString::fromUtf8(QByteArray::fromPercentEncoding(f.value(1)));
        ok = kApps.contains(m_app);
        loop.quit();
    });
    s.connectToServer(path);
    if (!s.waitForConnected(3000)) return false;
    s.write(QByteArray::number(QCoreApplication::applicationPid()) + '\n');
    s.flush();
    loop.exec();
    if (!ok) return false;
    // Si entretanto cambió el idioma o el movimiento reducido (se leen al arrancar), se empieza de cero
    QSettings st("BC-OS", "bc-shell");
    st.sync();
    const bool redNow = qEnvironmentVariable("BC_REDUCED_MOTION") == "1" || st.value("movimientoReducido", false).toBool();
    const QString envLang = qEnvironmentVariable("BC_LANG");
    if (redNow != reduced || (envLang.isEmpty() ? st.value("idioma", "es_ES").toString() : envLang) != lang) {
        QStringList a{QCoreApplication::applicationFilePath(), "--app", m_app};
        if (!m_open.isEmpty()) a << "--open" << m_open;
        std::vector<QByteArray> raw; for (const QString &x : a) raw.push_back(x.toUtf8());
        std::vector<char *> v; for (QByteArray &x : raw) v.push_back(x.data());
        v.push_back(nullptr);
        execv(v[0], v.data());
        return false;
    }
    return true;
}

AppPool *AppPool::instance() { static AppPool *p = new AppPool(QCoreApplication::instance()); return p; }

bool AppPool::enoughMemory(const QByteArray &meminfo) {
    const int i = meminfo.indexOf("MemTotal:");
    return i >= 0 && meminfo.mid(i + 9, 24).simplified().split(' ').value(0).toLongLong() >= 2900000;   // kB
}

QStringList AppPool::parse(const QStringList &c) {
    if (c.isEmpty() || c[0].section('/', -1) != "bc-shell" || c.value(1) != "--app" || !kApps.contains(c.value(2))) return {};
    if (c.size() == 3 || (c.size() == 4 && c[3] == "--open")) return {c[2], QString()};
    return c.size() == 5 && c[3] == "--open" ? QStringList{c[2], c[4]} : QStringList();
}

void AppPool::start() {
    QFile f("/proc/meminfo");
    if (m_server || qEnvironmentVariableIntValue("BC_SIN_ESPERA") == 1 || !f.open(QIODevice::ReadOnly) || !enoughMemory(f.readAll())) return;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (dir.isEmpty()) return;
    m_server = new QLocalServer(this);
    m_server->setSocketOptions(QLocalServer::UserAccessOption);
    const QString path = dir + QStringLiteral("/bc-espera-%1.sock").arg(QCoreApplication::applicationPid());
    QLocalServer::removeServer(path);
    if (!m_server->listen(path)) { qWarning() << "[espera]" << m_server->errorString(); m_server->deleteLater(); m_server = nullptr; return; }
    connect(m_server, &QLocalServer::newConnection, this, [this] {
        while (QLocalSocket *s = m_server->nextPendingConnection()) {
            if (m_ready) { s->abort(); s->deleteLater(); continue; }
            m_ready = s;
            m_fails = 0;
            connect(s, &QLocalSocket::disconnected, this, [this, s] {
                s->deleteLater();
                if (m_ready == s) { m_ready = nullptr; m_pid = 0; QTimer::singleShot(5000, this, &AppPool::spawn); }
            });
        }
    });
    QTimer::singleShot(4000, this, &AppPool::spawn);   // después de que el escritorio esté en pantalla
}

void AppPool::spawn() {
    if (!m_server || m_ready || m_pid || m_fails >= 3) return;   // si no arranca, se deja de intentar y todo abre como siempre
    ++m_fails;
    if (!QProcess::startDetached(QCoreApplication::applicationFilePath(), {"--espera", m_server->fullServerName()}, QString(), &m_pid)) { m_pid = 0; return; }
    QTimer::singleShot(20000, this, [this, pid = m_pid] { if (!m_ready && m_pid == pid) { m_pid = 0; spawn(); } });
}

qint64 AppPool::open(const QString &app, const QString &arg) {
    if (!m_ready || m_ready->state() != QLocalSocket::ConnectedState || !m_pid || !kApps.contains(app)) return 0;
    QLocalSocket *s = m_ready;
    const qint64 pid = m_pid;
    m_ready = nullptr;
    m_pid = 0;
    s->write(app.toUtf8() + '\t' + arg.toUtf8().toPercentEncoding() + '\n');
    s->flush();
    QTimer::singleShot(1500, this, &AppPool::spawn);             // el siguiente, cuando la ventana ya haya salido
    return pid;
}
