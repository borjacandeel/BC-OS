#include "systemstatus.h"
#include "pulse.h"
#include "sysbus.h"
#include <QCoreApplication>
#include <QPointer>
#include <QThreadPool>
#include <QTimer>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QStandardPaths>
#include <QtMath>

namespace {
QString find(const QString &p) { return QStandardPaths::findExecutable(p); }
QString readFile(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.readAll()).trimmed();
}
QStringList splitNm(const QString &line) {
    QStringList out;
    QString cur;
    for (int i = 0; i < line.size(); ++i) {
        if (line[i] == '\\' && i + 1 < line.size()) { cur += line[++i]; continue; }
        if (line[i] == ':') { out << cur; cur.clear(); continue; }
        cur += line[i];
    }
    out << cur;
    return out;
}
}  // namespace

SystemStatus::SystemStatus(QObject *parent) : QObject(parent) {
    m_dnd = QSettings("BC-OS", "bc-shell").value("noMolestar", false).toBool();
}

void SystemStatus::begin() {
    connect(PulseLive::instance(), &PulseLive::changed, this, &SystemStatus::readAudio);
    connect(NetLive::instance(), &NetLive::changed, this, &SystemStatus::readNet);
    if (BtLive::hardware()) connect(BtLive::instance(), &BtLive::changed, this, &SystemStatus::readBt);
    KernelLive *k = KernelLive::instance();
    connect(k, &KernelLive::power, this, &SystemStatus::readBattery);
    connect(k, &KernelLive::backlight, this, &SystemStatus::readLight);
    connect(k, &KernelLive::camera, this, &SystemStatus::readCamera);
    connect(&m_timer, &QTimer::timeout, this, &SystemStatus::refresh);
    readBattery(); readLight(); readCamera(); readAudio(); readNet();
    m_timer.setInterval(5000);
    m_timer.start();
    // Los servicios contestan en milisegundos: solo después se ve si hace falta preguntar con las órdenes de reserva
    QTimer::singleShot(400, this, &SystemStatus::refresh);
}

void SystemStatus::readAudio() {
    const PulseLive *p = PulseLive::instance();
    if (!p->live()) return;
    if (p->hasSink() == m_audio && p->volume() == m_volume && p->muted() == m_muted && p->micInUse() == m_mic) return;
    m_audio = p->hasSink(); m_volume = p->volume(); m_muted = p->muted(); m_mic = p->micInUse();
    emit changed();
}
void SystemStatus::readNet() {
    if (!NetLive::instance()->live()) return;
    const NetLive::State n = NetLive::read(NetLive::instance()->objects());
    if (n.hasWifi == m_hasWifi && n.wifiEnabled == m_wifiEnabled && n.online == m_online && n.wired == m_wired && n.connection == m_connection
        && signalBars(n.signal) == signalBars(m_signal) && (n.signal < 0) == (m_signal < 0)) { m_signal = n.signal; return; }   // solo si se nota en el icono
    m_hasWifi = n.hasWifi; m_wifiEnabled = n.wifiEnabled; m_online = n.online; m_wired = n.wired; m_connection = n.connection; m_signal = n.signal;
    emit changed();
}
void SystemStatus::readBt() {
    if (!BtLive::instance()->live()) return;
    bool on = false;
    const bool avail = BtLive::available(BtLive::instance()->objects(), &on);
    if (avail != m_btAvailable || on != m_btOn) { m_btAvailable = avail; m_btOn = on; emit changed(); }
}
void SystemStatus::readLight() {
    const double v = KernelLive::brightness();
    if (v < 0) return;
    if (!m_hasBacklight || qAbs(v - m_brightness) > 0.005) { m_hasBacklight = true; m_brightness = v; emit changed(); }
}

SystemStatus::Volume SystemStatus::parseWpctl(const QString &out) {
    static const QRegularExpression re(R"(Volume:\s*([0-9]*\.?[0-9]+))");
    Volume v;
    const auto m = re.match(out);
    if (!m.hasMatch()) return v;
    v.ok = true;
    v.value = qBound(0.0, m.captured(1).toDouble(), 1.5);
    v.muted = out.contains("[MUTED]");
    return v;
}

SystemStatus::Net SystemStatus::parseNmcliDevices(const QString &out) {
    Net n;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = splitNm(line);
        if (f.size() < 3) continue;
        const QString type = f[1], state = f[2], conn = f.value(3);
        if (type == "wifi") n.hasWifi = true;
        if ((type == "wifi" || type == "ethernet") && state.startsWith("connected") && !n.online) {
            n.online = true;
            n.wired = (type == "ethernet");
            n.connection = conn;
        }
    }
    return n;
}

int SystemStatus::parseNmcliSignal(const QString &out) {
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = splitNm(line);
        if (f.size() >= 2 && f[0] == "yes") return f[1].toInt();
    }
    return -1;
}

int SystemStatus::signalBars(int p) {
    if (p < 0) return 0;
    if (p >= 75) return 3;
    if (p >= 50) return 2;
    if (p >= 25) return 1;
    return 0;
}

bool SystemStatus::parseBluetoothPowered(const QString &out) {
    return out.contains(QRegularExpression(R"(Powered:\s*yes)"));
}

void SystemStatus::parseBrightnessctl(const QString &out, bool &ok, double &frac) {
    // brightnessctl -m: dispositivo,clase,actual,porcentaje%,máximo
    const QStringList f = out.trimmed().split(',');
    ok = f.size() >= 5;
    if (ok) frac = qBound(0.0, f[3].chopped(f[3].endsWith('%') ? 1 : 0).toDouble() / 100.0, 1.0);
}

void SystemStatus::run(const QString &program, const QStringList &args, std::function<void(int, const QString &)> done) {
    const QString exe = find(program);
    if (exe.isEmpty()) { done(-1, {}); return; }
    const QString key = exe + ' ' + args.join(' ');
    if (m_running.contains(key)) return;      // la consulta anterior aún no ha terminado (p. ej. nmcli colgado)
    m_running.insert(key);
    // En un hilo aparte: lanzar un proceso duplica el panel entero (fork) y, en el hilo de la interfaz, eso costaba un
    // fotograma cada 5 s (volumen, micrófono) y varios cada 15 s (red, Bluetooth, brillo)
    // Grupo propio (2 hilos): una orden colgada (nmcli) no ocupa los hilos del cristal y de las imágenes
    static QThreadPool *pool = [] { auto *tp = new QThreadPool(QCoreApplication::instance()); tp->setMaxThreadCount(2); return tp; }();
    QPointer<SystemStatus> self(this);
    pool->start([self, exe, args, done, key] {
        QProcess p;
        p.start(exe, args);
        int code = -1;
        QString out;
        if (p.waitForStarted(3000)) {
            if (p.waitForFinished(10000)) { code = p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1; out = QString::fromUtf8(p.readAllStandardOutput()); }
            else { p.kill(); p.waitForFinished(1000); }
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, done, key, code, out] {
            if (!self) return;
            self->m_running.remove(key);
            done(code, out);
        }, Qt::QueuedConnection);
    });
}

void SystemStatus::readBattery() {
    const int p0 = m_batteryPercent; const bool c0 = m_batteryCharging, h0 = m_hasBattery;
    bool found = false;
    const QDir d(qEnvironmentVariable("BC_POWER_SUPPLY_DIR", QStringLiteral("/sys/class/power_supply")));   // (otra carpeta: pruebas y capturas)
    for (const QString &n : d.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (readFile(d.filePath(n + "/type")) != "Battery") continue;
        found = true;
        m_batteryPercent = readFile(d.filePath(n + "/capacity")).toInt();
        const QString st = readFile(d.filePath(n + "/status"));
        m_batteryCharging = st == "Charging" || st == "Full";
        break;
    }
    m_hasBattery = found;
    // Avisar si cambia (antes dependía de que otra lectura emitiera «changed»: la batería podía quedarse sin actualizar)
    if (p0 != m_batteryPercent || c0 != m_batteryCharging || h0 != m_hasBattery) emit changed();
}

bool SystemStatus::cameraInUse() {
    // ¿Algún proceso del usuario tiene abierta una cámara (/dev/video*)? Sin cámaras no se recorre nada
    if (QDir("/dev").entryList({"video*"}, QDir::System).isEmpty()) return false;
    const QStringList pids = QDir("/proc").entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &pid : pids) {
        if (pid.isEmpty() || !pid.at(0).isDigit()) continue;
        QDir fd("/proc/" + pid + "/fd");
        for (const QFileInfo &f : fd.entryInfoList(QDir::Files | QDir::System | QDir::NoDotAndDotDot))
            if (f.symLinkTarget().startsWith("/dev/video")) return true;
    }
    return false;
}

void SystemStatus::readCamera() {
    // Recorre /proc/*/fd de todos los procesos: en un hilo aparte, y solo cuando se abre o se cierra una cámara
    if (m_camBusy) return;
    m_camBusy = true;
    QPointer<SystemStatus> self(this);
    QThreadPool::globalInstance()->start([self] {
        const bool cam = cameraInUse();
        QMetaObject::invokeMethod(qApp, [self, cam] {
            if (!self) return;
            self->m_camBusy = false;
            if (cam != self->m_cam) { self->m_cam = cam; emit self->changed(); }
        }, Qt::QueuedConnection);
    });
}

// Repaso de seguridad: la batería (no todos los equipos avisan de cada 1 %) y, si falta algún servicio, sus órdenes
void SystemStatus::refresh() {
    if (!m_started) { ensure(); return; }
    const bool pulse = PulseLive::instance()->live(), net = NetLive::instance()->live(), cam = KernelLive::instance()->cameraLive();
    readBattery();
    readLight();
    if (!cam) readCamera();
    if (!pulse) refreshAudio();
    if (m_tick++ % 3 == 0) refreshSlow();
    m_timer.setInterval(pulse && net && cam ? 60000 : 5000);
}

void SystemStatus::refreshAudio() {
    run("pactl", {"list", "short", "source-outputs"}, [this](int code, const QString &out) {
        const bool mic = code == 0 && !out.trimmed().isEmpty();
        if (mic != m_mic) { m_mic = mic; emit changed(); }
    });
    run("wpctl", {"get-volume", "@DEFAULT_AUDIO_SINK@"}, [this](int code, const QString &out) {
        const Volume v = code == 0 ? parseWpctl(out) : Volume();
        if (v.ok != m_audio || v.value != m_volume || v.muted != m_muted) {
            m_audio = v.ok; m_volume = v.value; m_muted = v.muted;
            emit changed();
        }
    });
}

void SystemStatus::refreshSlow() {
    if (!NetLive::instance()->live()) run("nmcli", {"-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"}, [this](int code, const QString &out) {
        const Net n = code == 0 ? parseNmcliDevices(out) : Net();
        if (n.hasWifi != m_hasWifi || n.online != m_online || n.wired != m_wired || n.connection != m_connection) {
            const bool found = n.hasWifi && !m_hasWifi;
            m_hasWifi = n.hasWifi; m_online = n.online; m_wired = n.wired; m_connection = n.connection;
            emit changed();
            if (found) refreshWifi();   // sin esperar a la vuelta siguiente: al entrar, el Wi-Fi salía apagado unos segundos
        }
    });
    if (m_hasWifi && !NetLive::instance()->live()) refreshWifi();
    if (BtLive::hardware() && !BtLive::instance()->live()) {
        run("bluetoothctl", {"show"}, [this](int code, const QString &out) {
            const bool avail = code == 0 && out.contains("Controller");
            const bool on = avail && parseBluetoothPowered(out);
            if (avail != m_btAvailable || on != m_btOn) { m_btAvailable = avail; m_btOn = on; emit changed(); }
        });
    }
    if (KernelLive::brightness() < 0) run("brightnessctl", {"-c", "backlight", "-m"}, [this](int code, const QString &out) {
        bool ok = false; double frac = 0;
        if (code == 0) parseBrightnessctl(out, ok, frac);
        if (ok != m_hasBacklight || (ok && qAbs(frac - m_brightness) > 0.005)) {
            m_hasBacklight = ok; m_brightness = frac; emit changed();
        }
    });
}

void SystemStatus::refreshWifi() {
    run("nmcli", {"radio", "wifi"}, [this](int code, const QString &out) {
        const bool on = code == 0 && out.trimmed() == "enabled";
        if (on != m_wifiEnabled) { m_wifiEnabled = on; emit changed(); }
    });
    // «--rescan no»: sin esto nmcli escanea la radio cada ~30 s (cortes de latencia en el Wi-Fi)
    run("nmcli", {"-t", "-f", "ACTIVE,SIGNAL,SSID", "device", "wifi", "list", "--rescan", "no"}, [this](int code, const QString &out) {
        const int s = code == 0 ? parseNmcliSignal(out) : -1;
        if (s != m_signal) { m_signal = s; emit changed(); }
    });
}

void SystemStatus::setVolume(double v) {
    v = qBound(0.0, v, 1.0);
    m_volume = v;
    emit changed();
    if (PulseLive::instance()->live()) { PulseLive::instance()->setVolume(v); return; }
    run("wpctl", {"set-volume", "@DEFAULT_AUDIO_SINK@", QString::number(v, 'f', 2)}, [](int, const QString &) {});
}

void SystemStatus::toggleMute() {
    m_muted = !m_muted;
    emit changed();
    if (PulseLive::instance()->live()) { PulseLive::instance()->toggleMute(); return; }
    run("wpctl", {"set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"}, [](int, const QString &) {});
}

void SystemStatus::setWifi(bool on) {
    m_wifiEnabled = on;
    emit changed();
    if (NetLive::instance()->live()) { NetLive::instance()->setWifi(on); return; }
    run("nmcli", {"radio", "wifi", on ? "on" : "off"}, [this](int, const QString &) { m_tick = 0; refresh(); });
}

void SystemStatus::setBrightness(double v) {
    v = qBound(0.05, v, 1.0);
    m_brightness = v;
    emit changed();
    if (KernelLive::brightness() >= 0) { KernelLive::setBrightness(v); return; }
    run("brightnessctl", {"set", QString::number(qRound(v * 100)) + "%"}, [](int, const QString &) {});
}

void SystemStatus::setBluetooth(bool on) {
    m_btOn = on;
    emit changed();
    if (BtLive::hardware() && BtLive::instance()->live()) { BtLive::instance()->setPowered(on); return; }
    run("bluetoothctl", {"power", on ? "on" : "off"}, [this](int, const QString &) { m_tick = 0; refresh(); });
}

void SystemStatus::setDnd(bool on) {
    if (on == m_dnd) return;
    m_dnd = on;
    QSettings("BC-OS", "bc-shell").setValue("noMolestar", on);
    emit changed();
}
