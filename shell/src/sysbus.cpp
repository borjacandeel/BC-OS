#include "sysbus.h"
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusServiceWatcher>
#include <QDBusVariant>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QtMath>
#include <algorithm>
#include <cstring>
#include <linux/netlink.h>
#include <sys/inotify.h>
#include <sys/socket.h>
#include <unistd.h>

static const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
static const QString kOm = QStringLiteral("org.freedesktop.DBus.ObjectManager");

// ------------------------------------------------------------------------------------------ ObjectMirror
ObjectMirror::ObjectMirror(const QString &service, const QString &root, QObject *parent, bool start) : QObject(parent), m_service(service), m_root(root), m_start(start) {
    qDBusRegisterMetaType<DbusIfaces>();
    qDBusRegisterMetaType<DbusObjects>();
    m_settle.setSingleShot(true); m_settle.setInterval(120);
    connect(&m_settle, &QTimer::timeout, this, &ObjectMirror::fetch);
    m_note.setSingleShot(true); m_note.setInterval(60);
    connect(&m_note, &QTimer::timeout, this, &ObjectMirror::changed);
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.isConnected()) return;
    bus.connect(service, QString(), kProps, "PropertiesChanged", this, SLOT(onProps(QDBusMessage)));
    bus.connect(service, QString(), kOm, "InterfacesAdded", this, SLOT(onIfaces(QDBusMessage)));
    bus.connect(service, QString(), kOm, "InterfacesRemoved", this, SLOT(onIfaces(QDBusMessage)));
    auto *w = new QDBusServiceWatcher(service, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(w, &QDBusServiceWatcher::serviceRegistered, this, [this] { m_settle.start(); });
    connect(w, &QDBusServiceWatcher::serviceUnregistered, this, [this] { m_live = false; m_objs.clear(); emit changed(); });
    fetch();
}
void ObjectMirror::fetch() {
    if (m_busy) { m_again = true; return; }
    m_busy = true;
    QDBusMessage m = QDBusMessage::createMethodCall(m_service, m_root, kOm, "GetManagedObjects");
    m.setAutoStartService(m_start);   // preguntar no debe arrancar el servicio
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 8000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        m_busy = false;
        const QDBusMessage r = w->reply();
        m_live = r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty();
        m_objs = m_live ? qdbus_cast<DbusObjects>(r.arguments().at(0)) : DbusObjects();
        if (m_again) { m_again = false; m_settle.start(); }
        emit changed();
    });
}
void ObjectMirror::onProps(const QDBusMessage &m) {
    const QList<QVariant> a = m.arguments();
    if (a.size() < 2) return;
    // Se aplica sobre la copia, sin volver a consultar (NetworkManager avisa a menudo: potencia de cada red cercana…)
    auto it = m_objs.find(QDBusObjectPath(m.path()));
    if (it == m_objs.end()) { if (m_live) m_settle.start(); return; }
    QVariantMap &props = (*it)[a[0].toString()];
    const QVariantMap now = qdbus_cast<QVariantMap>(a[1]);
    bool any = false;
    for (auto p = now.cbegin(); p != now.cend(); ++p) {
        if (p.key() == "LastSeen" || p.key() == "Bitrate" || p.key() == "RSSI") { props[p.key()] = p.value(); continue; }   // no se enseñan
        props[p.key()] = p.value();
        any = true;
    }
    for (const QString &k : a.value(2).toStringList()) { props.remove(k); any = true; }
    if (any && !m_note.isActive()) m_note.start();
}
void ObjectMirror::onIfaces(const QDBusMessage &) { m_settle.start(); }
void ObjectMirror::call(const QString &path, const QString &iface, const QString &method, const QVariantList &args, std::function<void(bool)> done, int timeoutMs) {
    QDBusMessage m = QDBusMessage::createMethodCall(m_service, path, iface, method);
    m.setArguments(args);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, timeoutMs), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, done] { w->deleteLater(); m_error = w->isError() ? w->error().name() : QString(); if (done) done(!w->isError()); });
}
void ObjectMirror::set(const QString &path, const QString &iface, const QString &prop, const QVariant &v, std::function<void(bool)> done) {
    call(path, kProps, "Set", {iface, prop, QVariant::fromValue(QDBusVariant(v))}, done);
}

// ------------------------------------------------------------------------------------------ Red
static const QString kNm = QStringLiteral("org.freedesktop.NetworkManager");
static const QDBusObjectPath kNmPath(QStringLiteral("/org/freedesktop/NetworkManager"));
static QString objPath(const QVariant &v) { return v.canConvert<QDBusObjectPath>() ? v.value<QDBusObjectPath>().path() : QString(); }

static DbusIfaces at(const DbusObjects &o, const QString &path) { return path.size() > 1 ? o.value(QDBusObjectPath(path)) : DbusIfaces(); }

NetLive::NetLive(QObject *parent) : QObject(parent), m_mirror(kNm, "/org/freedesktop") { connect(&m_mirror, &ObjectMirror::changed, this, &NetLive::changed); }
NetLive *NetLive::instance() { static NetLive *p = new NetLive(QCoreApplication::instance()); return p; }

NetLive::State NetLive::read(const DbusObjects &o) {
    State s;
    s.wifiEnabled = o.value(kNmPath).value(kNm).value("WirelessEnabled").toBool();
    for (const DbusIfaces &d : o) {
        const QVariantMap dev = d.value(kNm + ".Device");
        const uint type = dev.value("DeviceType").toUInt();      // 1 cable, 2 Wi-Fi
        if (type != 1 && type != 2) continue;
        if (type == 2) s.hasWifi = true;
        if (dev.value("State").toUInt() != 100) continue;         // 100 = conectado
        const bool wired = type == 1;
        if (s.online && (s.wired || !wired)) continue;            // con cable y Wi-Fi a la vez manda el cable
        s.online = true;
        s.wired = wired;
        s.connection = at(o, objPath(dev.value("ActiveConnection"))).value(kNm + ".Connection.Active").value("Id").toString();
    }
    for (const DbusIfaces &d : o) {
        const QString ap = objPath(d.value(kNm + ".Device.Wireless").value("ActiveAccessPoint"));
        if (ap.size() > 1) s.signal = at(o, ap).value(kNm + ".AccessPoint").value("Strength", -1).toInt();
    }
    return s;
}
QVariantList NetLive::networks(const DbusObjects &o) {
    QString active;
    for (const DbusIfaces &d : o) { const QString ap = objPath(d.value(kNm + ".Device.Wireless").value("ActiveAccessPoint")); if (ap.size() > 1) active = ap; }
    QMap<QString, QVariantMap> by;
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        const QVariantMap ap = it.value().value(kNm + ".AccessPoint");
        const QString ssid = QString::fromUtf8(ap.value("Ssid").toByteArray());
        if (ssid.isEmpty()) continue;
        const bool on = it.key().path() == active;
        const int sig = ap.value("Strength").toInt();
        QVariantMap &n = by[ssid];                                // un mismo nombre con varios puntos: el que más llega
        if (!n.isEmpty() && !on && (n.value("active").toBool() || n.value("signal").toInt() >= sig)) continue;
        n = {{"ssid", ssid}, {"signal", sig}, {"active", on},
             {"secure", (ap.value("Flags").toUInt() & 1) || ap.value("WpaFlags").toUInt() || ap.value("RsnFlags").toUInt()}};
    }
    QList<QVariantMap> l = by.values();
    std::stable_sort(l.begin(), l.end(), [](const QVariantMap &a, const QVariantMap &b) {
        if (a["active"].toBool() != b["active"].toBool()) return a["active"].toBool();
        return a["signal"].toInt() > b["signal"].toInt(); });
    QVariantList out;
    for (const QVariantMap &m : l) out << m;
    return out;
}
void NetLive::setWifi(bool on) { m_mirror.set(kNmPath.path(), kNm, "WirelessEnabled", on); }
void NetLive::scan() {
    for (auto it = objects().cbegin(); it != objects().cend(); ++it)
        if (it.value().contains(kNm + ".Device.Wireless")) m_mirror.call(it.key().path(), kNm + ".Device.Wireless", "RequestScan", {QVariantMap()});
}

// ------------------------------------------------------------------------------------------ Bluetooth
static const QString kAd = QStringLiteral("org.bluez.Adapter1"), kDev = QStringLiteral("org.bluez.Device1");
BtLive::BtLive(QObject *parent) : QObject(parent), m_mirror("org.bluez", "/") {
    connect(&m_mirror, &ObjectMirror::changed, this, &BtLive::changed);
    m_stop.setSingleShot(true); m_stop.setInterval(10000);
    connect(&m_stop, &QTimer::timeout, this, [this] { if (!adapter().isEmpty()) m_mirror.call(adapter(), kAd, "StopDiscovery", {}); });
}
BtLive *BtLive::instance() { static BtLive *p = new BtLive(QCoreApplication::instance()); return p; }
bool BtLive::hardware() { return !QDir("/sys/class/bluetooth").entryList(QDir::Dirs | QDir::NoDotAndDotDot).isEmpty(); }
bool BtLive::available(const DbusObjects &o, bool *on) {
    bool any = false, power = false;
    for (const DbusIfaces &d : o) if (d.contains(kAd)) { any = true; power = power || d.value(kAd).value("Powered").toBool(); }
    if (on) *on = power;
    return any;
}
QVariantList BtLive::devices(const DbusObjects &o) {
    QList<QVariantMap> l;
    for (const DbusIfaces &d : o) {
        const QVariantMap p = d.value(kDev);
        // Sin nombre propio solo hay una dirección («4C-87-…»): son balizas cercanas, no algo que el usuario reconozca
        if (p.isEmpty() || (!p.contains("Name") && !p.value("Paired").toBool())) continue;
        l << QVariantMap{{"mac", p.value("Address")}, {"name", p.value("Alias", p.value("Name"))}, {"connected", p.value("Connected").toBool()}, {"paired", p.value("Paired").toBool()}};
    }
    std::stable_sort(l.begin(), l.end(), [](const QVariantMap &a, const QVariantMap &b) {
        const int x = a["connected"].toBool() * 2 + a["paired"].toBool(), y = b["connected"].toBool() * 2 + b["paired"].toBool();
        return x != y ? x > y : a["name"].toString().localeAwareCompare(b["name"].toString()) < 0; });
    QVariantList out;
    for (const QVariantMap &m : l) out << m;
    return out;
}
QString BtLive::adapter() const { for (auto it = objects().cbegin(); it != objects().cend(); ++it) if (it.value().contains(kAd)) return it.key().path(); return {}; }
void BtLive::setPowered(bool on) {
    const QString a = adapter();
    if (a.isEmpty()) return;
    m_mirror.set(a, kAd, "Powered", on, [this, a, on](bool ok) {
        if (ok || !on) return;
        // Bloqueado por rfkill (modo avión, tecla del portátil): se desbloquea y se intenta otra vez
        QProcess::startDetached("rfkill", {"unblock", "bluetooth"});
        QTimer::singleShot(600, this, [this, a] { m_mirror.set(a, kAd, "Powered", true); });
    });
}
void BtLive::scan() { const QString a = adapter(); if (a.isEmpty()) return; m_mirror.call(a, kAd, "StartDiscovery", {}); m_stop.start(); }
bool BtLive::connectDevice(const QString &mac, bool on, std::function<void(bool)> done) {
    for (auto it = objects().cbegin(); it != objects().cend(); ++it) {
        const QVariantMap p = it.value().value(kDev);
        if (p.value("Address").toString().compare(mac, Qt::CaseInsensitive) != 0) continue;
        if (on && !p.value("Paired").toBool()) return false;      // emparejar necesita un agente: lo hace bluetoothctl
        m_mirror.call(it.key().path(), kDev, on ? "Connect" : "Disconnect", {}, done, 40000);
        return true;
    }
    return false;
}

// ------------------------------------------------------------------------------------------ Reproductores (MPRIS)
static const QString kMpris = QStringLiteral("org.mpris.MediaPlayer2."), kPlayer = QStringLiteral("org.mpris.MediaPlayer2.Player"), kMpath = QStringLiteral("/org/mpris/MediaPlayer2");
MediaLive::MediaLive(QObject *parent) : QObject(parent) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;
    m_live = true;
    bus.connect(QString(), kMpath, kProps, "PropertiesChanged", this, SLOT(onProps(QDBusMessage)));
    bus.connect("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged", this, SLOT(onOwner(QString, QString, QString)));
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames")), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
        w->deleteLater();
        for (const QString &n : QDBusPendingReply<QStringList>(*w).value()) if (n.startsWith(kMpris)) add(n);
    });
}
MediaLive *MediaLive::instance() { static MediaLive *p = new MediaLive(QCoreApplication::instance()); return p; }
void MediaLive::add(const QString &service) {
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "GetNameOwner");
    m << service;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, service] { w->deleteLater(); const QString o = QDBusPendingReply<QString>(*w).value(); if (!o.isEmpty()) load(service, o); });
}
void MediaLive::load(const QString &service, const QString &owner) {
    m_players[owner].service = service;
    QDBusMessage m = QDBusMessage::createMethodCall(service, kMpath, kProps, "GetAll");
    m << kPlayer;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 4000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, owner] {
        w->deleteLater();
        if (w->isError() || !m_players.contains(owner)) return;
        Player &p = m_players[owner];
        p.props = QDBusPendingReply<QVariantMap>(*w).value();
        p.stamp = QDateTime::currentMSecsSinceEpoch();
        emit changed();
    });
}
void MediaLive::onOwner(const QString &name, const QString &before, const QString &now) {
    if (!name.startsWith(kMpris)) return;
    if (!before.isEmpty() && m_players.remove(before)) emit changed();
    if (!now.isEmpty()) load(name, now);
}
void MediaLive::onProps(const QDBusMessage &m) {
    auto it = m_players.find(m.service());
    const QList<QVariant> a = m.arguments();
    if (it == m_players.end() || a.size() < 2 || a[0].toString() != kPlayer) return;
    const QVariantMap before = media(), now = qdbus_cast<QVariantMap>(a[1]);
    for (auto p = now.cbegin(); p != now.cend(); ++p) it->props[p.key()] = p.value();
    if (now.contains("PlaybackStatus") || now.contains("Metadata")) it->stamp = QDateTime::currentMSecsSinceEpoch();
    if (media() != before) emit changed();
}
// El que suena; si no suena ninguno, el último que cambió
QString MediaLive::current() const {
    QString best; qint64 top = -1;
    for (auto it = m_players.cbegin(); it != m_players.cend(); ++it) {
        if (!describe(it->props).value("available").toBool()) continue;
        const qint64 v = it->stamp + (it->props.value("PlaybackStatus").toString() == "Playing" ? qint64(1) << 60 : 0);
        if (v > top) { top = v; best = it.key(); }
    }
    return best;
}
QVariantMap MediaLive::describe(const QVariantMap &p) {
    const QVariantMap md = qdbus_cast<QVariantMap>(p.value("Metadata"));
    const QString title = md.value("xesam:title").toString();
    const QVariant ar = md.value("xesam:artist");
    const QString artist = ar.canConvert<QStringList>() ? ar.toStringList().join(", ") : ar.toString();
    if (title.isEmpty()) return {{"available", false}, {"playing", false}, {"title", ""}, {"artist", ""}, {"art", ""}};
    return {{"available", true}, {"playing", p.value("PlaybackStatus").toString() == "Playing"}, {"title", title}, {"artist", artist}, {"art", md.value("mpris:artUrl").toString()}};
}
QVariantMap MediaLive::media() const { return describe(m_players.value(current()).props); }
bool MediaLive::command(const QString &cmd) {
    const QString c = current(), method = cmd == "next" ? "Next" : cmd == "previous" ? "Previous" : cmd == "play-pause" ? "PlayPause" : "";
    if (c.isEmpty() || method.isEmpty()) return false;
    QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(m_players.value(c).service, kMpath, kPlayer, method));
    return true;
}

// ------------------------------------------------------------------------------------------ Núcleo
KernelLive *KernelLive::instance() { static KernelLive *p = new KernelLive(QCoreApplication::instance()); return p; }
QString KernelLive::subsystem(const QByteArray &ev) {
    const int i = ev.indexOf(QByteArray("\0SUBSYSTEM=", 11));
    return i < 0 ? QString() : QString::fromLatin1(ev.constData() + i + 11);
}
KernelLive::KernelLive(QObject *parent) : QObject(parent) {
    const int fd = ::socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC | SOCK_NONBLOCK, NETLINK_KOBJECT_UEVENT);
    sockaddr_nl a{};
    a.nl_family = AF_NETLINK; a.nl_groups = 1;
    if (fd >= 0 && ::bind(fd, reinterpret_cast<sockaddr *>(&a), sizeof a) == 0) {
        m_nl = fd;
        auto *n = new QSocketNotifier(fd, QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, [this] {
            char buf[8192];
            bool pw = false, bl = false, cam = false;
            for (;;) {
                sockaddr_nl from{}; socklen_t fl = sizeof from;
                const ssize_t k = ::recvfrom(m_nl, buf, sizeof buf, 0, reinterpret_cast<sockaddr *>(&from), &fl);
                if (k <= 0) break;
                if (from.nl_pid != 0) continue;                   // solo lo que manda el núcleo
                const QString s = subsystem(QByteArray(buf, int(k)));
                pw |= s == "power_supply"; bl |= s == "backlight"; cam |= s == "video4linux";
            }
            if (pw) emit power();
            if (bl) emit backlight();
            if (cam) { watchCameras(); emit camera(); }
        });
    } else if (fd >= 0) ::close(fd);
    m_ino = ::inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
    if (m_ino >= 0) {
        auto *n = new QSocketNotifier(m_ino, QSocketNotifier::Read, this);
        auto *t = new QTimer(this);
        t->setSingleShot(true); t->setInterval(250);
        connect(t, &QTimer::timeout, this, &KernelLive::camera);
        connect(n, &QSocketNotifier::activated, this, [this, t] { char b[4096]; while (::read(m_ino, b, sizeof b) > 0) {} t->start(); });
        watchCameras();
    }
}
void KernelLive::watchCameras() {
    if (m_ino < 0) return;
    for (const QString &v : QDir("/dev").entryList({"video*"}, QDir::System)) ::inotify_add_watch(m_ino, QFile::encodeName("/dev/" + v), IN_OPEN | IN_CLOSE);
}
static QString lightDir(const QString &root) { const QStringList l = QDir(root).entryList(QDir::Dirs | QDir::NoDotAndDotDot); return l.isEmpty() ? QString() : l.first(); }
static int readInt(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll().trimmed().toInt() : 0; }
double KernelLive::brightness(const QString &root) {
    const QString d = lightDir(root);
    const int max = d.isEmpty() ? 0 : readInt(root + '/' + d + "/max_brightness");
    return max > 0 ? qBound(0.0, double(readInt(root + '/' + d + "/brightness")) / max, 1.0) : -1;
}
void KernelLive::setBrightness(double v) {
    const QString root = "/sys/class/backlight", d = lightDir(root);
    auto fallback = [v] { QProcess::startDetached("brightnessctl", {"set", QString::number(qRound(v * 100)) + "%"}); };
    QDBusConnection bus = QDBusConnection::systemBus();
    if (d.isEmpty() || !bus.isConnected()) { fallback(); return; }
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.login1", "/org/freedesktop/login1/session/auto", "org.freedesktop.login1.Session", "SetBrightness");
    m << QStringLiteral("backlight") << d << uint(qRound(v * readInt(root + '/' + d + "/max_brightness")));
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(m, 3000), QCoreApplication::instance());
    QObject::connect(w, &QDBusPendingCallWatcher::finished, w, [w, fallback] { w->deleteLater(); if (w->isError()) fallback(); });
}
