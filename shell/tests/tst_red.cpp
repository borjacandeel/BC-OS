#include "../src/firewall.h"
#include "../src/ipp.h"
#include "../src/pointer.h"
#include "../src/printers.h"
#include "../src/vpn.h"
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QDir>
#include <QElapsedTimer>
#include <QTest>
#include <QtEndian>

// Impresoras (IPP y lpinfo), VPN (nmcli) y cortafuegos. Con BC_PRUEBA_CUPS=1 y una impresora de red simulada
// (ippeveprinter «HP DeskJet 3700») recorre además el camino entero: buscar, añadir, imprimir, cancelar y quitar.
class TestRed : public QObject {
    Q_OBJECT
    static QByteArray at(char tag, const QByteArray &n, const QByteArray &v) { QByteArray b; b += tag; b += char(n.size() >> 8); b += char(n.size()); b += n; b += char(v.size() >> 8); b += char(v.size()); return b + v; }
    static QByteArray i32(int v) { return QByteArray(1, char(v >> 24)) + char(v >> 16) + char(v >> 8) + char(v); }
private slots:
    void ippRespuesta() {
        QByteArray d = QByteArray::fromHex("0200000000000001") + char(1) + at(0x47, "attributes-charset", "utf-8") + char(4)
            + at(0x42, "printer-name", "HP_DeskJet") + at(0x41, "printer-info", "HP DeskJet «despacho»") + at(0x23, "printer-state", i32(3))
            + at(0x44, "printer-state-reasons", "marker-supply-low-warning") + at(0x42, "marker-names", "Negro") + at(0x42, "", "Cian")
            + at(0x21, "marker-levels", i32(8)) + at(0x21, "", i32(-1)) + at(0x42, "marker-colors", "#000000") + at(0x42, "", "#00AEEF")
            + at(0x22, "color-supported", QByteArray(1, 1)) + at(0x44, "sides-supported", "one-sided") + at(0x44, "", "two-sided-long-edge")
            + at(0x34, "media-col-default", "") + at(0x4a, "", "media-size") + at(0x21, "", i32(5)) + at(0x37, "", "")
            + at(0x44, "media-supported", "iso_a4_210x297mm") + at(0x44, "", "custom_min_3x5in") + char(4) + at(0x42, "printer-name", "Otra") + at(0x23, "printer-state", i32(5)) + char(3);
        const Ipp::Response r = Ipp::parse(d);
        QVERIFY(r.ok); QCOMPARE(r.printers.size(), 2);
        const QVariantMap p = Printers::describe(r.printers[0], "HP_DeskJet");
        QCOMPARE(p["title"].toString(), "HP DeskJet «despacho»"); QVERIFY(p["isDefault"].toBool()); QVERIFY(p["duplex"].toBool()); QVERIFY(p["color"].toBool());
        QCOMPARE(p["state"].toString(), "lista"); QCOMPARE(p["note"].toString(), "Queda poca tinta");
        QCOMPARE(p["inks"].toList().size(), 1);                      // −1: esa tinta no se sabe
        QCOMPARE(p["inks"].toList()[0].toMap()["level"].toInt(), 8);
        QCOMPARE(p["papers"].toStringList(), QStringList{"iso_a4_210x297mm"});
        QCOMPARE(Printers::describe(r.printers[1], "x")["note"].toString(), "En pausa");
        // Una respuesta cortada o sin sentido no rompe nada
        for (int n = 0; n < d.size(); ++n) Ipp::parse(d.left(n));
        for (int n = 8; n < d.size(); n += 3) { QByteArray x = d; x[n] = char(0xff); Ipp::parse(x); }
    }
    void ippPeticion() {
        Ipp::Request r(Ipp::GetPrinters, "ana"); r.keywords("requested-attributes", {"printer-name", "printer-info"});
        const QByteArray b = r.data();
        QCOMPARE(b.left(8), QByteArray::fromHex("0200400200000001")); QVERIFY(b.contains("requesting-user-name")); QVERIFY(b.endsWith(char(3)));
        const int first = b.indexOf("printer-name"); QCOMPARE(b.mid(first + 12, 3), QByteArray("\x44\x00\x00", 3));  // el segundo valor va sin nombre
    }
    void buscar() {
        const QString o = "Device: uri = lpd\n        class = network\n        info = LPD/LPR Host or Printer\n        make-and-model = Unknown\n        device-id = \n        location = \n"
                          "Device: uri = ipp://HP%20DeskJet._ipp._tcp.local/\n        class = network\n        info = HP DeskJet (driverless)\n        make-and-model = HP DeskJet\n        device-id = MFG:HP;\n        location = Sala\n"
                          "Device: uri = ipps://HP%20DeskJet._ipps._tcp.local/\n        class = network\n        info = HP DeskJet (driverless)\n        make-and-model = HP DeskJet\n        device-id = MFG:HP;\n        location = Sala\n"
                          "Device: uri = usb://Brother/HL-1110?serial=1\n        class = direct\n        info = Brother HL-1110\n        make-and-model = Brother HL-1110\n        device-id = \n        location = \n"
                          "Device: uri = usb://Epson/ET?serial=2\n        class = direct\n        info = Epson ET\n        make-and-model = Epson ET\n        device-id = \n        location = \n"
                          "Device: uri = serial:/dev/ttyS0?baud=115200\n        class = serial\n        info = Serial Port #1\n        make-and-model = Unknown\n";
        const QVariantList l = Printers::parseDevices(o, {"usb://Epson/ET?serial=2"});
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap()["title"].toString(), "Brother HL-1110"); QVERIFY(l[0].toMap()["usb"].toBool());
        QCOMPARE(l[1].toMap()["title"].toString(), "HP DeskJet"); QVERIFY(l[1].toMap()["uri"].toString().startsWith("ipps"));    // la misma por dos caminos: la cifrada
    }
    void nombres() {
        QCOMPARE(Printers::queueName("Impresión de José (2.º)", {}), "Impresion_de_Jose_2_o");
        QCOMPARE(Printers::queueName("HP DeskJet", {"hp_deskjet"}), "HP_DeskJet_2");
        QCOMPARE(Printers::queueName("«»", {}), "Impresora");
        QCOMPARE(Printers::bestDriver("drv:///a.ppd HP LaserJet Series\ngutenprint.5.3://hp-dj_3700/expert HP DeskJet 3700 - CUPS+Gutenprint\neverywhere IPP Everywhere", "HP DeskJet 3700"), "gutenprint.5.3://hp-dj_3700/expert");
        QCOMPARE(Printers::bestDriver("drv:///a.ppd HP LaserJet Series\nraw Raw Queue", "HP DeskJet 3700"), QString());
        QVERIFY(Printers::canPrint("/a/b.PDF")); QVERIFY(Printers::canPrint("/a/b.jpg")); QVERIFY(Printers::canPrint("/a/b.md")); QVERIFY(!Printers::canPrint("/a/b.zip"));
    }
    void vpn() {
        const QVariantList l = Vpn::parse("11111111-aaaa:vpn:activated:no:Trabajo\\: Madrid\n2222:wireguard::yes:Casa\n3333:802-3-ethernet:activated:yes:Cable\n4444:wireguard:activating:no:Otra\n");
        QCOMPARE(l.size(), 3); QCOMPARE(l[0].toMap()["name"].toString(), "Trabajo: Madrid"); QVERIFY(l[0].toMap()["active"].toBool()); QCOMPARE(l[0].toMap()["kind"].toString(), "OpenVPN");
        QVERIFY(!l[1].toMap()["active"].toBool()); QVERIFY(l[1].toMap()["auto"].toBool()); QVERIFY(l[2].toMap()["busy"].toBool());
        QCOMPARE(Vpn::interfaceName("/x/Mi VPN de Países Bajos (12).conf"), "mi-vpn-de-pa"); QCOMPARE(Vpn::interfaceName("/x/«».conf"), "vpn0");
        const QString A = "org.freedesktop.NetworkManager.Connection.Active";
        DbusObjects o; const QDBusObjectPath p1("/1"), p2("/2"), p3("/3"); o[p1][A] = {{"Uuid", "z"}, {"Type", "802-11-wireless"}, {"Vpn", false}, {"State", 2u}}; QVERIFY(Vpn::mark(o).active.isEmpty());
        o[p2][A] = {{"Uuid", "b"}, {"Type", "wireguard"}, {"Vpn", false}, {"State", 2u}}; o[p3][A] = {{"Uuid", "a"}, {"Type", "vpn"}, {"Vpn", true}, {"State", 1u}};
        QCOMPARE(Vpn::mark(o).active, QStringList{"b"}); o[p3][A]["State"] = 2u; QCOMPARE(Vpn::mark(o).active, (QStringList{"a", "b"}));
        QVERIFY(Vpn::interfaceName("/x/aaaaaaaaaaaaaaaaaaaaaaaaaaa.conf").size() <= 15);
        QCOMPARE(Vpn::explain("Error: Connection activation failed: Secrets were required, but not provided."), "Usuario o contraseña incorrectos");
    }
    void cortafuegos() {
        Firewall f; f.parse("activo=1\nbloquear=0\noculto=1\nservicios=ssh red\npuertos=8080/tcp 5000-5010/udp\n");
        QVERIFY(f.on()); QVERIFY(f.stealth()); QVERIFY(!f.blockAll()); QCOMPARE(f.services(), (QStringList{"ssh", "red"})); QCOMPARE(f.ports().size(), 2);
        for (const char *bad : {"0", "70000", "5-3", "ab", "1;2", "80 81", ""}) QVERIFY2(!f.addPort(bad, "tcp"), bad);
        QVERIFY(!f.addPort("80", "icmp"));
        f.parse(""); QVERIFY(f.on()); QCOMPARE(f.services().size(), 3);
    }
    void puntero() {
        const QString src = QStringLiteral(BC_SRC "/../icons/cursores/BC-cursors");
        QCOMPARE(Pointer::themeName(24, "", ""), "BC-cursors"); QCOMPARE(Pointer::themeName(24, "#FF0000", ""), "BC-puntero-FF0000-FFFFFF-24");
        QCOMPARE(Pointer::recolor("a #000000 b #ffffff", "default", "#FF0000", ""), "a #FF0000 b #FFFFFF");
        QCOMPARE(Pointer::recolor("a #000000 b #ffffff", "pointer", "#FF0000", "#00FF00"), "a #00FF00 b #FF0000");       // en las manos, al revés
        QCOMPARE(Pointer::recolor("a #000000 b #ffffff", "default", "#FFFFFF", "#000000"), "a #FFFFFF b #000000");
        QTemporaryDir d; QElapsedTimer t; t.start();
        QVERIFY(Pointer::build(src, d.filePath("x"), 36, "#FF0000", "#FFFF00"));
        qInfo() << "tema propio en" << t.elapsed() << "ms";
        const QDir a(src + "/cursors"), b(d.filePath("x/cursors"));
        const auto all = QDir::Files | QDir::System | QDir::NoDotAndDotDot;
        QCOMPARE(b.entryList(all), a.entryList(all));                         // los mismos nombres
        for (const QFileInfo &i : b.entryInfoList(all)) QVERIFY2(QFileInfo::exists(i.filePath()), qPrintable(i.fileName()));   // ningún enlace roto
        QFile f(b.filePath("default")); QVERIFY(f.open(QIODevice::ReadOnly)); const QByteArray x = f.readAll();
        QVERIFY(x.startsWith("Xcur"));
        const auto u32 = [&x](int at) { return qFromLittleEndian<quint32>(x.constData() + at); };
        QCOMPARE(u32(16 + 4), 36u); const int at = u32(16 + 8); QCOMPARE(u32(at + 16), 48u); QCOMPARE(u32(at + 24), 6u);     // 36 → imagen de 48, punta en (6, 6)
        const auto px = [&](int xx, int y) { return u32(at + 36 + (y * 48 + xx) * 4); };
        QCOMPARE(px(9, 18), 0xFFFF0000u);                                     // relleno rojo dentro de la flecha
    }
    void vpnReal() {
        const QString wg = qEnvironmentVariable("BC_PRUEBA_WG"), ov = qEnvironmentVariable("BC_PRUEBA_OVPN");
        if (wg.isEmpty()) QSKIP("sin NetworkManager de prueba (BC_PRUEBA_WG, BC_PRUEBA_OVPN)");
        Vpn v; QSignalSpy ask(&v, &Vpn::needCredentials);
        v.importFile("/etc/hostname"); QCOMPARE(v.error(), "El archivo no es de WireGuard ni de OpenVPN");
        v.importFile(wg); QTRY_VERIFY2_WITH_TIMEOUT(v.list().size() == 1 && v.list()[0].toMap()["name"].toString() == "Mi VPN de casa", qPrintable(v.error()), 15000);
        QVERIFY(!v.list()[0].toMap()["auto"].toBool()); QCOMPARE(v.list()[0].toMap()["kind"].toString(), "WireGuard");
        v.importFile(ov); QTRY_VERIFY2_WITH_TIMEOUT(ask.count() == 1, qPrintable(v.error()), 15000);
        QTRY_COMPARE_WITH_TIMEOUT(v.list().size(), 2, 8000);
        const QString id = ask[0][0].toString();
        v.setCredentials(id, "ana", "c\\la,ve \"rara\"");
        QTRY_VERIFY_WITH_TIMEOUT(!v.error().isEmpty(), 60000);                       // no hay servidor: lo dice y no se queda pensando
        qInfo() << v.error();
        QProcess p; p.start("nmcli", {"-s", "-g", "vpn.user-name,vpn.secrets", "connection", "show", id}); p.waitForFinished(); qInfo().noquote() << p.readAllStandardOutput();
        v.setAuto(id, true); QTRY_VERIFY_WITH_TIMEOUT([&] { for (const QVariant &x : v.list()) if (x.toMap()["uuid"] == id) return x.toMap()["auto"].toBool(); return false; }(), 8000);
        for (const QVariant &x : v.list()) v.remove(x.toMap()["uuid"].toString());
        QTRY_VERIFY_WITH_TIMEOUT(v.list().isEmpty(), 10000);
    }
    void caminoEntero() {
        if (qEnvironmentVariableIsEmpty("BC_PRUEBA_CUPS")) QSKIP("sin impresora simulada (BC_PRUEBA_CUPS=1)");
        Printers p; QVERIFY(p.available());
        p.scan(); QTRY_VERIFY_WITH_TIMEOUT(!p.scanning(), 20000);
        QVariantMap dev; for (const QVariant &d : p.found()) if (d.toMap()["title"].toString().startsWith("HP DeskJet 3700")) dev = d.toMap();
        QVERIFY(!dev.isEmpty());
        QSignalSpy added(&p, &Printers::added); p.add(dev);
        QTRY_VERIFY_WITH_TIMEOUT(added.count() == 1 || !p.error().isEmpty(), 40000); QCOMPARE(p.error(), QString());
        QTRY_VERIFY_WITH_TIMEOUT(!p.list().isEmpty() && p.list()[0].toMap()["paper"].toString().startsWith("iso_a4"), 8000);
        p.setWatching(true);
        QTRY_VERIFY_WITH_TIMEOUT(p.list().size() == 1 && p.list()[0].toMap()["isDefault"].toBool(), 15000);
        qInfo().noquote() << QJsonDocument(QJsonObject::fromVariantMap(p.list()[0].toMap())).toJson(QJsonDocument::Indented);
        const QString q = p.list()[0].toMap()["name"].toString();
        p.openText("Lista", "Lista de la compra\n" + QString("pan, leche y café\n").repeated(120)); QTRY_VERIFY_WITH_TIMEOUT(!p.doc()["image"].toString().isEmpty(), 15000);
        QVERIFY(p.doc()["pages"].toInt() >= 2);
        p.showPage(2); QTRY_VERIFY_WITH_TIMEOUT(p.doc()["image"].toString().contains("p2"), 8000);
        QSignalSpy printed(&p, &Printers::printed);
        p.print(q, {{"copies", 2}, {"pages", "1-1"}, {"mono", true}, {"duplex", true}, {"paper", "iso_a4_210x297mm"}});
        QTRY_COMPARE_WITH_TIMEOUT(printed.count(), 1, 15000); QVERIFY(printed[0][0].toBool());
        QTRY_VERIFY_WITH_TIMEOUT(p.jobs().size() == 1, 10000);
        QTRY_VERIFY_WITH_TIMEOUT(p.jobs().isEmpty(), 60000);                           // sale por la impresora
        p.setPaused(q, true); QTRY_COMPARE_WITH_TIMEOUT(p.list()[0].toMap()["state"].toString(), "parada", 10000);
        p.testPage(q); QTRY_VERIFY_WITH_TIMEOUT(p.jobs().size() == 1, 15000);
        p.cancelJob(p.jobs()[0].toMap()["id"].toInt()); QTRY_VERIFY_WITH_TIMEOUT(p.jobs().isEmpty(), 10000);
        p.setPaused(q, false); QTRY_COMPARE_WITH_TIMEOUT(p.list()[0].toMap()["state"].toString(), "lista", 10000);
        if (qEnvironmentVariableIsEmpty("BC_PRUEBA_DEJAR")) { p.remove(q); QTRY_VERIFY_WITH_TIMEOUT(p.list().isEmpty(), 10000); }
    }
};
QTEST_MAIN(TestRed)
#include "tst_red.moc"
