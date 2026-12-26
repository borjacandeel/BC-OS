#include "../src/volumes.h"
// Estado por avisos (sysbus.h) contra servicios simulados: NetworkManager, BlueZ y un reproductor MPRIS en un bus privado.
// Se ejecuta con dbus-run-session; el bus «del sistema» es el mismo (DBUS_SYSTEM_BUS_ADDRESS se fija en main).
#include <QPainter>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusVariant>
#include <QDBusVirtualObject>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include "../src/sysbus.h"
#include "../src/espera.h"
#include "../src/miniprovider.h"
#include <QGuiApplication>

static const QString NM = "org.freedesktop.NetworkManager", PROPS = "org.freedesktop.DBus.Properties";

// Servicio de mentira: responde GetManagedObjects, Get/GetAll/Set y apunta el resto de llamadas
class Fake : public QDBusVirtualObject {
public:
    Fake(const QString &service) : bus(QDBusConnection::connectToBus(QDBusConnection::SessionBus, service)) {
        bus.registerVirtualObject("/", this, QDBusConnection::SubPath);
        bus.registerService(service);
    }
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &m, const QDBusConnection &c) override {
        const QList<QVariant> a = m.arguments();
        calls << m.path() + " " + m.member();
        if (m.member() == "Mount") { quiet &= qdbus_cast<QVariantMap>(a.value(0)).value("auth.no_user_interaction").toBool(); if (refuse-- > 0) return c.send(m.createErrorReply("org.freedesktop.UDisks2.Error.NotAuthorized", "no")); }
        if (m.member() == "GetManagedObjects") return c.send(m.createReply(QVariant::fromValue(objs)));
        if (m.member() == "GetAll") return c.send(m.createReply(QVariant::fromValue(objs.value(QDBusObjectPath(m.path())).value(a[0].toString()))));
        if (m.member() == "Set") { c.send(m.createReply()); change(m.path(), a[0].toString(), {{a[1].toString(), a[2].value<QDBusVariant>().variant()}}); return true; }
        return c.send(m.createReply());
    }
    void change(const QString &path, const QString &iface, const QVariantMap &v) {
        for (auto it = v.cbegin(); it != v.cend(); ++it) objs[QDBusObjectPath(path)][iface][it.key()] = it.value();
        QDBusMessage s = QDBusMessage::createSignal(path, PROPS, "PropertiesChanged");
        s << iface << v << QStringList();
        bus.send(s);
    }
    void added(const QString &path) {
        QDBusMessage s = QDBusMessage::createSignal("/org/freedesktop", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded");
        s << QVariant::fromValue(QDBusObjectPath(path)) << QVariant::fromValue(objs.value(QDBusObjectPath(path)));
        bus.send(s);
    }
    QDBusConnection bus;
    DbusObjects objs;
    QStringList calls; int refuse = 0; bool quiet = true;
};

class TstVivo : public QObject {
    Q_OBJECT
    Fake *nm = nullptr, *bz = nullptr;
    static QVariant path(const QString &p) { return QVariant::fromValue(QDBusObjectPath(p)); }
    static QVariantMap ap(const QByteArray &ssid, int sig, uint rsn) { return {{"Ssid", ssid}, {"Strength", QVariant::fromValue(uchar(sig))}, {"Flags", 0u}, {"WpaFlags", 0u}, {"RsnFlags", rsn}}; }
private slots:
    void initTestCase() {
        qDBusRegisterMetaType<DbusIfaces>();
        qDBusRegisterMetaType<DbusObjects>();
        nm = new Fake(NM);
        const QString b = "/org/freedesktop/NetworkManager";
        nm->objs[QDBusObjectPath(b)][NM] = {{"WirelessEnabled", true}};
        nm->objs[QDBusObjectPath(b + "/Devices/1")][NM + ".Device"] = {{"DeviceType", 14u}, {"State", 100u}};   // lo
        auto &w = nm->objs[QDBusObjectPath(b + "/Devices/2")];
        w[NM + ".Device"] = {{"DeviceType", 2u}, {"State", 100u}, {"ActiveConnection", path(b + "/ActiveConnection/1")}};
        w[NM + ".Device.Wireless"] = {{"ActiveAccessPoint", path(b + "/AccessPoint/1")}};
        nm->objs[QDBusObjectPath(b + "/ActiveConnection/1")][NM + ".Connection.Active"] = {{"Id", "Casa"}};
        nm->objs[QDBusObjectPath(b + "/AccessPoint/1")][NM + ".AccessPoint"] = ap("Casa", 62, 0x188);
        nm->objs[QDBusObjectPath(b + "/AccessPoint/2")][NM + ".AccessPoint"] = ap("Casa", 90, 0x188);
        nm->objs[QDBusObjectPath(b + "/AccessPoint/3")][NM + ".AccessPoint"] = ap("Cafetería", 71, 0);
        nm->objs[QDBusObjectPath(b + "/AccessPoint/4")][NM + ".AccessPoint"] = ap("", 99, 0);
        bz = new Fake("org.bluez");
        bz->objs[QDBusObjectPath("/org/bluez/hci0")]["org.bluez.Adapter1"] = {{"Powered", false}};
        bz->objs[QDBusObjectPath("/org/bluez/hci0/dev_1")]["org.bluez.Device1"] = {{"Address", "AA:BB:CC:DD:EE:01"}, {"Name", "Ratón"}, {"Alias", "Ratón"}, {"Connected", false}, {"Paired", true}};
        bz->objs[QDBusObjectPath("/org/bluez/hci0/dev_2")]["org.bluez.Device1"] = {{"Address", "AA:BB:CC:DD:EE:02"}, {"Alias", "AA-BB-CC-DD-EE-02"}, {"Connected", false}, {"Paired", false}};
        bz->objs[QDBusObjectPath("/org/bluez/hci0/dev_3")]["org.bluez.Device1"] = {{"Address", "AA:BB:CC:DD:EE:03"}, {"Name", "Altavoz"}, {"Alias", "Altavoz"}, {"Connected", false}, {"Paired", false}};
    }
    void red() {
        NetLive *n = NetLive::instance();
        QTRY_VERIFY(n->live());
        NetLive::State s = NetLive::read(n->objects());
        QVERIFY(s.hasWifi && s.wifiEnabled && s.online && !s.wired);
        QCOMPARE(s.connection, QString("Casa"));
        QCOMPARE(s.signal, 62);
        const QVariantList l = NetLive::networks(n->objects());
        QCOMPARE(l.size(), 2);                                    // sin la oculta y «Casa» una sola vez
        QCOMPARE(l[0].toMap()["ssid"].toString(), QString("Casa"));
        QVERIFY(l[0].toMap()["active"].toBool() && l[0].toMap()["secure"].toBool());
        QVERIFY(!l[1].toMap()["secure"].toBool());
        // Un cambio llega solo, sin volver a consultar
        const int fetches = nm->calls.filter("GetManagedObjects").size();
        nm->change("/org/freedesktop/NetworkManager/AccessPoint/1", NM + ".AccessPoint", {{"Strength", QVariant::fromValue(uchar(20))}});
        QTRY_COMPARE(NetLive::read(n->objects()).signal, 20);
        QCOMPARE(nm->calls.filter("GetManagedObjects").size(), fetches);
        n->setWifi(false);
        QTRY_VERIFY(!NetLive::read(n->objects()).wifiEnabled);
        // Red nueva: se vuelve a pedir la lista una vez
        nm->objs[QDBusObjectPath("/org/freedesktop/NetworkManager/AccessPoint/9")][NM + ".AccessPoint"] = ap("Nueva", 50, 0);
        nm->added("/org/freedesktop/NetworkManager/AccessPoint/9");
        QTRY_COMPARE(NetLive::networks(n->objects()).size(), 3);
        n->scan();
        QTRY_VERIFY(nm->calls.contains("/org/freedesktop/NetworkManager/Devices/2 RequestScan"));
    }
    void redPorCable() {
        DbusObjects o = nm->objs;
        o[QDBusObjectPath("/org/freedesktop/NetworkManager/Devices/3")][NM + ".Device"] = {{"DeviceType", 1u}, {"State", 100u}};
        QVERIFY(NetLive::read(o).wired);
    }
    void bluetooth() {
        BtLive *b = BtLive::instance();
        QTRY_VERIFY(b->live());
        bool on = true;
        QVERIFY(BtLive::available(b->objects(), &on) && !on);
        b->setPowered(true);
        QTRY_VERIFY(BtLive::available(b->objects(), &on) && on);
        const QVariantList l = BtLive::devices(b->objects());
        QCOMPARE(l.size(), 2);                                    // la baliza sin nombre no sale
        QCOMPARE(l[0].toMap()["name"].toString(), QString::fromUtf8("Ratón"));
        QVERIFY(b->connectDevice("AA:BB:CC:DD:EE:01", true, {}));
        QTRY_VERIFY(bz->calls.contains("/org/bluez/hci0/dev_1 Connect"));
        QVERIFY(!b->connectDevice("AA:BB:CC:DD:EE:03", true, {}));   // sin emparejar: lo hace bluetoothctl
    }
    void musica() {
        MediaLive *m = MediaLive::instance();
        QVERIFY(m->live());
        QVERIFY(!m->media()["available"].toBool());
        const QString P = "org.mpris.MediaPlayer2.Player", O = "/org/mpris/MediaPlayer2";
        Fake a("org.mpris.MediaPlayer2.uno"), b("org.mpris.MediaPlayer2.dos");
        a.change(O, P, {{"PlaybackStatus", "Paused"}, {"Metadata", QVariantMap{{"xesam:title", "Una"}, {"xesam:artist", QStringList{"Ana"}}}}});
        QTRY_COMPARE(m->media()["title"].toString(), QString("Una"));
        b.change(O, P, {{"PlaybackStatus", "Playing"}, {"Metadata", QVariantMap{{"xesam:title", "Dos"}, {"xesam:artist", QStringList{"Eva", "Luz"}}}}});
        QTRY_COMPARE(m->media()["title"].toString(), QString("Dos"));   // manda el que suena
        QCOMPARE(m->media()["artist"].toString(), QString("Eva, Luz"));
        QVERIFY(m->command("next"));
        QTRY_VERIFY(b.calls.contains(O + " Next"));
        QVERIFY(!m->command("borrar"));
        b.bus.unregisterService("org.mpris.MediaPlayer2.dos");
        QTRY_COMPARE(m->media()["title"].toString(), QString("Una"));
        a.bus.unregisterService("org.mpris.MediaPlayer2.uno");
        QTRY_VERIFY(!m->media()["available"].toBool());
    }
    void nucleo() {
        QCOMPARE(KernelLive::subsystem(QByteArray("change@/x\0ACTION=change\0SUBSYSTEM=backlight\0SEQNUM=1\0", 58)), QString("backlight"));
        QCOMPARE(KernelLive::subsystem("nada"), QString());
        QTemporaryDir t;
        QCOMPARE(KernelLive::brightness(t.path()), -1.0);
        QDir(t.path()).mkpath("intel_backlight");
        for (const auto &[n, v] : {std::pair{"max_brightness", "400\n"}, std::pair{"brightness", "100\n"}}) { QFile f(t.path() + "/intel_backlight/" + n); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(v); }
        QCOMPARE(KernelLive::brightness(t.path()), 0.25);
    }
    void servicioCaido() {
        nm->bus.unregisterService(NM);
        QTRY_VERIFY(!NetLive::instance()->live());
        nm->bus.registerService(NM);
        QTRY_VERIFY(NetLive::instance()->live());
    }
    void miniaturas() {
        QTemporaryDir t;
        QImage big(1600, 900, QImage::Format_RGB32); big.fill(QColor("#336699"));
        const QString f = t.path() + "/foto ñ.png"; QVERIFY(big.save(f));
        const QImage a = MiniProvider::thumbnail(f, QSize(120, 104), t.path());
        QVERIFY(a.width() >= 120 && a.width() <= 256 && qAbs(a.width() * 9 - a.height() * 16) < 24);
        QCOMPARE(QDir(t.path() + "/thumbnails/normal").entryList({"*.png"}).size(), 1);   // la estándar, con su fecha
        QImage saved(t.path() + "/thumbnails/normal/" + QDir(t.path() + "/thumbnails/normal").entryList({"*.png"}).first());
        QVERIFY(saved.text("Thumb::URI").startsWith("file:///") && !saved.text("Thumb::MTime").isEmpty());
        // Si la foto cambia, su miniatura se rehace
        big.fill(QColor("#cc2200")); QVERIFY(big.save(f));
        { QFile x(f); QVERIFY(x.open(QIODevice::ReadWrite)); x.setFileTime(QDateTime::currentDateTime().addSecs(90), QFileDevice::FileModificationTime); }
        QCOMPARE(MiniProvider::thumbnail(f, QSize(120, 104), t.path()).pixelColor(5, 5), QColor("#cc2200"));
        // Pequeñas: sin guardar nada
        const QString g = t.path() + "/s.png"; QVERIFY(big.scaled(80, 45).save(g));
        QCOMPARE(MiniProvider::thumbnail(g, QSize(120, 104), t.path()).width(), 80);
        QVERIFY(MiniProvider::thumbnail(t.path() + "/no.png", QSize(64, 64), t.path()).isNull());
    }
    // Un icono ajeno sale con la silueta de BC (esquinas fuera, placa detrás) y el tintado usa solo el color pedido
    void iconosConForma() {
        QTemporaryDir t;
        const QString dir = t.path() + "/icons/hicolor/256x256/apps";
        QVERIFY(QDir().mkpath(dir));
        QImage im(256, 256, QImage::Format_ARGB32_Premultiplied); im.fill(Qt::transparent);
        { QPainter p(&im); p.setRenderHint(QPainter::Antialiasing); p.setBrush(QColor("#c02040")); p.setPen(Qt::NoPen); p.drawEllipse(40, 90, 170, 70); }
        const QString f = dir + "/ajena.png"; QVERIFY(im.save(f));
        QVERIFY(MiniProvider::foreign(f) && !MiniProvider::foreign("/usr/share/icons/MacOS-Like-Dark/apps/scalable/firefox.svg"));
        const QImage a = MiniProvider::icon(f, QSize(128, 128), t.path(), "f");
        QCOMPARE(a.size(), QSize(128, 128));
        QCOMPARE(qAlpha(a.pixel(9, 9)), 0);                             // esquina, fuera de la silueta
        QVERIFY(a.pixelColor(64, 20).lightness() > 220);                // placa clara
        QVERIFY(a.pixelColor(64, 64).red() > 170 && a.pixelColor(64, 64).green() < 60);
        const QImage b = MiniProvider::icon(f, QSize(128, 128), t.path(), "#0a84ff");
        QVERIFY(b.pixelColor(64, 20).lightness() < 60);                 // tintado: placa oscura…
        QVERIFY(b.pixelColor(64, 64).blue() > 200 && b.pixelColor(64, 64).red() < 110);   // …y el dibujo en azul
        QCOMPARE(QDir(t.path() + "/bc/iconos").entryList({"*.png"}).size(), 2);           // uno por estilo
    }
    // Un documento blanco lleva un filo gris (en el tema claro se perdía sobre la fila); uno de color se queda igual
    void filoDeLosDocumentos() {
        QTemporaryDir t;
        const QString dir = t.path() + "/tema/mimes/scalable";
        QVERIFY(QDir().mkpath(dir));
        auto svg = [&](const char *name, const char *color) {
            QFile f(dir + "/" + name + ".svg"); if (!f.open(QIODevice::WriteOnly)) return QString();
            f.write(QByteArray("<svg xmlns='http://www.w3.org/2000/svg' width='64' height='64'><rect x='16' y='8' width='32' height='48' fill='") + color + "'/></svg>");
            return f.fileName();
        };
        const QImage a = MiniProvider::icon(svg("blanco", "#fbfbfb"), QSize(32, 32), t.path());
        const QImage b = MiniProvider::icon(svg("rojo", "#d02030"), QSize(32, 32), t.path());
        QCOMPARE(a.size(), QSize(32, 32));
        QVERIFY(a.pixelColor(8, 16).lightness() < 190 && a.pixelColor(16, 4).lightness() < 190);     // los bordes
        QVERIFY(a.pixelColor(10, 16).lightness() > 245 && a.pixelColor(16, 16).lightness() > 245);   // y el papel, blanco
        QCOMPARE(b.pixelColor(8, 16), b.pixelColor(16, 16));
        QCOMPARE(qAlpha(a.pixel(4, 16)), 0);
    }
    void procesoPreparado() {
        QCOMPARE(AppPool::parse({"bc-shell", "--app", "files"}), (QStringList{"files", QString()}));
        QCOMPARE(AppPool::parse({"/usr/bin/bc-shell", "--app", "files", "--open", "/tmp/a b"}), (QStringList{"files", "/tmp/a b"}));
        QCOMPARE(AppPool::parse({"bc-shell", "--app", "preview", "--open"}), (QStringList{"preview", QString()}));      // «--open %f» sin archivo
        QVERIFY(AppPool::parse({"bc-shell", "--app", "installer"}).isEmpty());   // el instalador, siempre de cero
        QVERIFY(AppPool::parse({"firefox"}).isEmpty());
        QVERIFY(AppPool::enoughMemory("MemTotal:       16282000 kB\nMemFree: 1 kB\n"));
        QVERIFY(!AppPool::enoughMemory("MemTotal:        2014000 kB\n"));
        QCOMPARE(AppPool::instance()->open("files", ""), qint64(0));
    }
    // Unidades externas: sale el USB, no los discos internos (Windows) ni el USB desde el que corre el sistema
    void unidades() {
        const auto disk = [](const char *id, const char *label, const char *drive, const QByteArrayList &mp, const char *type = "") {
            QVariantMap b{{"Drive", QVariant::fromValue(QDBusObjectPath(drive))}, {"IdUsage", "filesystem"}, {"IdLabel", label}, {"IdUUID", id}, {"Size", quint64(32000000000)}};
            return DbusIfaces{{"org.freedesktop.UDisks2.Block", b}, {"org.freedesktop.UDisks2.Filesystem", {{"MountPoints", QVariant::fromValue(mp)}}},
                              {"org.freedesktop.UDisks2.Partition", {{"Type", type}}}}; };
        const auto drive = [](bool rem, const char *bus) { return DbusIfaces{{"org.freedesktop.UDisks2.Drive", {{"Removable", rem}, {"ConnectionBus", bus}, {"CanPowerOff", rem}}}}; };
        DbusObjects o;
        o[QDBusObjectPath("/d/usb")] = drive(true, "usb");
        o[QDBusObjectPath("/d/win")] = drive(false, "");
        o[QDBusObjectPath("/d/sis")] = drive(true, "usb");
        o[QDBusObjectPath("/b/sdb1")] = disk("AAAA", "FOTOS", "/d/usb", {QByteArray("/run/media/ana/FOTOS\0", 21)});
        o[QDBusObjectPath("/b/sdb2")] = disk("BBBB", "", "/d/usb", {}, "c12a7328-f81f-11d2-ba4b-00a0c93ec93b");
        o[QDBusObjectPath("/b/sda3")] = disk("CCCC", "Windows", "/d/win", {});
        o[QDBusObjectPath("/b/sdc2")] = disk("DDDD", "", "/d/sis", {QByteArray("/\0", 2)});
        o[QDBusObjectPath("/b/sdc3")] = disk("EEEE", "Datos", "/d/sis", {});
        const QVariantList l = Volumes::read(o, "36 25 0:33 / /media/sf_Mac\\040Compartida rw - vboxsf Compartida rw\n25 1 8:2 / / rw - ext4 /dev/sda2 rw\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap().value("name").toString(), QString("FOTOS"));
        QCOMPARE(l[0].toMap().value("path").toString(), QString("/run/media/ana/FOTOS"));
        QCOMPARE(l[1].toMap().value("name").toString(), QString("Mac Compartida"));
        QCOMPARE(l[1].toMap().value("canEject").toBool(), false);
    }
    // Disco cifrado: cerrado sale con candado; abierto sale lo de dentro, que cuelga del mismo disco; el del sistema, nunca
    void unidadesCifradas() {
        const auto path = [](const char *p) { return QVariant::fromValue(QDBusObjectPath(p)); };
        const auto drive = [](bool rem) { return DbusIfaces{{"org.freedesktop.UDisks2.Drive", {{"Removable", rem}, {"ConnectionBus", rem ? "usb" : ""}, {"CanPowerOff", rem}}}}; };
        const auto luks = [&](const char *id, const char *d, const char *clear) {
            return DbusIfaces{{"org.freedesktop.UDisks2.Block", {{"Drive", path(d)}, {"CryptoBackingDevice", path("/")}, {"IdUsage", "crypto"}, {"IdType", "crypto_LUKS"}, {"IdUUID", id}, {"Size", quint64(64000000000)}}},
                              {"org.freedesktop.UDisks2.Encrypted", {{"CleartextDevice", path(clear)}}}}; };
        const auto clear = [&](const char *id, const char *label, const char *back, const QByteArrayList &mp) {
            return DbusIfaces{{"org.freedesktop.UDisks2.Block", {{"Drive", path("/")}, {"CryptoBackingDevice", path(back)}, {"IdUsage", "filesystem"}, {"IdType", "ext4"}, {"IdLabel", label}, {"IdUUID", id}, {"Size", quint64(63000000000)}}},
                              {"org.freedesktop.UDisks2.Filesystem", {{"MountPoints", QVariant::fromValue(mp)}}}}; };
        DbusObjects o;
        o[QDBusObjectPath("/d/usb")] = drive(true); o[QDBusObjectPath("/d/dos")] = drive(true); o[QDBusObjectPath("/d/sis")] = drive(true); o[QDBusObjectPath("/d/int")] = drive(false);
        o[QDBusObjectPath("/b/sdb1")] = luks("L1", "/d/usb", "/");
        o[QDBusObjectPath("/b/sdc1")] = luks("L2", "/d/dos", "/b/dm0"); o[QDBusObjectPath("/b/dm0")] = clear("C2", "Copias BC OS", "/b/sdc1", {QByteArray("/run/media/ana/Copias\0", 22)});
        o[QDBusObjectPath("/b/sdd2")] = luks("L3", "/d/sis", "/b/dm1"); o[QDBusObjectPath("/b/dm1")] = clear("C3", "sistema", "/b/sdd2", {QByteArray("/\0", 2)});
        o[QDBusObjectPath("/b/sda3")] = luks("L4", "/d/int", "/");
        const QVariantList l = Volumes::read(o, {});
        QCOMPARE(l.size(), 2);
        const QVariantMap a = l[0].toMap(), b = l[1].toMap();
        QCOMPARE(a.value("name").toString(), QString("Copias BC OS")); QCOMPARE(a.value("locked").toBool(), false);
        QCOMPARE(a.value("drive").toString(), QString("/d/dos")); QCOMPARE(a.value("crypt").toString(), QString("/b/sdc1")); QVERIFY(a.value("mounted").toBool());
        QCOMPARE(b.value("locked").toBool(), true); QCOMPARE(b.value("id").toString(), QString("/b/sdb1")); QCOMPARE(b.value("uuid").toString(), QString("L1")); QCOMPARE(b.value("mounted").toBool(), false);
        QVERIFY(b.value("name").toString().startsWith("Disco de "));
    }
    // Recién abierto un disco cifrado, udisks lo toma un instante por uno del sistema: se reintenta sin que salga la ventana de administrador
    void montarSinPreguntar() {
        const auto path = [](const char *p) { return QVariant::fromValue(QDBusObjectPath(p)); };
        const char *in = "/org/freedesktop/UDisks2/block/dm_0";
        Fake u("org.freedesktop.UDisks2"); u.refuse = 2;
        u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/drives/usb")] = {{"org.freedesktop.UDisks2.Drive", {{"Removable", true}, {"ConnectionBus", "usb"}}}};
        u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/block/sdb")] = {{"org.freedesktop.UDisks2.Block", {{"Drive", path("/org/freedesktop/UDisks2/drives/usb")}, {"IdUsage", "crypto"}, {"IdType", "crypto_LUKS"}, {"IdUUID", "L9"}, {"Size", quint64(64000000000)}}},
                                                                         {"org.freedesktop.UDisks2.Encrypted", {{"CleartextDevice", path(in)}}}};
        u.objs[QDBusObjectPath(in)] = {{"org.freedesktop.UDisks2.Block", {{"Drive", path("/")}, {"CryptoBackingDevice", path("/org/freedesktop/UDisks2/block/sdb")}, {"IdUsage", "filesystem"}, {"IdType", "ext4"}, {"IdLabel", "Copias"}, {"IdUUID", "C9"}, {"Size", quint64(63000000000)}}},
                                       {"org.freedesktop.UDisks2.Filesystem", {}}};
        Volumes v; QSignalSpy n(&v, &Volumes::notice); v.setAutomount(true);
        QTRY_COMPARE_WITH_TIMEOUT(u.calls.count(QString(in) + " Mount"), 3, 6000); QVERIFY(u.quiet); QTest::qWait(700); QCOMPARE(n.count(), 0); QCOMPARE(u.calls.count(QString(in) + " Mount"), 3);
    }
    // «Está cifrado» solo se avisa si se queda cerrado: mientras se prepara también lo parece, y salía un aviso de más
    void avisoDeCifrado() {
        const auto path = [](const char *p) { return QVariant::fromValue(QDBusObjectPath(p)); };
        const char *disk = "/org/freedesktop/UDisks2/block/sdb", *job = "/org/freedesktop/UDisks2/jobs/1";
        Fake u("org.freedesktop.UDisks2");
        u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/drives/usb")] = {{"org.freedesktop.UDisks2.Drive", {{"Removable", true}, {"ConnectionBus", "usb"}}}};
        u.objs[QDBusObjectPath(disk)] = {{"org.freedesktop.UDisks2.Block", {{"Drive", path("/org/freedesktop/UDisks2/drives/usb")}, {"IdUsage", "crypto"}, {"IdType", "crypto_LUKS"}, {"IdUUID", "L9"}, {"Size", quint64(64000000000)}}},
                                         {"org.freedesktop.UDisks2.Encrypted", {{"CleartextDevice", path("/")}}}};
        u.objs[QDBusObjectPath(job)] = {{"org.freedesktop.UDisks2.Job", {{"Operation", "format-mkfs"}, {"Objects", QVariant::fromValue(QList<QDBusObjectPath>{QDBusObjectPath(disk)})}}}};
        { Volumes v; QSignalSpy n(&v, &Volumes::notice); v.setAutomount(true);
          QTRY_COMPARE(v.list().size(), 1); QTest::qWait(3000); QCOMPARE(n.count(), 0);                       // se está preparando
          u.objs.remove(QDBusObjectPath(job)); u.added(disk); QTRY_COMPARE_WITH_TIMEOUT(n.count(), 1, 4000); }  // ha acabado y sigue cerrado
        { Volumes v; QSignalSpy n(&v, &Volumes::notice); v.setAutomount(true); QTRY_COMPARE(v.list().size(), 1); QTest::qWait(300);
          u.change(disk, "org.freedesktop.UDisks2.Encrypted", {{"CleartextDevice", path("/org/freedesktop/UDisks2/block/dm_0")}}); QTest::qWait(2500); QCOMPARE(n.count(), 0); }   // se ha abierto enseguida
    }
};
int main(int argc, char **argv) {
    qputenv("DBUS_SYSTEM_BUS_ADDRESS", qgetenv("DBUS_SESSION_BUS_ADDRESS"));
    qputenv("QT_QPA_PLATFORM", "offscreen");
    QGuiApplication app(argc, argv);
    TstVivo t;
    return QTest::qExec(&t, argc, argv);
}
#include "tst_vivo.moc"
