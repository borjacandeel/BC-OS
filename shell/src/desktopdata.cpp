#include <memory>
#include <sys/prctl.h>
#include <functional>
#include <dirent.h>
#include <algorithm>
#include <QWindow>
#include <QTimeZone>
#include <QPointer>
#include <QThreadPool>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QImageReader>
#include <QHash>
#include "desktopdata.h"
#include "usablearea.h"
#include "filebrowser.h"
#include "fileindex.h"
#include <QElapsedTimer>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <unistd.h>
#include "pulse.h"
#include "sysbus.h"
#include "audiotags.h"
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QCryptographicHash>
#include <QFileSystemWatcher>
#include <QStandardPaths>
#include <QRegularExpression>

static QString readLine(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
}

Batteries::Batteries(QObject *parent) : QObject(parent) {
    m_timer.setInterval(60000);
    connect(&m_timer, &QTimer::timeout, this, &Batteries::refresh);
}

void Batteries::setActive(bool on) {
    if (on == m_timer.isActive()) return;
    if (on) { refresh(); m_timer.start(); } else m_timer.stop();
    emit activeChanged();
}

QString Batteries::kindFor(const QString &type, const QString &name) {
    const QString n = (type + " " + name).trimmed().toLower();
    if (n.contains("mouse") || n.contains("ratón") || n.contains("raton") || n.contains("trackball") || n.contains(" m2") || n.contains("mx master") || n.contains("logi m")) return "mouse";
    if (n.contains("keyboard") || n.contains("teclado")) return "keyboard";
    if (n.contains("audio") || n.contains("head") || n.contains("pods") || n.contains("buds") || n.contains("auricular")) return "headphones";
    if (n.contains("gamepad") || n.contains("controller") || n.contains("joystick")) return "gamepad";
    if (n.contains("phone")) return "phone";
    if (n.contains("system") || n.startsWith("bat")) return "laptop";
    return "battery";
}

void Batteries::refresh() {
    QVariantList out;
    QDir ps(qEnvironmentVariable("BC_POWER_SUPPLY", "/sys/class/power_supply"));   // variable: pruebas y capturas
    for (const QString &e : ps.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
        const QString d = ps.filePath(e);
        if (readLine(d + "/type") != "Battery") continue;
        const QString cap = readLine(d + "/capacity");
        if (cap.isEmpty()) continue;
        const bool device = readLine(d + "/scope") == "Device";
        QString name = readLine(d + "/model_name");
        if (!device) name = QObject::tr("Este equipo");
        else if (name.isEmpty()) name = e;
        out.append(QVariantMap{{"name", name}, {"percent", cap.toInt()}, {"charging", readLine(d + "/status") == "Charging"},
                               {"kind", device ? kindFor(QString(), name) : QString("laptop")   /* el tipo es siempre «Battery»: no dice qué es */}});
    }
    // Las del equipo se enseñan ya; las de Bluetooth se añaden cuando responda BlueZ
    if (m_devices.isEmpty() && !out.isEmpty()) { m_devices = out; emit changed(); }
    // Bluetooth (BlueZ expone el nivel de batería de auriculares, ratones, etc.). Asíncrono: antes la llamada bloqueaba
    // el hilo de la interfaz hasta 1,5 s cada minuto (tirón visible en todas las animaciones del panel)
    // Sin Bluetooth en el equipo no se pregunta: cada minuto intentaba arrancar el servicio
    if (!BtLive::hardware()) { if (m_devices != out) { m_devices = out; emit changed(); } return; }
    QDBusMessage m = QDBusMessage::createMethodCall("org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects");
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 1500), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, out]() mutable {
        w->deleteLater();
        const QDBusMessage r = w->reply();
    if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty()) {
        const QDBusArgument arg = r.arguments().first().value<QDBusArgument>();
        arg.beginMap();
        while (!arg.atEnd()) {
            QDBusObjectPath path;
            QMap<QString, QVariantMap> ifaces;
            arg.beginMapEntry();
            arg >> path;
            arg.beginMap();
            while (!arg.atEnd()) {
                QString iface; QVariantMap props;
                arg.beginMapEntry(); arg >> iface;
                arg.beginMap();
                while (!arg.atEnd()) { QString k; QDBusVariant v; arg.beginMapEntry(); arg >> k >> v; arg.endMapEntry(); props.insert(k, v.variant()); }
                arg.endMap();
                arg.endMapEntry();
                ifaces.insert(iface, props);
            }
            arg.endMap();
            arg.endMapEntry();
            if (!ifaces.contains("org.bluez.Battery1") || !ifaces.contains("org.bluez.Device1")) continue;
            const QVariantMap dev = ifaces.value("org.bluez.Device1");
            if (!dev.value("Connected").toBool()) continue;
            const QString name = dev.value("Alias", dev.value("Name")).toString();
            out.append(QVariantMap{{"name", name}, {"percent", ifaces.value("org.bluez.Battery1").value("Percentage").toInt()},
                                   {"charging", false}, {"kind", kindFor(dev.value("Icon").toString(), name)}});
        }
        arg.endMap();
    }
    if (out != m_devices) { m_devices = out; emit changed(); }
    });
}

// ---------------------------------------------------------------------------------------------
WidgetHost::WidgetHost(QObject *parent, const QString &dir) : QObject(parent), m_dir(dir) {
    if (m_dir.isEmpty()) m_dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/widgets";
    m_timer.setInterval(30000);
    connect(&m_timer, &QTimer::timeout, this, &WidgetHost::refresh);
    m_timer.start();
    refresh();
}
QVariantMap WidgetHost::parse(const QByteArray &json, const QString &id) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.isEmpty() || o.value("title").toString().isEmpty()) return {};
    QVariantList rows;
    for (const QJsonValue &r : o.value("rows").toArray()) {
        const QJsonObject ro = r.toObject();
        rows.append(QVariantMap{{"label", ro.value("label").toString().left(60)}, {"detail", ro.value("detail").toString().left(80)},
                                {"value", qBound(0.0, ro.value("value").toDouble(-1), 1.0)}, {"hasValue", ro.contains("value")},
                                {"right", ro.value("right").toString().left(40)}});
        if (rows.size() >= 5) break;
    }
    return {{"id", id}, {"title", o.value("title").toString().left(40)}, {"icon", o.value("icon").toString()}, {"rows", rows}};
}
void WidgetHost::refresh() {
    QVariantList out;
    QDir d(m_dir);
    for (const QFileInfo &fi : d.entryInfoList({"*.json"}, QDir::Files, QDir::Name)) {
        if (fi.size() > 65536) continue;
        QFile f(fi.filePath());
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QVariantMap w = parse(f.readAll(), fi.completeBaseName());
        if (!w.isEmpty()) out.append(w);
    }
    if (out != m_widgets) { m_widgets = out; emit changed(); }
}

// ---------------------------------------------------------------------------------------------
#include <QProcess>
#include <QLocalSocket>
#include <QNetworkInterface>
#include <cstring>
#include <QCoreApplication>
#include "bclocale.h"
#include "sysmonitor.h"
#include <QLocale>
#include <cmath>
QuickTools::QuickTools(QObject *parent) : QObject(parent) {
    m_media = {{"available", false}, {"playing", false}, {"title", ""}, {"artist", ""}};
    m_mediaTimer.setInterval(3000);
    connect(&m_mediaTimer, &QTimer::timeout, this, &QuickTools::refreshMedia);
    m_winTimer.setSingleShot(true);
    m_winTimer.setInterval(40);
    connect(&m_winTimer, &QTimer::timeout, this, &QuickTools::pollWindow);
    m_fastTimer.setInterval(16);
    connect(&m_fastTimer, &QTimer::timeout, this, [this] {
        const QPoint before = m_winPos;
        pollWindow();
        // Parada: ~1,5 s sin moverse (la ventana se soltó o el puntero está quieto)
        if (m_winPos == before) { if (++m_still > 90) m_fastTimer.stop(); } else m_still = 0;
    });
}
void QuickTools::run(const QString &prog, const QStringList &args, std::function<void(int, const QString &)> done, int timeoutMs) {
    const QString exe = QStandardPaths::findExecutable(prog);
    if (exe.isEmpty()) { done(-1, QString()); return; }
    ++m_busy; emit busyChanged();
    // En un hilo aparte (lanzar un proceso duplica el panel entero: en el hilo de la interfaz costaba fotogramas)
    static QThreadPool *pool = [] { auto *tp = new QThreadPool(QCoreApplication::instance()); tp->setMaxThreadCount(3); return tp; }();
    QPointer<QuickTools> self(this);
    pool->start([self, exe, args, done, timeoutMs] {
        QProcess p;
        p.start(exe, args);
        int code = -1;
        QString out;
        if (p.waitForStarted(3000)) {
            if (p.waitForFinished(timeoutMs)) { code = p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1; out = QString::fromUtf8(p.readAllStandardOutput()); }
            else { p.kill(); p.waitForFinished(1000); }
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, done, code, out] {
            if (!self) return;
            done(code, out);
            --self->m_busy; emit self->busyChanged();
        }, Qt::QueuedConnection);
    });
}
QVariantList QuickTools::parseWifi(const QString &t) {
    QVariantList out; QStringList seen;
    for (const QString &line : t.split('\n', Qt::SkipEmptyParts)) {
        // IN-USE:SIGNAL:SECURITY:SSID (los «:» del SSID vienen escapados como «\:»)
        QStringList f; QString cur; bool esc = false;
        for (QChar c : line) { if (esc) { cur += c; esc = false; } else if (c == '\\') esc = true; else if (c == ':') { f << cur; cur.clear(); } else cur += c; }
        f << cur;
        if (f.size() < 4 || f[3].isEmpty() || seen.contains(f[3])) continue;
        seen << f[3];
        out.append(QVariantMap{{"ssid", f[3]}, {"signal", f[1].toInt()}, {"secure", !f[2].isEmpty() && f[2] != "--"}, {"active", f[0] == "*"}});
    }
    return out;
}
void QuickTools::look() { ++m_busy; emit busyChanged(); QTimer::singleShot(4000, this, [this] { --m_busy; emit busyChanged(); }); }
void QuickTools::scanWifi() {
    NetLive *n = NetLive::instance();
    if (n->live()) {
        // La lista sale al momento y se completa sola según responden las redes
        auto put = [this, n] { const QVariantList l = NetLive::networks(n->objects()); if (l != m_networks) { m_networks = l; emit networksChanged(); } };
        if (!m_wifiSeen) { m_wifiSeen = true; connect(n, &NetLive::changed, this, put); }
        put(); n->scan(); look();
        return;
    }
    run("nmcli", {"-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "dev", "wifi", "list", "--rescan", "auto"}, [this](int code, const QString &o) {
        const QVariantList n = code == 0 ? parseWifi(o) : QVariantList();
        if (n != m_networks) { m_networks = n; emit networksChanged(); }
    });
}
void QuickTools::connectWifi(const QString &ssid, const QString &pw) {
    // Un perfil guardado con una contraseña mala (intento anterior fallido) hace fallar «dev wifi connect» una y otra
    // vez: con contraseña nueva se borra antes; si el intento falla, también, para que el siguiente empiece limpio.
    auto attempt = [this, ssid, pw] {
        // Conectar con WPA y obtener IP puede pasar de 20 s: nmcli espera hasta 40 s y aquí 50 (antes se cortaba a los 20,
        // se daba por fallida una conexión que iba bien y se borraba su perfil)
        QStringList a{"--wait", "40", "dev", "wifi", "connect", ssid};
        if (!pw.isEmpty()) a << "password" << pw;
        run("nmcli", a, [this, ssid](int code, const QString &) {
            // Solo se borra el perfil si nmcli dijo que falló (código 4: activación fallida o secretos incorrectos)
            if (code > 0) QProcess::startDetached("nmcli", {"connection", "delete", "id", ssid});
            emit wifiResult(code == 0, ssid);
            scanWifi();
        }, 50000);
    };
    if (pw.isEmpty()) attempt();
    else run("nmcli", {"connection", "delete", "id", ssid}, [attempt](int, const QString &) { attempt(); });
}
QVariantList QuickTools::parseBluetooth(const QString &devs, const QString &conn) {
    QVariantList out;
    for (const QString &line : devs.split('\n', Qt::SkipEmptyParts)) {
        if (!line.startsWith("Device ")) continue;
        const QString mac = line.section(' ', 1, 1), name = line.section(' ', 2);
        out.append(QVariantMap{{"mac", mac}, {"name", name}, {"connected", conn.contains(mac)}});
    }
    return out;
}
QVariantList QuickTools::parseSinks(const QByteArray &json, const QString &def) {
    QVariantList out;
    for (const QJsonValue &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject();
        const QString id = o.value("name").toString();
        if (id.isEmpty()) continue;
        const QString what = (id + ' ' + o.value("active_port").toString() + ' ' + o.value("properties").toObject().value("device.form_factor").toString()).toLower();
        const QString icon = what.contains("head") ? "audio-headphones-symbolic" : what.contains("hdmi") || what.contains("displayport") ? "video-display-symbolic" : "audio-volume-high-symbolic";
        const QString name = o.value("description").toString();
        out.append(QVariantMap{{"id", id}, {"name", name.isEmpty() ? id : name}, {"icon", icon}, {"active", id == def}});
    }
    return out;
}
void QuickTools::scanAudio() {
    // Se escucha siempre: al abrir Ajustes la conexión aún no está lista, y sin esto se quedaba con lo que dijo pactl
    PulseLive *p = PulseLive::instance();
    auto put = [this, p] {
        if (!p->live() || (p->outputs() == m_audio && p->apps() == m_audioApps)) return;
        m_audio = p->outputs(); m_audioApps = p->apps(); emit audioChanged();
    };
    if (!m_audioSeen) { m_audioSeen = true; connect(p, &PulseLive::changed, this, put); }
    if (p->live()) { put(); return; }
    run("pactl", {"get-default-sink"}, [this](int, const QString &d) {
        run("pactl", {"-f", "json", "list", "sinks"}, [this, d](int, const QString &o) {
            const QVariantList l = parseSinks(o.toUtf8(), d.trimmed());
            if (l != m_audio) { m_audio = l; emit audioChanged(); }
        });
    });
}
void QuickTools::setAudioOutput(const QString &id) {
    if (id.isEmpty() || id.startsWith('-')) return;
    if (PulseLive::instance()->live()) { PulseLive::instance()->setOutput(id); return; }
    run("pactl", {"set-default-sink", id}, [this](int, const QString &) { scanAudio(); });
}
void QuickTools::setAppVolume(const QString &id, double v) { PulseLive::instance()->setAppVolume(id, v); }
void QuickTools::toggleAppMute(const QString &id) { PulseLive::instance()->toggleAppMute(id); }
void QuickTools::scanBluetooth() {
    BtLive *b = BtLive::hardware() ? BtLive::instance() : nullptr;
    if (b && b->live()) {
        auto put = [this, b] { const QVariantList l = BtLive::devices(b->objects()); if (l != m_bt) { m_bt = l; emit btChanged(); } };
        if (!m_btSeen) { m_btSeen = true; connect(b, &BtLive::changed, this, put); }
        put(); b->scan(); look();
        return;
    }
    run("bluetoothctl", {"devices"}, [this](int, const QString &all) {
        run("bluetoothctl", {"devices", "Connected"}, [this, all](int, const QString &c) {
            const QVariantList l = parseBluetooth(all, c);
            if (l != m_bt) { m_bt = l; emit btChanged(); }
        });
    });
    run("bluetoothctl", {"--timeout", "6", "scan", "on"}, [this](int, const QString &) {
        run("bluetoothctl", {"devices"}, [this](int, const QString &all) {
            run("bluetoothctl", {"devices", "Connected"}, [this, all](int, const QString &c) {
                const QVariantList l = parseBluetooth(all, c);
                if (l != m_bt) { m_bt = l; emit btChanged(); }
            });
        });
    });
}
void QuickTools::toggleBluetoothDevice(const QString &mac, bool on) {
    static const QRegularExpression ok("^[0-9A-Fa-f:]{17}$");
    if (!ok.match(mac).hasMatch()) return;
    if (BtLive::hardware() && BtLive::instance()->live() && BtLive::instance()->connectDevice(mac, on, {})) return;
    if (on) run("bluetoothctl", {"pair", mac}, [this, mac](int, const QString &) {
        run("bluetoothctl", {"trust", mac}, [this, mac](int, const QString &) { run("bluetoothctl", {"connect", mac}, [this](int, const QString &) { scanBluetooth(); }); });
    });
    else run("bluetoothctl", {"disconnect", mac}, [this](int, const QString &) { scanBluetooth(); });
}
void QuickTools::setActive(bool on) {
    if (on == m_active) return;
    m_active = on;
    MediaLive *l = MediaLive::instance();
    if (on) {
        refreshMedia();
        if (l->live()) connect(l, &MediaLive::changed, this, &QuickTools::refreshMedia, Qt::UniqueConnection); else m_mediaTimer.start();
    } else { m_mediaTimer.stop(); disconnect(l, &MediaLive::changed, this, nullptr); }
    emit activeChanged();
}
void QuickTools::refreshMedia() {
    if (MediaLive::instance()->live()) {
        const QVariantMap m = MediaLive::instance()->media();
        if (m != m_media) { m_media = m; emit mediaChanged(); }
        return;
    }
    run("playerctl", {"metadata", "--format", "{{status}}\t{{title}}\t{{artist}}\t{{mpris:artUrl}}"}, [this](int code, const QString &o) {
        QVariantMap m{{"available", false}, {"playing", false}, {"title", ""}, {"artist", ""}};
        if (code == 0) {
            const QStringList f = o.trimmed().split('\t');
            if (f.size() >= 2 && !f[1].isEmpty()) m = {{"available", true}, {"playing", f[0] == "Playing"}, {"title", f[1]}, {"artist", f.value(2)}, {"art", f.value(3)}};
        }
        if (m != m_media) { m_media = m; emit mediaChanged(); }
    });
}
void QuickTools::mediaCommand(const QString &cmd) {
    if (!QStringList{"play-pause", "next", "previous"}.contains(cmd)) return;
    if (MediaLive::instance()->live()) { MediaLive::instance()->command(cmd); return; }
    run("playerctl", {cmd}, [this](int, const QString &) { refreshMedia(); });
}

QString QuickTools::mini(const QString &path, const QString &tint) {
    if (path.isEmpty()) return {};
    // La fecha va en la dirección: si el archivo cambia, la imagen también. Lo de dentro del programa cambia con él
    const qint64 when = path.startsWith(':') ? qint64(1) : QFileInfo(path).lastModified().toMSecsSinceEpoch();
    return QStringLiteral("image://mini/%1/%2").arg(when, 0, 36).arg(QString::fromLatin1(path.toUtf8().toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)))
        + (tint.isEmpty() ? QString() : "/" + QString(tint).remove('#').toLower());
}

// Índice de nombres en un hilo propio de prioridad baja: buscar no recorre las carpetas
struct QuickTools::FileSearch {
    FileIndex index{QDir::homePath()};
    QThreadPool pool;
    QElapsedTimer age;                       // desde la última puesta al día (solo se toca en el hilo)
    FileSearch() { pool.setMaxThreadCount(1); pool.setExpiryTimeout(-1); pool.start([] { setpriority(PRIO_PROCESS, id_t(syscall(SYS_gettid)), 10); }); }
    ~FileSearch() { index.cancel(); pool.clear(); pool.waitForDone(); }
};
QuickTools::~QuickTools() = default;
void QuickTools::warmFiles() { searchFiles(QString()); }
void QuickTools::searchFiles(const QString &text, bool fresh) {
    if (!m_search) m_search = std::make_unique<FileSearch>();
    FileSearch *fs = m_search.get();
    const QString t = text.trimmed();
    const int seq = ++m_searchSeq;
    fs->pool.clear();                        // las que esperaban ya no hacen falta
    if (t.size() < 2 && !m_files.isEmpty()) { m_files.clear(); emit filesChanged(); }
    fs->pool.start([this, fs, t, seq, fresh] {
        // «done»: ya se ha mirado todo, y si no hay nada es que no lo hay
        const auto answer = [&](bool done) {
            if (t.size() < 2) return;
            const QString home = QDir::homePath();
            QVariantList out;
            for (const FileIndex::Hit &h : fs->index.search(t)) {
                const int cut = h.path.lastIndexOf('/');
                const QString dir = h.path.left(cut);
                out.append(QVariantMap{{"path", h.path}, {"name", h.path.mid(cut + 1)}, {"dir", h.dir}, {"kind", h.dir ? QStringLiteral("carpeta") : FileBrowser::kindFor(QFileInfo(h.path))}, {"parent", dir.startsWith(home) ? "~" + dir.mid(home.size()) : dir}});
            }
            QMetaObject::invokeMethod(this, [this, out, seq, t, done] { const QString q = done || !out.isEmpty() ? t : m_fileQuery; if (seq == m_searchSeq && (out != m_files || q != m_fileQuery)) { m_files = out; m_fileQuery = q; emit filesChanged(); } }, Qt::QueuedConnection);
        };
        const bool old = fresh || !fs->age.isValid() || fs->age.elapsed() > 2000;
        if (fs->index.folders() > 0 && !fresh) answer(!old);                   // al momento, con lo que ya se sabe…
        if (old) {                                                   // …y otra vez cuando se ha mirado el disco
            fs->index.refresh();
            fs->age.start();
            answer(true);
        }
    });
}

// Evaluador seguro de expresiones aritméticas (sin JavaScript eval): + - * / % ^ ( ) y coma decimal
namespace {
struct Calc {
    QString s; int i = 0; bool ok = true;
    QChar peek() { while (i < s.size() && s[i].isSpace()) ++i; return i < s.size() ? s[i] : QChar(); }
    double expr() { double v = term(); for (;;) { QChar c = peek(); if (c == '+') { ++i; v += term(); } else if (c == '-') { ++i; v -= term(); } else return v; } }
    double term() { double v = power(); for (;;) { QChar c = peek();
        if (c == '*' || c == QChar(0xD7)) { ++i; v *= power(); } else if (c == '/' || c == QChar(0xF7)) { ++i; double d = power(); if (d == 0) ok = false; else v /= d; }
        else if (c == '%') { ++i; double d = power(); if (d == 0) ok = false; else v = std::fmod(v, d); } else return v; } }
    double power() { double b = unary(); if (peek() == '^') { ++i; return std::pow(b, power()); } return b; }
    double unary() { if (peek() == '-') { ++i; return -unary(); } if (peek() == '+') { ++i; return unary(); } return atom(); }
    double atom() {
        if (peek() == '(') { ++i; double v = expr(); if (peek() == ')') ++i; else ok = false; return v; }
        const int st = i; while (i < s.size() && (s[i].isDigit() || s[i] == '.' || s[i] == ',')) ++i;
        if (st == i) { ok = false; return 0; }
        bool k; double v = s.mid(st, i - st).replace(',', '.').toDouble(&k); if (!k) ok = false; return v;
    }
};
}
QString QuickTools::calculate(const QString &e) {
    static const QRegularExpression allowed(R"(^[0-9\s\.,+\-*/%^()×÷]+$)"), hasOp(R"([+\-*/%^×÷])");
    if (!allowed.match(e).hasMatch() || !hasOp.match(e).hasMatch()) return {};
    Calc c{e};
    const double v = c.expr();
    if (!c.ok || c.peek() != QChar() || std::isnan(v) || std::isinf(v)) return {};
    return bcLocale().toString(v, 'g', 12);
}
void QuickTools::open(const QString &path) { QProcess::startDetached("xdg-open", {path}); }

#include <QSettings>
void SoundPlayer::play(const QString &name) {
    static const QRegularExpression ok("^[a-z-]{1,24}$");
    if (!ok.match(name).hasMatch()) return;
    if (!QSettings("BC-OS", "bc-shell").value("sonidos", true).toBool()) return;
    const QString f = "/usr/share/sounds/bc/" + name + ".wav";
    if (!QFileInfo::exists(f)) return;
    for (const char *p : {"pw-play", "paplay", "aplay"}) {
        const QString exe = QStandardPaths::findExecutable(p);
        if (!exe.isEmpty()) { QProcess::startDetached(exe, QStringList{(QString(p) == "aplay" ? "-q" : "--volume=0.6"), f}); return; }
    }
}

QString QuickTools::captureDir() { return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/bc-captures"; }
QString QuickTools::minShotPath() const {
    QDir().mkpath(captureDir());
    return captureDir() + QString("/min-%1.png").arg(QCoreApplication::applicationPid());
}
QString QuickTools::minShot(int pid) const {
    const QString p = captureDir() + QString("/min-%1.png").arg(pid);
    return pid > 0 && QFileInfo::exists(p) ? p : QString();
}
void QuickTools::forgetShot(const QString &path) const {
    const QFileInfo fi(path);
    if (fi.isFile() && !fi.isSymLink() && fi.absolutePath() == QDir::cleanPath(captureDir())) QFile::remove(path);
}
void QuickTools::capture(const QString &tag, const QString &geom, double scale) {
    static const QRegularExpression g(R"(^-?\d+,-?\d+ \d+x\d+$)"), t(R"(^[a-z0-9-]{1,32}$)");
    if (!t.match(tag).hasMatch() || (!geom.isEmpty() && !g.match(geom).hasMatch())) { emit captured(tag, QString(), false); return; }
    const QString dir = captureDir();
    QDir().mkpath(dir);
    const QString path = dir + "/" + tag + ".ppm";      // PPM: sin compresión, lo más rápido de escribir y leer
    // A escala 1 (tamaño lógico): en pantallas ×2 son 4 veces menos píxeles que capturar, escribir y leer, y el genio
    // y las miniaturas no necesitan más
    QStringList a{"-t", "ppm", "-s", QString::number(qBound(0.05, scale, 1.0), 'g', 3)};
    if (!geom.isEmpty()) a << "-g" << geom;
    a << path;
    run("grim", a, [this, tag, path](int code, const QString &) { emit captured(tag, path, code == 0); });
}
void QuickTools::captureWindow(const QString &tag, const QString &handle) {
    static const QRegularExpression h(R"(^[0-9A-Za-z-]{1,64}$)"), t(R"(^[a-z0-9-]{1,32}$)");
    if (!t.match(tag).hasMatch() || !h.match(handle).hasMatch()) { emit captured(tag, QString(), false); return; }
    QDir().mkpath(captureDir());
    const QString path = captureDir() + "/" + tag + ".ppm";
    run("grim", {"-t", "ppm", "-s", "1", "-T", handle, path}, [this, tag, path](int code, const QString &) { emit captured(tag, path, code == 0); });
}

// ---------------------------------------------------------------------------------------------
#include <csignal>
#include <pwd.h>
#include <unistd.h>
Processes::Processes(QObject *parent) : QObject(parent) {
    m_timer.setInterval(2000);
    connect(&m_timer, &QTimer::timeout, this, &Processes::refresh);
}
void Processes::setActive(bool on) {
    if (on == m_timer.isActive()) return;
    if (on) { refresh(); m_timer.start(); } else m_timer.stop();
    emit activeChanged();
}
static QString userName(uint uid) {
    static QHash<uint, QString> cache;
    if (cache.contains(uid)) return cache.value(uid);
    const passwd *pw = getpwuid(uid);
    return cache[uid] = pw ? QString::fromLocal8Bit(pw->pw_name) : QString::number(uid);
}
void Processes::nameSelf(const QString &name) { prctl(PR_SET_NAME, name.left(15).toLatin1().constData()); }
QString Processes::title(const QString &comm) {
    static const QHash<QString, const char *> t{{"bc-shell", QT_TR_NOOP("Escritorio")}, {"bc-espera", QT_TR_NOOP("Escritorio (siguiente app)")}, {"bc-files", QT_TR_NOOP("Archivos")}, {"bc-monitor", QT_TR_NOOP("Monitor de Actividad")},
        {"bc-settings", QT_TR_NOOP("Ajustes del Sistema")}, {"bc-store", QT_TR_NOOP("Tienda")}, {"bc-calculator", QT_TR_NOOP("Calculadora")}, {"bc-notes", QT_TR_NOOP("Notas")}, {"bc-preview", QT_TR_NOOP("Vista previa")},
        {"bc-reminders", QT_TR_NOOP("Recordatorios")}, {"bc-calendar", QT_TR_NOOP("Calendario")}, {"bc-music", QT_TR_NOOP("Música")}, {"bc-photos", QT_TR_NOOP("Fotos")}, {"bc-backup", QT_TR_NOOP("Copias de seguridad")},
        {"bc-passwords", QT_TR_NOOP("Contraseñas")}, {"bc-camera", QT_TR_NOOP("Cámara")}, {"bc-mail", QT_TR_NOOP("Correo")}, {"bc-contacts", QT_TR_NOOP("Contactos")}, {"bc-clock", QT_TR_NOOP("Reloj")},
        {"bc-chooser", QT_TR_NOOP("Abrir y guardar")}, {"bc-portal", QT_TR_NOOP("Abrir y guardar (servicio)")}, {"bc-installer", QT_TR_NOOP("Instalar BC OS")}, {"bc-terminal-app", QT_TR_NOOP("Terminal")}};
    const char *n = t.value(comm); return n ? tr(n) : comm;
}
void Processes::refresh() {
    // Totales de CPU (para % de usuario/sistema y para repartir entre procesos)
    QFile st("/proc/stat");
    qulonglong total = 0, user = 0, sys = 0;
    if (st.open(QIODevice::ReadOnly)) {
        const QList<QByteArray> f = st.readLine().simplified().split(' ');
        for (int i = 1; i < f.size(); ++i) total += f[i].toULongLong();
        if (f.size() > 4) { user = f[1].toULongLong() + f[2].toULongLong(); sys = f[3].toULongLong(); }
    }
    const qulonglong dTotal = total - m_prevTotal;
    if (m_prevTotal && dTotal) { m_userCpu = 100.0 * (user - m_prevUser) / dTotal; m_sysCpu = 100.0 * (sys - m_prevSys) / dTotal; }
    const long hz = sysconf(_SC_CLK_TCK) > 0 ? sysconf(_SC_CLK_TCK) : 100;
    const long page = sysconf(_SC_PAGESIZE) > 0 ? sysconf(_SC_PAGESIZE) : 4096;
    const int ncpu = qMax(1, int(sysconf(_SC_NPROCESSORS_ONLN)));
    const uint me = getuid();
    QHash<int, qulonglong> ticks;
    QVariantList all;
    int threads = 0;
    const QDir proc("/proc");
    for (const QString &e : proc.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        bool ok = false; const int pid = e.toInt(&ok);
        if (!ok) continue;
        QFile f("/proc/" + e + "/stat");
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QByteArray s = f.readAll();
        const int l = s.indexOf('('), r = s.lastIndexOf(')');
        if (l < 0 || r < 0) continue;
        const QString comm = QString::fromUtf8(s.mid(l + 1, r - l - 1));
        const QList<QByteArray> rest = s.mid(r + 2).split(' ');
        if (rest.size() < 22) continue;
        if (pid == 2 || rest[1].toInt() == 2) continue;   // hilos del núcleo: macOS tampoco los lista
        const qulonglong t = rest[11].toULongLong() + rest[12].toULongLong();   // utime + stime
        const int nth = rest[17].toInt();
        const qlonglong rss = rest[21].toLongLong() * page;
        ticks[pid] = t;
        threads += nth;
        double cpu = 0;
        if (m_prevTotal && dTotal && m_prevTicks.contains(pid)) cpu = 100.0 * ncpu * (t - m_prevTicks.value(pid)) / dTotal;
        const uint uid = QFileInfo("/proc/" + e).ownerId();
        // Nombre legible: el de la orden si comm está truncado (15 caracteres)
        QString name = comm;
        if (name.size() >= 15) { QFile c("/proc/" + e + "/cmdline"); if (c.open(QIODevice::ReadOnly)) { const QString a0 = QString::fromLocal8Bit(c.readAll().split('\0').value(0)); if (!a0.isEmpty()) name = a0.section('/', -1); } }
        name = title(name);
        const qulonglong secs = t / hz;
        all.append(QVariantMap{{"pid", pid}, {"name", name}, {"cpu", qRound(cpu * 10) / 10.0},
                               {"cpuTime", QString("%1:%2").arg(secs / 60).arg(secs % 60, 2, 10, QChar('0')) + bcLocale().decimalPoint() + QString("%1").arg((t % hz) * 100 / hz, 2, 10, QChar('0'))}, {"ticks", t},
                               {"mem", rss}, {"memText", SysMonitor::formatBytes(rss)}, {"threads", nth},
                               {"user", userName(uid)}, {"mine", uid == me}});
    }
    m_prevTicks = ticks; m_prevTotal = total; m_prevUser = user; m_prevSys = sys;
    m_all = all; m_threads = threads;
    rebuild();
}
void Processes::rebuild() {
    QVariantList l;
    for (const QVariant &v : std::as_const(m_all))
        if (m_filter.isEmpty() || v.toMap().value("name").toString().contains(m_filter, Qt::CaseInsensitive)) l << v;
    const QString k = m_sort;
    // De más a menos (los nombres, de la A a la Z); al revés con el segundo clic en la columna. A igualdad, por PID: las
    // filas no se barajan en cada lectura
    std::sort(l.begin(), l.end(), [&k, this](const QVariant &a, const QVariant &b) {
        QVariantMap x = a.toMap(), y = b.toMap();
        if (m_reverse) x.swap(y);
        const auto tie = [&] { return x.value("pid").toInt() < y.value("pid").toInt(); };
        if (k == "user") { const int c = x.value("user").toString().compare(y.value("user").toString(), Qt::CaseInsensitive); return c ? c < 0 : tie(); }
        if (k == "name") { const int c = x.value("name").toString().compare(y.value("name").toString(), Qt::CaseInsensitive); return c ? c < 0 : tie(); }
        if (k == "pid") return x.value("pid").toInt() < y.value("pid").toInt();
        const QString q = k == "mem" || k == "threads" ? k : k == "cpuTime" ? QStringLiteral("ticks") : QStringLiteral("cpu");
        const double p = x.value(q).toDouble(), r = y.value(q).toDouble();
        return p != r ? p > r : tie();
    });
    m_list = l.mid(0, 300);
    emit changed();
}
bool Processes::quit(int pid, bool force) {
    if (pid <= 1 || QFileInfo("/proc/" + QString::number(pid)).ownerId() != getuid()) return false;
    return ::kill(pid, force ? SIGKILL : SIGTERM) == 0;
}

#include "appindex.h"
bool QuickTools::folderHasItems(const QString &path) {
    if (path.isEmpty() || path.startsWith("/run/user/")) return false;     // carpetas de red: no se esperan
    DIR *d = opendir(QFile::encodeName(path).constData());
    if (!d) return false;
    bool any = false;
    while (const dirent *e = readdir(d)) if (e->d_name[0] != '.') { any = true; break; }   // basta el primero
    closedir(d);
    return any;
}
QString QuickTools::fileEmblem(const QString &path) {
    if (path.isEmpty()) return {};
    const QFileInfo fi(path);
    if (fi.isSymLink()) return QStringLiteral("alias");
    if (fi.exists() && !fi.isWritable()) return QStringLiteral("lock");
    return {};
}
QString QuickTools::iconPath(const QString &name) {
    static const QRegularExpression ok("^[A-Za-z0-9._-]{1,80}$");
    if (!ok.match(name).hasMatch()) return {};
    // Apps primero; luego lugares, tipos de archivo y dispositivos del tema tipo macOS (carpetas azules, documentos…)
    const QString a = AppIndex::resolveIcon(name);
    if (!a.isEmpty()) return a;
    static const QString base = qEnvironmentVariable("BC_ICON_THEME_DIR", "/usr/share/icons/MacOS-Like-Dark");
    return AppIndex::resolveIcon(name, {base + "/places/scalable", base + "/mimes/scalable", base + "/devices/scalable",
                                        "/usr/share/icons/Qogir/scalable/places", "/usr/share/icons/Qogir/scalable/mimetypes"});
}

// ---------------------------------------------------------------------------------------------
NotesStore::NotesStore(QObject *parent, const QString &dir) : QObject(parent), m_dir(dir) {
    if (m_dir.isEmpty()) m_dir = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/notas";
    reload();
}
static bool validNoteId(const QString &id) { static const QRegularExpression re("^[0-9]{6,20}$"); return re.match(id).hasMatch(); }
QString NotesStore::path(const QString &id) const {
    if (!validNoteId(id)) return {};
    if (QFileInfo::exists(m_dir + "/" + id + ".txt")) return m_dir + "/" + id + ".txt";
    if (QFileInfo::exists(m_dir + "/.eliminadas/" + id + ".txt")) return m_dir + "/.eliminadas/" + id + ".txt";
    return m_dir + "/" + id + ".txt";
}
QVariantList NotesStore::scan(const QString &dir) const {
    QVariantList out;
    const QLocale es = bcLocale();
    for (const QFileInfo &fi : QDir(dir).entryInfoList({"*.txt"}, QDir::Files, QDir::Time)) {
        QFile f(fi.filePath());
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QString t = QString::fromUtf8(f.read(2000));
        const QStringList lines = t.split('\n');
        QString title = lines.value(0).trimmed(); if (title.isEmpty()) title = QObject::tr("Nota nueva");
        QString snippet; for (int i = 1; i < lines.size() && snippet.isEmpty(); ++i) snippet = lines[i].trimmed();
        const QDateTime m = fi.lastModified();
        // Como Notas de macOS: hoy la hora, ayer «Ayer», esta semana el día, y si no la fecha corta
        const qint64 ago = m.date().daysTo(QDate::currentDate());
        QString date;
        if (ago == 0) date = bcHour(m.time());
        else if (ago == 1) date = QObject::tr("Ayer");
        else if (ago > 1 && ago < 7) { date = es.toString(m.date(), "dddd"); date[0] = date[0].toUpper(); }
        else date = es.toString(m.date(), "d/M/yy");
        out.append(QVariantMap{{"id", fi.completeBaseName()}, {"title", title.left(80)}, {"snippet", snippet.left(80)}, {"date", date}, {"hour", ago == 0 ? m.time().toString("HH:mm") : QString()}, {"modified", m}});
    }
    return out;
}
void NotesStore::reload() { m_notes = scan(m_dir); m_deleted = scan(m_dir + "/.eliminadas"); emit changed(); }
QString NotesStore::create() {
    QDir().mkpath(m_dir);
    const QString id = QString::number(QDateTime::currentMSecsSinceEpoch());
    QFile f(m_dir + "/" + id + ".txt");
    if (f.open(QIODevice::WriteOnly)) f.close();
    reload();
    return id;
}
QString NotesStore::text(const QString &id) const {
    const QString p = path(id);
    if (p.isEmpty()) return {};   // nombre de nota no válido (archivo puesto a mano): no se abre nada
    QFile f(p);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString();
}
void NotesStore::save(const QString &id, const QString &t) {
    const QString p = path(id);
    if (p.isEmpty()) return;
    QDir().mkpath(QFileInfo(p).absolutePath());
    QSaveFile f(p);
    if (f.open(QIODevice::WriteOnly)) { f.write(t.toUtf8()); f.commit(); }
    reload();
}
void NotesStore::remove(const QString &id) {
    const QString p = path(id);
    if (p.isEmpty()) return;
    if (p.contains("/.eliminadas/")) QFile::remove(p);
    else { QDir().mkpath(m_dir + "/.eliminadas"); QFile::rename(p, m_dir + "/.eliminadas/" + id + ".txt"); }
    reload();
}
void NotesStore::restore(const QString &id) {
    if (!validNoteId(id)) return;
    QFile::rename(m_dir + "/.eliminadas/" + id + ".txt", m_dir + "/" + id + ".txt");
    reload();
}

void QuickTools::listDisplayModes() {
    run("bc-display", {"list"}, [this](int code, const QString &o) {
        const QStringList m = code == 0 ? o.split('\n', Qt::SkipEmptyParts) : QStringList();
        if (m != m_modes) { m_modes = m; emit displayModesChanged(); }
    });
    run("bc-display", {"hz"}, [this](int code, const QString &o) {
        const QStringList r = code == 0 ? o.split('\n', Qt::SkipEmptyParts) : QStringList();
        if (r != m_rates) { m_rates = r; emit displayModesChanged(); }
    });
}
void QuickTools::setRefreshRate(const QString &hz) {
    static const QRegularExpression ok("^[0-9]{2,3}$");
    if (hz == "auto" || ok.match(hz).hasMatch()) run("bc-display", {"hz-set", hz}, [](int, const QString &) {});
}
void QuickTools::setUiScale(const QString &s) {
    // 1–3 con hasta 3 decimales (los MacBook usan escalas como 1.741) o «auto»
    static const QRegularExpression ok("^(auto|[1-3](\\.[0-9]{1,3})?)$");
    if (ok.match(s).hasMatch()) run("bc-display", {"escala", s}, [](int, const QString &) {});
}
QString QuickTools::savedUiScale() const {
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/escala");
    const QString v = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    static const QRegularExpression ok("^[1-3](\\.[0-9]{1,3})?$");
    return ok.match(v).hasMatch() ? v : QStringLiteral("auto");
}
QString QuickTools::savedRefreshRate() const {
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/frecuencia");
    if (!f.open(QIODevice::ReadOnly)) return QStringLiteral("auto");
    const QString v = QString::fromUtf8(f.readAll()).trimmed();
    static const QRegularExpression ok("^[0-9]{2,3}$");
    return ok.match(v).hasMatch() ? v : QStringLiteral("auto");
}
void QuickTools::setDisplayMode(const QString &mode) {
    static const QRegularExpression ok("^[0-9]{3,5}x[0-9]{3,5}$");
    if (mode == "auto") run("bc-display", {"auto", "olvidar"}, [](int, const QString &) {});
    else if (ok.match(mode).hasMatch()) run("bc-display", {"set", mode}, [](int, const QString &) {});
}
static QString kbFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/keyboard-layout"; }
QString QuickTools::keyboardLayout() {
    QFile f(kbFile());
    const QString v = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    return v.isEmpty() ? QStringLiteral("es") : v;
}
bool QuickTools::setKeyboardLayout(const QString &code) {
    static const QStringList ok{"es", "us", "gb", "fr", "de", "it", "pt", "latam"};
    if (!ok.contains(code)) return false;
    QDir().mkpath(QFileInfo(kbFile()).absolutePath());
    QSaveFile f(kbFile());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(code.toUtf8() + "\n"); f.commit();
    QProcess::startDetached("swaymsg", {"input type:keyboard xkb_layout " + code});
    QProcess::startDetached("bc-wm-mode", {"init"});
    return true;
}

static QString dataFile(const QString &name) {
    static const QRegularExpression ok("^[a-z][a-z-]{0,30}$");
    return ok.match(name).hasMatch() ? QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/" + name + ".json" : QString();
}
QStringList QuickTools::recentPhotos(int max) {
    QList<QPair<qint64, QString>> l;
    const auto scan = [&l](const QDir &d) {
        for (const QFileInfo &f : d.entryInfoList({"*.jpg", "*.jpeg", "*.png", "*.webp"}, QDir::Files | QDir::Readable, QDir::Time).mid(0, 200))
            if (f.size() > 20000) l.append({f.lastModified().toMSecsSinceEpoch(), f.filePath()});
    };
    const QDir top(QStandardPaths::writableLocation(QStandardPaths::PicturesLocation));
    if (top.path() == QDir::homePath()) return {};
    scan(top);
    for (const QString &s : top.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Time).mid(0, 30)) scan(QDir(top.filePath(s)));
    std::sort(l.begin(), l.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QStringList out;
    for (const auto &p : l) { if (out.size() >= max) break; out.append(p.second); }
    return out;
}
QString QuickTools::readData(const QString &name) {
    QFile f(dataFile(name));
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.read(4 * 1024 * 1024)) : QString();
}
bool QuickTools::writeData(const QString &name, const QString &json) {
    const QString p = dataFile(name);
    if (p.isEmpty() || json.size() > 4 * 1024 * 1024) return false;
    QDir().mkpath(QFileInfo(p).absolutePath());
    QSaveFile f(p);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(json.toUtf8());
    return f.commit();
}

// La posición se mira cuando sway avisa de un cambio en alguna ventana (antes, cada 1,5 s aunque no pasara nada), al
// cambiar de tamaño y mientras se arrastra (followWindowMove)
QRegion QuickTools::hitRegion(const QSize &z, int sh) {
    if (sh <= 0) return {};
    const QRect f = QRect(QPoint(0, 0), z).adjusted(sh, sh, -sh, -sh);
    const int side = 6, out = qMin(sh, 12), box = 22 + out;       // las medidas de «Edge» en AppWindow.qml
    QRegion r(f.adjusted(-side, -side, side, side));
    for (const int x : {f.left() - out, f.right() + 1 + out - box}) for (const int y : {f.top() - out, f.bottom() + 1 + out - box}) r += QRect(x, y, box, box);
    return r;
}
QSize QuickTools::room() const {
    const QString sway = qEnvironmentVariable("SWAYSOCK"), sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE"); const bool hypr = !sig.isEmpty();
    if (sway.isEmpty() && !hypr) return {};
    QString path = sway;
    if (hypr) { path = qEnvironmentVariable("XDG_RUNTIME_DIR") + "/hypr/" + sig + "/.socket.sock"; if (!QFileInfo::exists(path)) path = "/tmp/hypr/" + sig + "/.socket.sock"; }
    QLocalSocket s; s.connectToServer(path); if (!s.waitForConnected(100)) return {};
    QByteArray in;
    if (hypr) { s.write("j/monitors"); s.flush(); while (s.waitForReadyRead(200)) in += s.readAll(); }
    else {
        QByteArray msg("i3-ipc"); const quint32 len = 0, type = 1;       // GET_WORKSPACES
        msg.append(reinterpret_cast<const char *>(&len), 4).append(reinterpret_cast<const char *>(&type), 4); s.write(msg); s.flush();
        quint32 need = 0;
        while (s.waitForReadyRead(200)) { in += s.readAll(); if (in.size() >= 14) { memcpy(&need, in.constData() + 6, 4); if (in.size() >= 14 + int(need)) break; } }
        in = in.mid(14, need);
    }
    return focusedArea(QJsonDocument::fromJson(in).array(), hypr).size();
}
void QuickTools::hitArea(QObject *window, int sh) { if (auto *w = qobject_cast<QWindow *>(window)) w->setMask(hitRegion(w->size(), sh)); }
void QuickTools::setTrackWindow(bool on) {
    const QString path = qEnvironmentVariable("SWAYSOCK");
    if (on == m_track || path.isEmpty()) return;
    m_track = on;
    if (on) {
        pollWindow();
        if (!m_winEvents) {
            m_winEvents = new QLocalSocket(this);
            connect(m_winEvents, &QLocalSocket::connected, this, [this] {
                const QByteArray what = R"(["window","workspace"])";
                QByteArray msg("i3-ipc");
                const quint32 len = quint32(what.size()), type = 2;   // SUBSCRIBE
                msg.append(reinterpret_cast<const char *>(&len), 4).append(reinterpret_cast<const char *>(&type), 4).append(what);
                m_winEvents->write(msg);
            });
            connect(m_winEvents, &QLocalSocket::readyRead, this, [this] { m_winEvents->readAll(); if (!m_fastTimer.isActive()) m_winTimer.start(); });
        }
        m_winEvents->connectToServer(path);
    } else {
        m_winTimer.stop();
        if (m_winEvents) m_winEvents->abort();
    }
    emit windowPosChanged();
}
void QuickTools::followWindowMove() {
    if (qEnvironmentVariable("SWAYSOCK").isEmpty()) return;
    m_still = 0;
    m_fastTimer.start();
}
// Socket IPC de sway abierto de forma permanente: pedir el árbol cuesta ~1 ms (lanzar swaymsg, decenas)
void QuickTools::pollWindow() {
    const QString path = qEnvironmentVariable("SWAYSOCK");
    if (path.isEmpty()) return;
    if (!m_ipc) {
        m_ipc = new QLocalSocket(this);
        connect(m_ipc, &QLocalSocket::readyRead, this, [this] {
            m_ipcBuf += m_ipc->readAll();
            while (m_ipcBuf.size() >= 14) {
                quint32 len; memcpy(&len, m_ipcBuf.constData() + 6, 4);
                if (m_ipcBuf.size() < 14 + int(len)) break;
                const QByteArray body = m_ipcBuf.mid(14, len);
                m_ipcBuf.remove(0, 14 + len);
                m_ipcBusy = false;
                handleTree(body);
            }
        });
        connect(m_ipc, &QLocalSocket::disconnected, this, [this] { m_ipcBusy = false; m_ipcBuf.clear(); });
    }
    if (m_ipc->state() != QLocalSocket::ConnectedState) {
        m_ipcBusy = false; m_ipcBuf.clear();
        m_ipc->connectToServer(path);
        if (!m_ipc->waitForConnected(100)) return;
    }
    if (m_ipcBusy) return;   // la respuesta anterior aún no ha llegado
    QByteArray msg("i3-ipc");
    const quint32 len = 0, type = 4;   // GET_TREE
    msg.append(reinterpret_cast<const char *>(&len), 4).append(reinterpret_cast<const char *>(&type), 4);
    m_ipcBusy = true;
    m_ipc->write(msg);
    m_ipc->flush();
}
void QuickTools::handleTree(const QByteArray &json) {
    QRect win, area;
    if (!findWindow(QJsonDocument::fromJson(json).object(), QCoreApplication::applicationPid(), &win, &area)) return;
    if (win.topLeft() == m_winPos && area == m_winArea) return;
    m_winPos = win.topLeft(); m_winArea = area;
    emit windowPosChanged();
}

#include <QUrl>
#include <QXmlStreamReader>
#include <QDirIterator>
#include <QDateTime>
QVariantList QuickTools::recentFiles(int max) {
    // Como Recientes de macOS: lo que las apps anotan en recently-used.xbel y, además, los archivos de la
    // carpeta personal modificados en los últimos 30 días (las apps BC y muchas de terminal no escriben el xbel).
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/recently-used.xbel");
    QHash<QString, QDateTime> when;
    if (f.open(QIODevice::ReadOnly)) {
        QXmlStreamReader x(&f);
        while (!x.atEnd()) {
            if (x.readNext() == QXmlStreamReader::StartElement && x.name() == QLatin1String("bookmark")) {
                const QUrl u(x.attributes().value("href").toString());
                const QDateTime t = QDateTime::fromString(x.attributes().value("modified").toString(), Qt::ISODate);
                if (u.isLocalFile() && (!when.contains(u.toLocalFile()) || when[u.toLocalFile()] < t)) when[u.toLocalFile()] = t;
            }
        }
    }
    const QString home = QDir::homePath();
    const QDateTime limit = QDateTime::currentDateTime().addDays(-30);
    QDirIterator it(home, QDir::Files | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    int scanned = 0;
    while (it.hasNext() && scanned < 20000) {
        const QString p = it.next(); ++scanned;
        const QString rel = p.mid(home.size() + 1);
        if (rel.startsWith('.') || rel.contains("/.") || rel.contains("node_modules/")) continue;
        const QDateTime m = it.fileInfo().lastModified();
        if (m >= limit && (!when.contains(p) || when[p] < m)) when[p] = m;
    }
    QList<QPair<QDateTime, QString>> items;
    for (auto i = when.cbegin(); i != when.cend(); ++i) if (QFileInfo::exists(i.key())) items.append({i.value(), i.key()});
    std::sort(items.begin(), items.end(), [](auto &a, auto &b) { return a.first > b.first; });
    QVariantList out;
    const QDate today = QDate::currentDate();
    for (const auto &i : items) {
        const QFileInfo fi(i.second);
        const qint64 days = i.first.date().daysTo(today);
        const QString group = days <= 0 ? tr("Hoy") : days == 1 ? tr("Ayer") : days < 7 ? tr("Últimos 7 días")
                            : days < 30 ? tr("Últimos 30 días") : tr("Anteriores");
        out.append(QVariantMap{{"path", i.second}, {"name", fi.fileName()}, {"dir", fi.isDir()}, {"kind", FileBrowser::kindFor(fi)},
                               {"parent", QString(fi.absolutePath()).replace(home, "~")}, {"group", group},
                               {"date", QLocale().toString(i.first.date(), QLocale::ShortFormat) + " " + bcHour(i.first.time())}});
        if (out.size() >= max) break;
    }
    return out;
}

// ---------------------------------------------------------------------------------------------
#include <QLocalSocket>
#include <QDirIterator>
MusicPlayer::MusicPlayer(QObject *parent) : QObject(parent) {
    m_sockPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/bc-musica.sock";
    m_timer.setInterval(500);
    connect(&m_timer, &QTimer::timeout, this, &MusicPlayer::poll);
}
MusicPlayer::~MusicPlayer() { if (m_mpv) { m_mpv->kill(); m_mpv->waitForFinished(500); } }
bool MusicPlayer::available() const { return !QStandardPaths::findExecutable("mpv").isEmpty(); }
QVariantMap MusicPlayer::describe(const QString &path) {
    // Las etiquetas del archivo mandan; lo que falte sale de su nombre («Artista - Título») y de su carpeta (álbum)
    const QFileInfo fi(path);
    QString base = fi.completeBaseName().replace('_', ' ');
    base.remove(QRegularExpression("^\\d{1,3}[ .-]+"));
    QString artist, title = base;
    const int dash = base.indexOf(" - ");
    if (dash > 0) { artist = base.left(dash).trimmed(); title = base.mid(dash + 3).trimmed(); }
    const AudioTags t = AudioTags::read(path);
    return {{"path", path}, {"title", t.title.isEmpty() ? title : t.title}, {"artist", t.artist.isEmpty() ? artist : t.artist},
            {"album", t.album.isEmpty() ? fi.dir().dirName() : t.album}, {"track", t.track}};
}
void MusicPlayer::scan() {
    if (m_scanning) return;
    m_scanning = true;
    QStringList roots{QStandardPaths::writableLocation(QStandardPaths::MusicLocation), QDir::homePath() + "/Música"};
    roots.removeDuplicates();
    // En un hilo aparte: abrir miles de archivos para leer sus etiquetas congelaría la ventana
    QPointer<MusicPlayer> self(this);
    QThreadPool::globalInstance()->start([self, roots] {
        QVariantList out;
        QSet<QString> seen;
        for (const QString &r : roots) {
            QDirIterator it(r, {"*.mp3", "*.flac", "*.ogg", "*.opus", "*.m4a", "*.wav", "*.aac"}, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext() && out.size() < 5000) { const QString p = it.next(); if (!seen.contains(p)) { seen.insert(p); out.append(describe(p)); } }
        }
        std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value("title").toString().compare(b.toMap().value("title").toString(), Qt::CaseInsensitive) < 0; });
        QMetaObject::invokeMethod(qApp, [self, out] {
            if (!self) return;
            self->m_scanning = false;
            if (out == self->m_songs) return;
            const QString path = self->m_songs.value(self->m_current).toMap().value("path").toString();   // la que suena sigue siendo la misma
            self->m_songs = out;
            if (!path.isEmpty()) {
                self->m_current = -1;
                for (int i = 0; i < out.size(); ++i) if (out[i].toMap().value("path").toString() == path) { self->m_current = i; break; }
            }
            emit self->libraryChanged(); emit self->stateChanged();
        }, Qt::QueuedConnection);
    });
}
void MusicPlayer::play(int index) { m_queue.clear(); start(index); }
void MusicPlayer::playList(const QVariantList &indices, int first) {
    m_queue.clear();
    for (const QVariant &i : indices) if (const QString p = m_songs.value(i.toInt()).toMap().value("path").toString(); !p.isEmpty()) m_queue.append(p);
    start(indices.value(first).toInt());
}
// Índice de la canción que está d puestos más allá en la lista en curso (-1: no hay)
int MusicPlayer::step(int d) const {
    if (m_queue.isEmpty()) return m_current + d >= 0 && m_current + d < m_songs.size() ? m_current + d : -1;
    const qsizetype at = m_queue.indexOf(m_songs.value(m_current).toMap().value("path").toString());
    if (at < 0 || at + d < 0 || at + d >= m_queue.size()) return -1;
    for (int i = 0; i < m_songs.size(); ++i) if (m_songs[i].toMap().value("path").toString() == m_queue[at + d]) return i;
    return -1;
}
QVariantList MusicPlayer::queue() const {
    QVariantList out;
    for (int d = 1; m_current >= 0 && d <= 30; ++d) { const int i = step(d); if (i < 0) break; out.append(i); }
    return out;
}
QVariantList MusicPlayer::parseLyrics(const QString &text) {
    static const QRegularExpression stamp("^\\[(\\d{1,3}):(\\d{1,2}(?:[.:]\\d{1,3})?)\\]"), meta("^\\[[a-zA-Z]+:.*\\]$");
    QVariantList timed, plain;
    for (QString l : QString(text).replace("\r\n", "\n").replace('\r', '\n').split('\n')) {
        l = l.trimmed();
        if (meta.match(l).hasMatch()) continue;
        QList<double> at;
        for (auto m = stamp.match(l); m.hasMatch(); m = stamp.match(l)) {
            at.append(m.captured(1).toInt() * 60 + m.captured(2).replace(':', '.').toDouble());
            l = l.mid(m.capturedLength()).trimmed();
        }
        for (double t : at) timed.append(QVariantMap{{"t", t}, {"text", l}});
        if (at.isEmpty()) plain.append(QVariantMap{{"t", -1.0}, {"text", l}});
    }
    if (!timed.isEmpty()) {
        std::stable_sort(timed.begin(), timed.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("t").toDouble() < b.toMap().value("t").toDouble(); });
        return timed;
    }
    while (!plain.isEmpty() && plain.last().toMap().value("text").toString().isEmpty()) plain.removeLast();
    return plain;
}
QVariantList MusicPlayer::lyrics(const QString &path) const {
    const QFileInfo fi(path);
    QFile f(fi.dir().filePath(fi.completeBaseName() + ".lrc"));
    if (f.size() < (1 << 20) && f.open(QIODevice::ReadOnly)) { const QVariantList l = parseLyrics(QString::fromUtf8(f.readAll())); if (!l.isEmpty()) return l; }
    return path.isEmpty() ? QVariantList() : parseLyrics(AudioTags::lyrics(path));
}
void MusicPlayer::start(int index) {
    if (index < 0 || index >= m_songs.size() || !available()) return;
    if (m_mpv) { m_mpv->disconnect(); m_mpv->kill(); m_mpv->waitForFinished(500); m_mpv->deleteLater(); m_mpv = nullptr; }
    if (m_sock) { m_sock->deleteLater(); m_sock = nullptr; }
    m_current = index; m_playing = true; m_pos = 0; m_dur = 0;
    m_mpv = new QProcess(this);
    connect(m_mpv, &QProcess::finished, this, [this](int code) {
        // Al terminar una canción (salida normal) pasa a la siguiente, como en Música
        if (const int n = step(1); code == 0 && m_playing && n >= 0) start(n);
        else { m_playing = false; emit stateChanged(); }
    });
    m_mpv->start("mpv", {"--no-video", "--really-quiet", "--input-ipc-server=" + m_sockPath, m_songs[index].toMap().value("path").toString()});
    m_timer.start();
    emit stateChanged(); emit progressChanged();
}
void MusicPlayer::send(const QByteArray &json) {
    if (!m_sock) { m_sock = new QLocalSocket(this); connect(m_sock, &QLocalSocket::readyRead, this, [this] {
        while (m_sock->canReadLine()) {
            const QJsonObject o = QJsonDocument::fromJson(m_sock->readLine()).object();
            const QString id = o.value("request_id").toVariant().toString();
            if (id == "1") { m_pos = o.value("data").toDouble(); emit progressChanged(); }
            else if (id == "2") { m_dur = o.value("data").toDouble(); emit progressChanged(); }
        } }); }
    if (m_sock->state() != QLocalSocket::ConnectedState) { m_sock->connectToServer(m_sockPath); if (!m_sock->waitForConnected(150)) return; }
    m_sock->write(json + "\n");
}
void MusicPlayer::poll() {
    if (!m_mpv || m_mpv->state() == QProcess::NotRunning) { m_timer.stop(); return; }
    send(R"({"command":["get_property","time-pos"],"request_id":1})");
    send(R"({"command":["get_property","duration"],"request_id":2})");
}
void MusicPlayer::toggle() {
    if (m_current < 0) { if (!m_songs.isEmpty()) play(0); return; }
    if (!m_mpv || m_mpv->state() == QProcess::NotRunning) { start(m_current); return; }
    send(R"({"command":["cycle","pause"]})");
    m_playing = !m_playing; emit stateChanged();
}
void MusicPlayer::next() { if (const int n = step(1); n >= 0) start(n); }
void MusicPlayer::previous() { if (m_pos > 3) seek(0); else if (const int n = step(-1); n >= 0) start(n); }
void MusicPlayer::seek(double s) { send(QString(R"({"command":["seek",%1,"absolute"]})").arg(qMax(0.0, s)).toUtf8()); }

// ---------------------------------------------------------------------------------------------
// Máquina virtual o equipo físico
bool QuickTools::fixedDisplay() {
    if (qEnvironmentVariableIsSet("BC_FIXED_DISPLAY")) return qEnvironmentVariableIntValue("BC_FIXED_DISPLAY") == 1;   // pruebas
    static const QStringList generic{"bc-efidrm", "efidrm", "simpledrm", "simple-framebuffer", "ofdrm", "vesadrm"};
    bool any = false;
    for (const QFileInfo &card : QDir("/sys/class/drm").entryInfoList({"card?"}, QDir::Dirs | QDir::System)) {
        if (!generic.contains(QFileInfo(QFileInfo(card.filePath() + "/device/driver").symLinkTarget()).fileName())) return false;
        any = true;
    }
    return any;
}

QString QuickTools::detectedMachine() {
    // Primero el fabricante DMI (VirtualBox en ARM no siempre lo reconoce systemd-detect-virt)
    {
        QString id;
        for (const char *f : {"/sys/class/dmi/id/sys_vendor", "/sys/class/dmi/id/product_name", "/sys/class/dmi/id/board_vendor"}) {
            QFile fl(f); if (fl.open(QIODevice::ReadOnly)) id += QString::fromUtf8(fl.readAll());
        }
        static const QRegularExpression re("VirtualBox|innotek|Oracle|QEMU|VMware|Parallels|KVM|Hyper-V|Microsoft Corporation|UTM|Apple Virtualization", QRegularExpression::CaseInsensitiveOption);
        if (re.match(id).hasMatch()) return "vm";
    }
    // GPU virtual o PCI de hipervisor (VirtualBox ARM puede no tener DMI ni lo reconoce systemd-detect-virt)
    for (const QFileInfo &card : QDir("/sys/class/drm").entryInfoList({"card?"}, QDir::Dirs | QDir::System)) {
        static const QStringList vmDrv{"vmwgfx", "virtio_gpu", "virtio-pci", "vboxvideo", "qxl", "bochs-drm", "bochs", "cirrus", "hyperv_drm"};
        if (vmDrv.contains(QFileInfo(QFileInfo(card.filePath() + "/device/driver").symLinkTarget()).fileName())) return "vm";
    }
    for (const QFileInfo &dev : QDir("/sys/bus/pci/devices").entryInfoList(QDir::Dirs | QDir::System | QDir::NoDotAndDotDot)) {
        QFile vf(dev.filePath() + "/vendor");
        if (vf.open(QIODevice::ReadOnly)) {
            static const QStringList vmVendors{"0x80ee", "0x15ad", "0x1af4", "0x1234", "0x1b36", "0x1414"};
            if (vmVendors.contains(QString::fromUtf8(vf.readAll()).trimmed().toLower())) return "vm";
        }
    }
    QProcess p;
    p.start("systemd-detect-virt", {"--vm"});
    if (p.waitForFinished(2000)) {
        const QString out = QString::fromUtf8(p.readAllStandardOutput()).trimmed();
        if (p.exitCode() == 0 && !out.isEmpty() && out != "none") return "vm";
        if (p.exitCode() != 0 && out == "none") return "fisico";
    }
    QFile f("/sys/class/dmi/id/product_name"), v("/sys/class/dmi/id/sys_vendor");
    QString id;
    if (f.open(QIODevice::ReadOnly)) id += QString::fromUtf8(f.readAll());
    if (v.open(QIODevice::ReadOnly)) id += QString::fromUtf8(v.readAll());
    static const QRegularExpression vmRe("VirtualBox|QEMU|VMware|Parallels|KVM|Hyper-V|innotek|Virtual Machine|UTM", QRegularExpression::CaseInsensitiveOption);
    return vmRe.match(id).hasMatch() ? "vm" : "fisico";
}
QString QuickTools::machineKind() {
    for (const QString &path : {QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/equipo", QStringLiteral("/etc/bc/equipo")}) {
        QFile f(path);
        if (f.open(QIODevice::ReadOnly)) {
            const QString k = QString::fromUtf8(f.readAll()).trimmed();
            if (k == "vm" || k == "fisico") return k;
        }
    }
    return detectedMachine();
}
bool QuickTools::setMachineKind(const QString &kind) {
    if (kind != "vm" && kind != "fisico") return false;
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc";
    QDir().mkpath(dir);
    QSaveFile f(dir + "/equipo");
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(kind.toUtf8() + "\n");
    return f.commit();
}
QString QuickTools::savedDisplayMode() const {
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/resolucion");
    if (!f.open(QIODevice::ReadOnly)) return QStringLiteral("auto");
    const QString m = QString::fromUtf8(f.readAll()).trimmed();
    static const QRegularExpression ok("^\\d{3,5}x\\d{3,5}$");
    return ok.match(m).hasMatch() ? m : QStringLiteral("auto");
}
static QString cornersPath() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/esquinas"; }
bool QuickTools::roundedCorners() {
    QFile f(cornersPath());
    if (f.open(QIODevice::ReadOnly)) return QString::fromUtf8(f.readAll()).trimmed() == "si";
    // De serie: activadas si el compositor las dibuja (el sway de BC, con o sin gráfica, swayfx o Hyprland). Con el sway de Arch,
    // solo las ventanas que dibujan su marco (BC, Firefox, GTK) llevan esquinas
    return !qEnvironmentVariableIsEmpty("BC_FX") || !qEnvironmentVariableIsEmpty("BC_SWAY") || !qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE");
}
void QuickTools::copyText(const QString &text) {
    const QString exe = QStandardPaths::findExecutable("wl-copy");
    if (exe.isEmpty() || text.isEmpty() || text.size() > 4000000) return;
    // Por la entrada estándar: como argumento, un texto largo no cabe (128 KB) y además se ve en la lista de procesos
    auto *p = new QProcess(qApp);
    QObject::connect(p, &QProcess::finished, p, &QObject::deleteLater);
    QObject::connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
    p->setStandardOutputFile(QProcess::nullDevice()); p->setStandardErrorFile(QProcess::nullDevice());   // wl-copy se queda de fondo: que no retenga las tuberías
    p->start(exe, {"--type", "text/plain;charset=utf-8"});
    p->write(text.toUtf8());
    p->closeWriteChannel();
}
static QString compPath() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/compositor"; }
static QString energyPath() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/energia"; }
static bool energyKeyOk(const QString &k) { return k == "pantalla_bat" || k == "pantalla_ac" || k == "reposo_bat" || k == "reposo_ac" || k == "salvapantallas"; }
int QuickTools::energyPref(const QString &key, int def) {
    QFile f(energyPath());
    if (!energyKeyOk(key) || !f.open(QIODevice::ReadOnly)) return def;
    int v = def;
    for (const QString &l : QString::fromUtf8(f.readAll()).split('\n'))
        if (l.startsWith(key + '=')) { bool ok = false; const int n = l.mid(key.size() + 1).trimmed().toInt(&ok); if (ok && n >= 0) v = n; }
    return v;
}
bool QuickTools::setEnergyPref(const QString &key, int minutes) {
    if (!energyKeyOk(key) || minutes < 0 || minutes > 600) return false;
    QStringList lines;
    QFile in(energyPath());
    if (in.open(QIODevice::ReadOnly))
        for (const QString &l : QString::fromUtf8(in.readAll()).split('\n', Qt::SkipEmptyParts))
            if (!l.startsWith(key + '=')) lines << l;
    lines << key + '=' + QString::number(minutes);
    QDir().mkpath(QFileInfo(energyPath()).absolutePath());
    QSaveFile f(energyPath());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(lines.join('\n').toUtf8() + '\n');
    return f.commit();   // bc-idle lo relee en menos de 20 s
}
static QString capturePath() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/capturas"; }
QString QuickTools::capturePref() {
    QFile f(capturePath());
    const QString v = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    return QStringList{"escritorio", "documentos", "imagenes", "portapapeles"}.contains(v) ? v : QStringLiteral("escritorio");
}
bool QuickTools::setCapturePref(const QString &where) {
    if (!QStringList{"escritorio", "documentos", "imagenes", "portapapeles"}.contains(where)) return false;
    QDir().mkpath(QFileInfo(capturePath()).absolutePath());
    QSaveFile f(capturePath());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(where.toUtf8() + "\n");
    return f.commit();
}
QString QuickTools::compositorPref() {
    QFile f(compPath());
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QString v = QString::fromUtf8(f.readAll()).trimmed();
    return v == "hyprland" || v == "sway" ? v : QString();
}
bool QuickTools::setCompositorPref(const QString &c) {
    QFile::remove(QFileInfo(compPath()).absolutePath() + "/hyprland-fallo");   // elegirlo de nuevo = volver a probar (bc-session)
    if (c.isEmpty()) return QFile::remove(compPath()) || !QFileInfo::exists(compPath());
    if (c != "hyprland" && c != "sway") return false;
    QDir().mkpath(QFileInfo(compPath()).absolutePath());
    QSaveFile f(compPath());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(c.toUtf8() + "\n");
    return f.commit();
}
static QString termPath() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/terminal"; }
static const QStringList kTerminals{"ghostty", "bc", "alacritty", "foot"};
QString QuickTools::terminalPref() {
    QFile f(termPath());
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QString v = QString::fromUtf8(f.readAll()).trimmed();
    return kTerminals.contains(v) ? v : QString();
}
bool QuickTools::setTerminalPref(const QString &t) {
    if (t.isEmpty()) return QFile::remove(termPath()) || !QFileInfo::exists(termPath());
    if (!kTerminals.contains(t)) return false;
    QDir().mkpath(QFileInfo(termPath()).absolutePath());
    QSaveFile f(termPath());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(t.toUtf8() + "\n");
    return f.commit();
}
void QuickTools::refreshRemoteLogin() {
    run("systemctl", {"is-active", "sshd.service"}, [this](int, const QString &o) { m_remote = o.trimmed() == "active"; emit remoteLoginChanged(); });
}
void QuickTools::setRemoteLogin(bool on) {
    run("pkexec", {"/usr/bin/systemctl", on ? "enable" : "disable", "--now", "sshd.service"}, [this](int, const QString &) { refreshRemoteLogin(); }, 120000);
}
bool QuickTools::hasProgram(const QString &name) { return !QStandardPaths::findExecutable(name).isEmpty(); }
bool QuickTools::storeBusy() {
    return QFileInfo::exists(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/bc-tienda-ocupada");
}
bool QuickTools::setRoundedCorners(bool on) {
    QDir().mkpath(QFileInfo(cornersPath()).absolutePath());
    QSaveFile f(cornersPath());
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(on ? "si\n" : "no\n");
    return f.commit();
}
// Miniatura del fondo (256 px de ancho), lo que hace falta para saber su color y su brillo. Se hace una vez y se guarda en
// disco: antes cada app leía el fondo entero hasta cuatro veces al abrirse (el 20 % de su arranque)
static QImage wallThumb(const QString &path) {
    static QHash<QString, QImage> cache;
    const QString file = path.isEmpty() ? QStringLiteral(":/BCShell/assets/wallpaper-default.png") : path;
    const auto hit = cache.constFind(file);
    if (hit != cache.constEnd()) return *hit;
    const QFileInfo fi(file);
    const QByteArray key = (file + QLatin1Char('|') + QString::number(fi.lastModified().toMSecsSinceEpoch()) + QLatin1Char('|') + QString::number(fi.size())).toUtf8();
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/bc/glass");
    const QString disk = dir + QStringLiteral("/fondo-") + QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Sha1).toHex()) + QStringLiteral(".png");
    QImage im;
    if (QFile::exists(disk)) im = QImage(disk).convertToFormat(QImage::Format_RGB32);
    if (im.isNull()) {
        QImageReader r(file);
        r.setAutoTransform(true);            // una foto de móvil girada se mira como se ve
        const QSize sz = r.size();
        if (sz.isValid()) r.setScaledSize(QSize(256, qMax(1, 256 * sz.height() / qMax(1, sz.width()))));   // lectura reducida: rápido (y aún se ven las rayas finas)
        im = r.read().convertToFormat(QImage::Format_RGB32);
        if (!im.isNull() && QDir().mkpath(dir)) { QSaveFile f(disk); if (f.open(QIODevice::WriteOnly) && im.save(&f, "PNG")) f.commit(); }
    }
    if (cache.size() > 6) cache.clear();
    cache.insert(file, im);
    return im;
}

QColor QuickTools::wallpaperAverage(const QString &path) {
    static QHash<QString, QColor> cache;
    const QString file = path.isEmpty() ? QStringLiteral(":/BCShell/assets/wallpaper-default.png") : path;
    if (cache.contains(file)) return cache.value(file);
    const QImage img = wallThumb(file).scaled(32, 20, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    QColor out(128, 128, 128);
    if (!img.isNull()) {
        double R = 0, G = 0, B = 0; int n = 0;
        for (int y = 0; y < img.height(); ++y)
            for (int x = 0; x < img.width(); ++x) { const QColor c = img.pixelColor(x, y); R += c.redF(); G += c.greenF(); B += c.blueF(); ++n; }
        if (n) {
            QColor m = QColor::fromRgbF(R / n, G / n, B / n);
            float h, s, l; m.getHslF(&h, &s, &l);
            out = QColor::fromHslF(h < 0 ? 0 : h, qMin(1.0f, s * 1.6f + 0.1f), 0.5f);
        }
    }
    cache.insert(file, out);
    return out;
}

// Brillo alto (percentil 90; para texto negro, el 10) del fondo de pantalla en esa zona, y tinte que hace falta encima
qreal QuickTools::glassFloor(const QString &path, qreal x, qreal y, qreal w, qreal h, qreal sw, qreal sh, bool dark) {
    static QHash<QString, QImage> cache;
    if (sw < 1 || sh < 1 || w < 1 || h < 1) return 0;
    const int W = 96, H = 60;
    const QString file = path.isEmpty() ? QStringLiteral(":/BCShell/assets/wallpaper-default.png") : path;
    const QString key = file + QStringLiteral("@%1").arg(qRound(100 * sw / sh));
    if (!cache.contains(key)) {
        if (cache.size() > 6) cache.clear();
        const QImage th = wallThumb(file);
        const QSizeF o = th.size();
        QImage im;
        if (!o.isEmpty()) {      // recortado como se ve en pantalla (cubrir)
            const qreal k = qMax(sw / o.width(), sh / o.height());
            const QSize full(qMax(W, qRound(o.width() * k * W / sw)), qMax(H, qRound(o.height() * k * H / sh)));
            im = th.scaled(full, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).copy((full.width() - W) / 2, (full.height() - H) / 2, W, H).convertToFormat(QImage::Format_RGB32);
        }
        cache.insert(key, im);
    }
    const QImage im = cache.value(key);
    if (im.isNull()) return 0;
    const QRect q = QRect(int(x * W / sw), int(y * H / sh), qMax(1, qRound(w * W / sw)), qMax(1, qRound(h * H / sh))) & im.rect();
    QList<int> v;
    for (int j = q.top(); j <= q.bottom(); ++j) for (int i = q.left(); i <= q.right(); ++i) {
        const QRgb c = im.pixel(i, j); v << ((54 * qRed(c) + 183 * qGreen(c) + 19 * qBlue(c)) >> 8);
    }
    if (v.isEmpty()) return 0;
    std::sort(v.begin(), v.end());
    const double l = v[qBound(0, int(v.size() * (dark ? 0.9 : 0.1)), int(v.size()) - 1)] / 255.0;
    // brillo·(1 − a) + tinte·a ≤ 0,36 con texto blanco (≥ 0,72 con texto negro)
    const double a = dark ? (l <= 0.36 ? 0 : (l - 0.36) / (l - 0.115)) : (l >= 0.72 ? 0 : (0.72 - l) / (0.97 - l));
    return qBound(0.0, a, 0.9);
}

qreal QuickTools::wallpaperLuma(const QString &path) {
    static QHash<QString, qreal> cache;
    const QString file = path.isEmpty() ? QStringLiteral(":/BCShell/assets/wallpaper-default.png") : path;
    if (cache.contains(file)) return cache.value(file);
    const QImage img = wallThumb(file).scaled(32, 20, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    qreal sum = 0; int n = 0;
    for (int y = 0; y < img.height(); ++y)
        for (int x = 0; x < img.width(); ++x) { const QColor c = img.pixelColor(x, y); sum += 0.2126 * c.redF() + 0.7152 * c.greenF() + 0.0722 * c.blueF(); ++n; }
    const qreal out = n ? sum / n : 0.5;
    cache.insert(file, out);
    return out;
}

// Franja superior del fondo (bajo la barra): 0 oscura, 1 clara, 2 mezclada (claros y oscuros alternos)
struct WallTop { int kind = 0; double veil = 0; };
static WallTop wallpaperTop(const QString &path) {
    static QHash<QString, WallTop> cache;
    const QString file = path.isEmpty() ? QStringLiteral(":/BCShell/assets/wallpaper-default.png") : path;
    const auto hit = cache.constFind(file);
    if (hit != cache.constEnd()) return *hit;
    const QImage img = wallThumb(file);
    int kind = 0; double veil = 0;
    if (!img.isNull()) {
        const int rows = qMax(1, img.height() / 20);   // ~5 % superior (bajo la barra)
        double sum = 0; int n = 0, darkN = 0, brightN = 0; int hist[256] = {};
        for (int y = 0; y < rows; ++y)
            for (int x = 0; x < img.width(); ++x) {
                const QColor c = img.pixelColor(x, y); const double l = 0.2126 * c.redF() + 0.7152 * c.greenF() + 0.0722 * c.blueF();
                sum += l; ++n; darkN += l < 0.35; brightN += l > 0.6; ++hist[qBound(0, int(l * 255), 255)];
            }
        // Con una parte oscura el texto negro se pierde a trozos: entonces blanco, con un velo suave detrás
        if (sum / n > 0.6 && darkN * 50 < n) kind = 1;
        else if (brightN * 7 > n) kind = 2;
        // Lo justo para que el blanco contraste 4,5:1 con el 95 % de lo que tiene debajo (gris 0,46); nada si ya se lee
        if (kind != 1) { int seen = 0, v = 255; while (v > 0 && (seen += hist[v]) * 20 < n) --v; veil = qBound(0.0, 1.0 - 0.46 * 255.0 / qMax(1, v), 0.6); }
    }
    const WallTop t{kind, veil};
    cache.insert(file, t);
    return t;
}
bool QuickTools::wallpaperTopLight(const QString &path) { return wallpaperTop(path).kind == 1; }
bool QuickTools::wallpaperTopMixed(const QString &path) { return wallpaperTop(path).kind == 2; }
double QuickTools::wallpaperBarVeil(const QString &path) { return wallpaperTop(path).veil; }
bool QuickTools::hasGpu() { return !QDir("/dev/dri").entryList({"renderD*"}, QDir::System).isEmpty(); }

static QString lockFlagPath() { const QString d = qEnvironmentVariable("XDG_RUNTIME_DIR"); return d.isEmpty() ? QString() : d + "/bc-bloqueado"; }
void QuickTools::setLockFlag(bool on) {
    if (lockFlagPath().isEmpty()) return;
    if (on) { QFile f(lockFlagPath()); if (f.open(QIODevice::WriteOnly)) f.write("1\n"); }
    else QFile::remove(lockFlagPath());
}
bool QuickTools::lockFlag() { return !lockFlagPath().isEmpty() && QFile::exists(lockFlagPath()); }

QVariantList QuickTools::snapshots() {
    QVariantList out;
    QDir d("/var/lib/bc/instantaneas");
    const QStringList ids = d.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name | QDir::Reversed);
    for (const QString &id : ids) {
        const QDateTime t = QDateTime::fromString(id, "yyyyMMdd-HHmmss");
        QFile f(d.filePath(id + "/paquetes.txt"));
        int n = 0;
        if (f.open(QIODevice::ReadOnly)) n = QString::fromUtf8(f.readAll()).count('\n');
        out.append(QVariantMap{{"id", id}, {"fecha", t.isValid() ? QLocale().toString(t.date(), QLocale::ShortFormat) + " " + bcHour(t.time()) : id}, {"paquetes", n}});
    }
    return out;
}

// ---------------------------------------------------------------------------------------------
// Red: la dirección IP y lo que la acompaña
QString QuickTools::parseGateway(const QString &route, const QString &device) {
    for (const QString &l : route.split('\n')) {
        const QStringList c = l.simplified().split(' ');
        if (c.size() < 4 || c[0] != device || c[1] != "00000000") continue;
        bool ok = false;
        const quint32 g = c[2].toUInt(&ok, 16);        // orden de bytes del procesador (little-endian en x86_64 y ARM64)
        if (ok && g) return QStringLiteral("%1.%2.%3.%4").arg(g & 0xFF).arg((g >> 8) & 0xFF).arg((g >> 16) & 0xFF).arg(g >> 24);
    }
    return {};
}
QStringList QuickTools::parseResolv(const QString &conf) {
    QStringList out;
    for (const QString &l : conf.split('\n')) {
        const QStringList c = l.simplified().split(' ');
        if (c.size() > 1 && c[0] == "nameserver" && !c[1].startsWith("127.") && c[1] != "::1" && !out.contains(c[1])) out.append(c[1]);
    }
    return out;
}
QVariantList QuickTools::netInfo() {
    const auto text = [](const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); };
    if (const QByteArray demo = qgetenv("BC_RED_PRUEBA"); !demo.isEmpty()) return QJsonDocument::fromJson(demo).array().toVariantList();   // pruebas y capturas
    const QString route = text("/proc/net/route");
    QStringList dns = parseResolv(text("/etc/resolv.conf"));
    if (dns.isEmpty()) dns = parseResolv(text("/run/systemd/resolve/resolv.conf"));      // el local (127.0.0.53) no dice nada: el de verdad
    if (dns.isEmpty()) dns = parseResolv(text("/run/NetworkManager/no-stub-resolv.conf"));
    QVariantList out;
    for (const QNetworkInterface &i : QNetworkInterface::allInterfaces()) {
        if (!(i.flags() & QNetworkInterface::IsUp) || !(i.flags() & QNetworkInterface::IsRunning) || (i.flags() & QNetworkInterface::IsLoopBack)) continue;
        const QString sys = "/sys/class/net/" + i.name();
        if (QFile::exists(sys + "/bridge") || i.name().startsWith("veth") || i.name().startsWith("docker") || i.name().startsWith("virbr")) continue;   // redes de contenedores
        QString ip, mask, ip6;
        for (const QNetworkAddressEntry &e : i.addressEntries()) {
            const QHostAddress a = e.ip();
            if (a.protocol() == QAbstractSocket::IPv4Protocol) { if (ip.isEmpty()) { ip = a.toString(); mask = e.netmask().toString(); } }
            else if (ip6.isEmpty() && !a.isLinkLocal()) ip6 = a.toString().section('%', 0, 0);
        }
        if (ip.isEmpty() && ip6.isEmpty()) continue;
        const bool wired = !QFile::exists(sys + "/wireless") && !QFile::exists(sys + "/phy80211");
        const QString gw = parseGateway(route, i.name());
        const QVariantMap m{{"device", i.name()}, {"wired", wired}, {"ip", ip}, {"mask", mask}, {"ip6", ip6}, {"mac", i.hardwareAddress()}, {"router", gw}, {"dns", dns.mid(0, 2).join(", ")}};
        if (gw.isEmpty()) out.append(m); else out.prepend(m);                             // la que sale a Internet, primero
    }
    return out;
}

// ---------------------------------------------------------------------------------------------
// Copiar / pegar archivos (escritorio): el panel es una superficie layer-shell sin foco de teclado, así que el
// portapapeles se usa con wl-copy / wl-paste en formato text/uri-list (compatible con Archivos y apps GTK/Qt)
void QuickTools::copyFiles(const QStringList &paths) {
    QStringList uris;
    for (const QString &p : paths) if (QFileInfo::exists(p)) uris << QUrl::fromLocalFile(p).toString();
    if (uris.isEmpty() || QStandardPaths::findExecutable("wl-copy").isEmpty()) return;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, p, &QObject::deleteLater);
    p->start("wl-copy", {"--type", "text/uri-list"});
    p->write(uris.join("\r\n").toUtf8() + "\r\n");
    p->closeWriteChannel();
}
void QuickTools::pasteFilesInto(const QString &dir) {
    if (!QFileInfo(dir).isDir() || QStandardPaths::findExecutable("wl-paste").isEmpty()) return;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, dir](int code) {
        p->deleteLater();
        if (code != 0) return;
        QStringList from;
        for (const QString &line : QString::fromUtf8(p->readAllStandardOutput()).split(QRegularExpression("[\r\n]+"), Qt::SkipEmptyParts))
            if (const QUrl u(line.trimmed()); u.isLocalFile() && (QFileInfo::exists(u.toLocalFile()) || QFileInfo(u.toLocalFile()).isSymLink())) from << QFileInfo(u.toLocalFile()).absoluteFilePath();
        copyInto(from, dir);
    });
    p->start("wl-paste", {"--no-newline", "--type", "text/uri-list"});
}
// Copia uno tras otro en segundo plano (el nombre libre se busca justo antes de cada copia)
void QuickTools::copyInto(const QStringList &from, const QString &dir) {
    struct Job { QStringList left, made; bool ok = true; };
    auto job = std::make_shared<Job>(Job{from, {}, true});
    auto next = std::make_shared<std::function<void()>>();
    const std::weak_ptr<std::function<void()>> again = next;      // sin que se retenga a sí misma
    const QPointer<QuickTools> me(this);
    *next = [me, job, dir, again] {
        const auto self = again.lock();
        if (job->left.isEmpty()) { if (me && !(job->made.isEmpty() && job->ok)) emit me->pasted(dir, job->made, job->ok); return; }
        const QFileInfo src(job->left.takeFirst());
        // Nombre libre como el Finder: «archivo copia», «archivo copia 2»…
        const QString ext = src.suffix().isEmpty() || src.completeBaseName().isEmpty() || src.isDir() ? QString() : "." + src.suffix();
        const QString stem = ext.isEmpty() ? src.fileName() : src.completeBaseName();
        QString dst = dir + "/" + src.fileName();
        for (int n = 1; QFileInfo::exists(dst) || QFileInfo(dst).isSymLink(); ++n) dst = dir + "/" + stem + (n == 1 ? QObject::tr(" copia") : QObject::tr(" copia %1").arg(n)) + ext;
        // Sin dueño a propósito: si se cierra la ventana, la copia en marcha acaba
        auto *cp = new QProcess;
        cp->setProcessChannelMode(QProcess::ForwardedChannels);
        const auto done = [job, dst, cp, self](bool ok) { cp->deleteLater(); if (ok) job->made << dst; else job->ok = false; (*self)(); };
        QObject::connect(cp, &QProcess::finished, cp, [done](int code, QProcess::ExitStatus st) { done(code == 0 && st == QProcess::NormalExit); });
        QObject::connect(cp, &QProcess::errorOccurred, cp, [done](QProcess::ProcessError er) { if (er == QProcess::FailedToStart) done(false); });
        cp->start("cp", {"-a", "--", src.absoluteFilePath(), dst});
    };
    (*next)();
}
QVariantMap QuickTools::fileInfo(const QString &path) const {
    const QFileInfo fi(path);
    if (!fi.exists()) return {};
    qint64 size = fi.size();
    if (fi.isDir()) { size = 0; QDirIterator it(path, QDir::Files | QDir::Hidden | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
                      int n = 0; while (it.hasNext() && n++ < 20000) { it.next(); size += it.fileInfo().size(); } }
    const QLocale l;
    // «viernes, 25 de diciembre de 2026, 12:33»: sin segundos ni zona horaria, que partían la línea por la mitad de la hora
    const auto when = [&](const QDateTime &t) { return QString("%1, %2").arg(l.toString(t.date(), QLocale::LongFormat), bcHour(t.time())); };
    return {{"name", fi.fileName()}, {"dir", fi.isDir()}, {"path", QString(fi.absolutePath()).replace(QDir::homePath(), "~")},
            {"size", FileBrowser::sizeText(size, false)}, {"modified", when(fi.lastModified())}, {"changed", QString("%1, %2").arg(l.toString(fi.lastModified().date(), "d MMM yyyy"), bcHour(fi.lastModified().time()))},
            {"created", when(fi.birthTime().isValid() ? fi.birthTime() : fi.lastModified())},
            {"kind", fi.isDir() ? QObject::tr("Carpeta") : FileBrowser::classText(fi)}};
}

QString QuickTools::systemVersion() const {
    // La pone el paquete bc-escritorio: sigue bien después de actualizar (os-release es de la imagen)
    QFile v(QStringLiteral("/usr/share/bc/version"));
    if (v.open(QIODevice::ReadOnly)) { const QString s = QString::fromUtf8(v.read(64)).trimmed(); if (!s.isEmpty()) return s; }
    QFile f(QStringLiteral("/etc/os-release"));
    if (f.open(QIODevice::ReadOnly))
        for (const QString &l : QString::fromUtf8(f.readAll()).split('\n'))
            if (l.startsWith("VERSION_ID=") || l.startsWith("VERSION=")) return l.section('=', 1).remove('"');
    return QStringLiteral("?");
}
// Almacenamiento por categorías (Ajustes ▸ General): «du» con prioridad baja, sin cruzar a otros discos
void QuickTools::scanStorage() {
    const QList<QPair<QString, QString>> dirs{
        {"documentos", QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation)},
        {"descargas", QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)},
        {"imagenes", QStandardPaths::writableLocation(QStandardPaths::PicturesLocation)},
        {"musica", QStandardPaths::writableLocation(QStandardPaths::MusicLocation)},
        {"videos", QStandardPaths::writableLocation(QStandardPaths::MoviesLocation)},
        {"papelera", QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash"},
        {"paquetes", QStringLiteral("/var/cache/pacman/pkg")}};
    QStringList args{"-n", "19", "du", "-sxk", "--"};
    QHash<QString, QString> key;
    for (const auto &d : dirs)
        if (QFileInfo(d.second).isDir() && d.second != QDir::homePath() && !key.contains(d.second)) { args << d.second; key.insert(d.second, d.first); }
    auto *p = new QProcess(this);
    const auto finish = [this, p, key] {
        QVariantMap m;
        for (const QString &l : QString::fromUtf8(p->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts))
            if (const QString k = key.value(l.section('\t', 1)); !k.isEmpty()) m[k] = l.section('\t', 0, 0).toLongLong() * 1024;
        emit storageScanned(m);
        p->deleteLater();
    };
    connect(p, &QProcess::finished, this, finish);   // «du» sale con 1 si no puede leer algo: lo leído vale
    connect(p, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) finish(); });
    p->setStandardErrorFile(QProcess::nullDevice());
    p->start("nice", args);
}
void QuickTools::checkUpdates() {
    const QString exe = QStandardPaths::findExecutable("checkupdates");
    if (exe.isEmpty()) { emit updatesChecked({}, false); return; }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code) {
        const QStringList l = QString::fromUtf8(p->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts);
        emit updatesChecked(l, code == 0 || code == 2);   // 2 = no hay actualizaciones
        p->deleteLater();
    });
    QTimer::singleShot(120000, p, [p] { if (p->state() != QProcess::NotRunning) p->kill(); });
    p->start(exe, {});
}

QVariantMap QuickTools::zoneTime(const QString &zone, double epochMs) {
    const QDateTime utc = QDateTime::fromMSecsSinceEpoch(qint64(epochMs), Qt::UTC);
    const QTimeZone tz(zone.toUtf8());
    if (!tz.isValid()) return {};
    const QDateTime there = utc.toTimeZone(tz), here = utc.toLocalTime();
    const int diffSec = tz.offsetFromUtc(utc) - here.offsetFromUtc();
    return {{"h", there.time().hour()}, {"m", there.time().minute()}, {"s", there.time().second()},
            {"dayDiff", int(here.date().daysTo(there.date()))}, {"diffMin", diffSec / 60}};
}

// ---- Cuentagotas -----------------------------------------------------------------------------
#include <QImage>
static QImage &pickImage(const QString &path) {
    static QString cached; static QImage img;
    if (path != cached) { img = QImage(path).convertToFormat(QImage::Format_RGB32); cached = path; }
    return img;
}
QStringList QuickTools::pixelGrid(const QString &path, int x, int y, int n) {
    QStringList out;
    const QImage &img = pickImage(path);
    if (img.isNull() || n <= 0 || n > 41) return out;
    out.reserve(n * n);
    const int h = n / 2;
    for (int j = -h; j <= h; ++j)
        for (int i = -h; i <= h; ++i) {
            const int px = x + i, py = y + j;
            out << (img.valid(px, py) ? QColor(img.pixel(px, py)).name().toUpper() : QStringLiteral("#000000"));
        }
    return out;
}
QSize QuickTools::imageSize(const QString &path) { return pickImage(path).size(); }
