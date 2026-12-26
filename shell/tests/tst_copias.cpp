// Copias de seguridad: el motor (bc-copias) con una carpeta como disco, y mirar y recuperar lo que deja
#include "../src/backup.h"
#include "../src/volumes.h"
#include "../src/bclocale.h"
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusVirtualObject>
#include <QDir>
#include <QProcess>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QtTest>

// Gestor de discos de mentira: apunta lo que se le pide y «formatea» de palabra
class Discos : public QDBusVirtualObject {
public:
    Discos() : bus(QDBusConnection::connectToBus(QDBusConnection::SessionBus, "discos")) { bus.registerVirtualObject("/", this, QDBusConnection::SubPath); bus.registerService("org.freedesktop.UDisks2"); }
    QString introspect(const QString &) const override { return {}; }
    bool handleMessage(const QDBusMessage &m, const QDBusConnection &c) override {
        if (m.member() == "GetManagedObjects") return c.send(m.createReply(QVariant::fromValue(objs)));
        calls << m.path() + " " + m.member() + (m.member() == "Format" ? " " + m.arguments().value(0).toString() : QString());
        if (m.member() == fail) return c.send(m.createErrorReply("org.freedesktop.UDisks2.Error." + why, "no"));
        const QString B = "org.freedesktop.UDisks2.Block", E = "org.freedesktop.UDisks2.Encrypted", in = m.path() + "_dentro";
        if (m.member() == "Lock") { objs.remove(objs[QDBusObjectPath(m.path())][E]["CleartextDevice"].value<QDBusObjectPath>()); objs[QDBusObjectPath(m.path())].remove(E); }
        if (m.member() == "Unlock") {
            if (m.arguments().value(0).toString() != key) return c.send(m.createErrorReply("org.freedesktop.UDisks2.Error.Failed", "no"));
            objs[QDBusObjectPath(m.path())][E]["CleartextDevice"] = QVariant::fromValue(QDBusObjectPath(in));
            objs[QDBusObjectPath(in)] = {{B, {{"CryptoBackingDevice", QVariant::fromValue(QDBusObjectPath(m.path()))}, {"IdType", "ext4"}, {"IdUsage", "filesystem"}, {"IdUUID", "dentro-uuid"}, {"Size", 63000000000ULL}}}, {"org.freedesktop.UDisks2.Filesystem", {{"Size", 63000000000ULL}}}};
        }
        if (m.member() == "Mount") objs[QDBusObjectPath(m.path())]["org.freedesktop.UDisks2.Filesystem"]["MountPoints"] = QVariant::fromValue(QByteArrayList{QByteArray("/x\0", 3)});
        opts = m.member() == "Format" ? qdbus_cast<QVariantMap>(m.arguments().value(1)) : opts;
        if (m.member() == "Format" && opts.contains("encrypt.passphrase")) {       // como udisks: queda cifrado y abierto, con el volumen dentro
            auto &o = objs[QDBusObjectPath(m.path())]; o[B]["IdType"] = "crypto_LUKS"; o[B]["IdUsage"] = "crypto"; o[B]["IdUUID"] = "luks-uuid"; o.remove("org.freedesktop.UDisks2.Filesystem"); o[E] = {{"CleartextDevice", QVariant::fromValue(QDBusObjectPath(in))}};
            objs[QDBusObjectPath(in)] = {{B, {{"CryptoBackingDevice", QVariant::fromValue(QDBusObjectPath(m.path()))}, {"IdType", "ext4"}, {"IdUsage", "filesystem"}, {"IdUUID", "dentro-uuid"}, {"Size", 63000000000ULL}}}, {"org.freedesktop.UDisks2.Filesystem", {{"Size", 63000000000ULL}}}};
        } else if (m.member() == "Format") { auto &b = objs[QDBusObjectPath(m.path())][QStringLiteral("org.freedesktop.UDisks2.Block")]; b["IdType"] = "ext4"; b["IdUUID"] = "nuevo-uuid"; }
        return c.send(m.createReply());
    }
    QDBusConnection bus; DbusObjects objs; QStringList calls; QString fail, key, why = "Failed"; QVariantMap opts;
};

class T : public QObject {
    Q_OBJECT
    QTemporaryDir m_dir;
    QString home() const { return m_dir.filePath("casa"); }
    QString disk() const { return m_dir.filePath("disco"); }
    QString user() const { return qEnvironmentVariable("USER"); }
    QString own() const { return disk() + "/Copias de BC OS/equipo/" + user(); }
    static void put(const QString &p, const QByteArray &d, const QDateTime &t = {}) {
        QDir().mkpath(QFileInfo(p).path()); QFile f(p); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(d); f.flush();
        if (t.isValid()) f.setFileTime(t, QFileDevice::FileModificationTime);
    }
    static QByteArray get(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray("<no está>"); }
    void conf(const QByteArray &extra = {}) { put(home() + "/.config/bc/copias.conf", "DISCO=abc\nNOMBRE=Mi disco\nEQUIPO=equipo\nCADA=hora\nBATERIA=no\n" + extra); }
private slots:
    void initTestCase() {
        QVERIFY(m_dir.isValid()); QDir().mkpath(home()); QDir().mkpath(disk());
        QProcess id; id.start("id", {"-un"}); QVERIFY(id.waitForFinished());
        qputenv("USER", id.readAllStandardOutput().trimmed());
        qputenv("HOME", home().toUtf8()); qputenv("XDG_CONFIG_HOME", (home() + "/.config").toUtf8()); qputenv("XDG_STATE_HOME", (home() + "/.local/state").toUtf8());
        qputenv("XDG_DATA_HOME", (home() + "/.local/share").toUtf8()); qputenv("XDG_RUNTIME_DIR", m_dir.path().toUtf8()); qputenv("BC_COPIAS_DISCO", disk().toUtf8());
        const QDateTime t = QDateTime::fromString("2026-12-01T10:00:00", Qt::ISODate);
        const auto snap = [&](const QString &id, const QString &rel, const QByteArray &d, const QDateTime &when) { put(own() + "/" + id + "/Carpeta personal/" + rel, d, when); };
        for (const QString &id : {"2026-12-01 12.00.00", "2026-12-02 12.00.00", "2026-12-03 12.00.00"}) snap(id, "Documentos/fijo.txt", "igual", t);
        snap("2026-12-01 12.00.00", "Documentos/nota.txt", "uno", t);
        snap("2026-12-02 12.00.00", "Documentos/nota.txt", "uno", t);
        snap("2026-12-03 12.00.00", "Documentos/nota.txt", "dos más largo", t.addDays(2));
        snap("2026-12-02 12.00.00", "Documentos/borrado.txt", "vuelve", t);
        QDir().mkpath(own() + "/2026-12-04 12.00.00.parcial/Carpeta personal");      // a medias: no se enseña
        put(home() + "/Documentos/fijo.txt", "igual", t); put(home() + "/Documentos/nota.txt", "tres, la de ahora", t.addDays(5));
        conf();
    }
    void configuracion() {
        Backup b; QVERIFY(b.configured()); QVERIFY(b.present()); QCOMPARE(b.diskName(), QString("Mi disco"));
        b.setEvery("dia"); b.setOnBattery(true);
        b.exclude(home() + "/Descargas", true); b.exclude("/etc", true); b.exclude(home(), true); b.exclude(home() + "/a\nDISCO=otro", true);
        QCOMPARE(b.excluded().size(), 2);                             // fuera de la carpeta personal, no
        const QByteArray c = get(home() + "/.config/bc/copias.conf");
        QVERIFY(c.contains("CADA=dia\n")); QVERIFY(c.contains("BATERIA=si\n")); QCOMPARE(c.count("\nDISCO=") + c.startsWith("DISCO="), 1);
        Backup again; QCOMPARE(again.every(), QString("dia")); QCOMPARE(again.excluded().first(), home() + "/Descargas");
        conf();
    }
    void historial() {
        Backup b; b.loadCopies();
        QCOMPARE(b.copies().size(), 3); QCOMPARE(b.copies().first().toMap().value("id").toString(), QString("2026-12-01 12.00.00"));
        QCOMPARE(b.sources().size(), 1);
        // Nunca fuera de la carpeta personal ni de la copia
        QCOMPARE(b.pathOf({}, "../../etc/passwd"), home() + "/etc/passwd"); QVERIFY(b.pathOf("..", "x").isEmpty()); QVERIFY(b.pathOf("2026-12-04 12.00.00.parcial", "").isEmpty());
        QSignalSpy l(&b, &Backup::listed); b.ls("2026-12-02 12.00.00", "Documentos"); QVERIFY(l.wait(3000));
        QCOMPARE(l[0][3].toList().size(), 3); QVERIFY(l[0][2].toBool());
        b.ls("2026-12-01 12.00.00", "No está"); QVERIFY(l.wait(3000)); QVERIFY(!l[1][2].toBool());
    }
    void fechas() {
        const QDateTime now(QDate(2026, 12, 24), QTime(20, 0));
        QCOMPARE(Backup::when("2026-12-24 18.05.00", now), QString::fromUtf8("hoy, 6:05\u202fp.\u202fm.")); bcHours24 = true;
        QCOMPARE(Backup::when("2026-12-24 09.05.00", now), QString("hoy, 9:05")); QCOMPARE(Backup::when("2026-12-23 18.30.00", now), QString("ayer, 18:30"));
        QCOMPARE(Backup::when("2026-10-04 12.00.00", now), QString("4 de octubre, 12:00")); QCOMPARE(Backup::when("2025-10-04 12.00.00", now), QString("4 de octubre de 2025, 12:00"));
        QVERIFY(Backup::when("cualquier cosa", now).isEmpty()); bcHours24 = false;
    }
    void buscarCambios() {
        Backup b; b.loadCopies(); QSignalSpy f(&b, &Backup::found);
        b.seek({}, "Documentos", {"nota.txt"}, -1); QVERIFY(f.wait(3000)); QCOMPARE(f[0][0].toString(), QString("2026-12-03 12.00.00"));
        b.seek("2026-12-03 12.00.00", "Documentos", {"nota.txt"}, -1); QVERIFY(f.wait(3000)); QCOMPARE(f[1][0].toString(), QString("2026-12-02 12.00.00"));
        b.seek("2026-12-02 12.00.00", "Documentos", {"nota.txt"}, -1); QVERIFY(f.wait(3000)); QVERIFY(!f[2][1].toBool());      // la del día 1 es la misma
        b.seek({}, "Documentos", {"borrado.txt"}, -1); QVERIFY(f.wait(3000)); QCOMPARE(f[3][0].toString(), QString("2026-12-02 12.00.00"));
        b.seek({}, "Documentos", {}, -1); QVERIFY(f.wait(3000)); QVERIFY(f[4][1].toBool());
    }
    void recuperar() {
        Backup b; b.loadCopies(); QSignalSpy r(&b, &Backup::restored); const QString doc = home() + "/Documentos/";
        QCOMPARE(b.conflicts("2026-12-02 12.00.00", "Documentos", {"nota.txt", "borrado.txt", "fijo.txt"}), QStringList{"nota.txt"});
        b.restore("2026-12-02 12.00.00", "Documentos", {"borrado.txt"}, "omitir"); QVERIFY(r.wait(5000));
        QCOMPARE(r[0][0].toInt(), 1); QCOMPARE(get(doc + "borrado.txt"), QByteArray("vuelve"));
        b.restore("2026-12-02 12.00.00", "Documentos", {"nota.txt"}, "ambos"); QVERIFY(r.wait(5000));
        QCOMPARE(get(doc + "nota.txt"), QByteArray("tres, la de ahora")); QCOMPARE(get(doc + "nota (2 dic 2026).txt"), QByteArray("uno"));
        b.restore("2026-12-03 12.00.00", "Documentos", {"nota.txt"}, "sustituir"); QVERIFY(r.wait(5000));
        QCOMPARE(r[2][1].toString(), QString()); QCOMPARE(get(doc + "nota.txt"), QByteArray("dos más largo"));
        QCOMPARE(get(home() + "/.local/share/Trash/files/nota.txt"), QByteArray("tres, la de ahora"));     // lo de ahora no se pierde
        b.restore("2026-12-03 12.00.00", "", {"..", "a/b"}, "sustituir"); QVERIFY(r.wait(5000)); QCOMPARE(r[3][0].toInt(), 0);
        QVERIFY(QDir(doc).entryList({".recuperando*"}, QDir::AllEntries | QDir::Hidden).isEmpty());
    }
    void discos() {
        // Solo discos externos; nunca uno interno, aunque esté vacío
        const auto path = [](const char *p) { return QDBusObjectPath(p); };
        const QString B = "org.freedesktop.UDisks2.Block", D = "org.freedesktop.UDisks2.Drive", F = "org.freedesktop.UDisks2.Filesystem";
        const auto drive = [](bool usb) { return QVariantMap{{"Removable", usb}, {"ConnectionBus", usb ? "usb" : ""}, {"Model", "Modelo"}, {"Vendor", "Marca"}, {"Size", 64000000000ULL}}; };
        const auto block = [&](const char *d, const QString &type, bool sys) { return QVariantMap{{"Drive", QVariant::fromValue(path(d))}, {"IdType", type}, {"IdUsage", type.isEmpty() ? "" : "filesystem"}, {"IdUUID", type.isEmpty() ? "" : "u-" + type}, {"Size", 64000000000ULL}, {"HintSystem", sys}, {"IdLabel", "Etiqueta"}, {"Device", QByteArray("/dev/x\0", 7)}}; };
        const DbusObjects o{{path("/d/usb"), {{D, drive(true)}}}, {path("/d/sata"), {{D, drive(false)}}},
                            {path("/b/ext"), {{B, block("/d/usb", "ext4", false)}, {F, {}}}}, {path("/b/fat"), {{B, block("/d/usb", "vfat", false)}, {F, {}}}},
                            {path("/b/nuevo"), {{B, block("/d/usb", "", false)}}}, {path("/b/interno"), {{B, block("/d/sata", "ext4", true)}, {F, {}}}}, {path("/b/internoVacio"), {{B, block("/d/sata", "", true)}}}};
        QMap<QString, bool> got; for (const QVariant &v : Backup::candidates(o)) got[v.toMap().value("id").toString()] = v.toMap().value("ready").toBool();
        QCOMPARE(got, (QMap<QString, bool>{{"/b/ext", true}, {"/b/fat", false}, {"/b/nuevo", false}}));
        // La marca, una sola vez, aunque el modelo la repita
        DbusObjects r = o; const auto name = [&] { for (const QVariant &v : Backup::candidates(r)) if (v.toMap().value("id") == "/b/nuevo") return v.toMap().value("name").toString(); return QString(); };
        QCOMPARE(name(), QString("Marca Modelo")); r[path("/d/usb")][D]["Model"] = "MARCA X5"; QCOMPARE(name(), QString("MARCA X5"));
    }
    void borrarDisco() {
        qDBusRegisterMetaType<QByteArrayList>(); qDBusRegisterMetaType<DbusIfaces>(); qDBusRegisterMetaType<DbusObjects>();
        const QString B = "org.freedesktop.UDisks2.Block", D = "org.freedesktop.UDisks2.Drive", F = "org.freedesktop.UDisks2.Filesystem"; Discos u;
        const auto add = [&](const QString &n, bool usb) {
            u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/drives/" + n)][D] = {{"Removable", usb}, {"ConnectionBus", usb ? "usb" : ""}, {"Model", n}, {"Vendor", ""}, {"Size", 64000000000ULL}};
            u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/block/" + n)][B] = {{"Drive", QVariant::fromValue(QDBusObjectPath("/org/freedesktop/UDisks2/drives/" + n))}, {"IdType", "vfat"}, {"IdUsage", "filesystem"}, {"IdUUID", "AAAA"}, {"IdLabel", n}, {"Size", 64000000000ULL}, {"HintSystem", !usb}};
            u.objs[QDBusObjectPath("/org/freedesktop/UDisks2/block/" + n)][F] = {{"Size", 64000000000ULL}};
        };
        add("sda", false); add("sdb", true);
        const QString in = "/org/freedesktop/UDisks2/block/sda", ex = "/org/freedesktop/UDisks2/block/sdb";
        put(home() + "/.config/bc/copias.conf", ""); Backup b; QVERIFY(!b.configured()); b.setWatching(true);
        QTRY_COMPARE(b.disks().size(), 1); QCOMPARE(b.disks()[0].toMap().value("id").toString(), ex); QVERIFY(!b.disks()[0].toMap().value("ready").toBool());
        b.erase(in); b.use(ex); b.use(in); QTest::qWait(150); QVERIFY(u.calls.isEmpty());          // uno interno, jamás; uno sin preparar no se usa tal cual
        u.fail = "Format"; b.erase(ex); QCOMPARE(b.preparing(), ex); QTRY_VERIFY(!b.error().isEmpty()); QVERIFY(b.preparing().isEmpty()); QVERIFY(!b.configured());
        u.fail.clear(); u.calls.clear(); b.erase(ex); QTRY_VERIFY_WITH_TIMEOUT(b.configured(), 8000);
        QCOMPARE(u.calls, (QStringList{ex + " Format ext4", ex + " Mount"})); QVERIFY(get(home() + "/.config/bc/copias.conf").contains("DISCO=nuevo-uuid\n")); QVERIFY(b.error().isEmpty());
        QVERIFY(!u.opts.contains("encrypt.passphrase")); QVERIFY(!b.encrypted());
        b.forget(); QVERIFY(!QFileInfo::exists(home() + "/.config/bc/copias.conf")); QVERIFY(QFileInfo::exists(own()));     // las copias se quedan en el disco
        // Cifrado: la contraseña va a udisks y al llavero, nunca a los ajustes; y lo que se usa es el volumen de dentro
        u.calls.clear(); b.setWatching(true); QTRY_COMPARE(b.disks().size(), 1); const QVariantList antes = b.disks(); int veces = 0; bool quieta = true;
        const auto mira = connect(&b, &Backup::disksChanged, this, [&] { if (!b.preparing().isEmpty()) { ++veces; quieta &= b.disks() == antes; } });
        b.erase(ex, "clave larga"); QTRY_VERIFY_WITH_TIMEOUT(b.configured(), 8000); QVERIFY(veces > 0); QVERIFY(quieta); disconnect(mira);      // su fila no va y viene mientras se prepara
        const QByteArray c = get(home() + "/.config/bc/copias.conf");
        QCOMPARE(u.calls, (QStringList{ex + " Format ext4", ex + "_dentro Mount"})); QCOMPARE(u.opts.value("encrypt.passphrase").toString(), QString("clave larga")); QCOMPARE(u.opts.value("encrypt.type").toString(), QString("luks2"));
        QVERIFY(c.contains("DISCO=dentro-uuid\n")); QVERIFY(c.contains("CIFRADO=luks-uuid\n")); QVERIFY(!c.contains("clave larga")); QVERIFY(b.encrypted());
        // Volver a borrar uno cifrado y abierto: se cierra y se formatea el disco, no el volumen de dentro
        b.forget(); b.setWatching(true); QTRY_VERIFY(!b.disks().isEmpty() && b.disks()[0].toMap().value("id").toString() == ex + "_dentro");
        u.calls.clear(); b.erase(ex + "_dentro"); QTRY_VERIFY_WITH_TIMEOUT(b.configured(), 8000); QCOMPARE(u.calls.join(", "), QStringList({ex + "_dentro Unmount", ex + " Lock", ex + " Format ext4", ex + " Mount"}).join(", "));
        b.forget(); conf();
    }
    // «Abrir…» en Ajustes ▸ Copias: nadie había pedido antes la lista de unidades y la orden se perdía, girando para siempre
    void abrirSinLista() {
        qDBusRegisterMetaType<QByteArrayList>(); qDBusRegisterMetaType<DbusIfaces>(); qDBusRegisterMetaType<DbusObjects>(); Discos u; u.key = "clave larga";
        const QString d = "/org/freedesktop/UDisks2/drives/ext", ex = "/org/freedesktop/UDisks2/block/sdc1";
        u.objs[QDBusObjectPath(d)]["org.freedesktop.UDisks2.Drive"] = {{"Removable", true}, {"ConnectionBus", "usb"}};
        u.objs[QDBusObjectPath(ex)] = {{"org.freedesktop.UDisks2.Block", {{"Drive", QVariant::fromValue(QDBusObjectPath(d))}, {"IdType", "crypto_LUKS"}, {"IdUsage", "crypto"}, {"IdUUID", "luks-uuid"}, {"Size", 64000000000ULL}}},
                                       {"org.freedesktop.UDisks2.Encrypted", {{"CleartextDevice", QVariant::fromValue(QDBusObjectPath("/"))}}}};
        { Volumes v; QSignalSpy no(&v, &Volumes::passwordNeeded), si(&v, &Volumes::unlocked);
          v.unlock(ex, "mala", false); QTRY_COMPARE(no.count(), 1); QVERIFY(no[0][2].toBool()); QCOMPARE(si.count(), 0);
          v.unlock(ex, "clave larga", false); QTRY_COMPARE(si.count(), 1); QCOMPARE(si[0][0].toString(), ex); QCOMPARE(no.count(), 1); }
        // Si lo que falta es permiso (o se cancela la ventana de administrador), no se dice que la contraseña del disco esté mal
        u.objs[QDBusObjectPath(ex)]["org.freedesktop.UDisks2.Encrypted"]["CleartextDevice"] = QVariant::fromValue(QDBusObjectPath("/")); u.fail = "Unlock"; u.why = "NotAuthorizedDismissed";
        { Volumes v; QSignalSpy no(&v, &Volumes::passwordNeeded), sin(&v, &Volumes::denied);
          v.unlock(ex, "clave larga", false); QTRY_COMPARE(sin.count(), 1); QCOMPARE(sin[0][0].toString(), ex); QCOMPARE(no.count(), 0);
          v.unlock(ex, "clave larga", false, false, false); QTest::qWait(300); QCOMPARE(sin.count(), 1); QCOMPARE(no.count(), 0); }     // al conectarlo, en silencio
        u.fail.clear();
        { Volumes v; QSignalSpy ido(&v, &Volumes::gone); v.unlock("/org/freedesktop/UDisks2/block/quitado", "x", false); QTRY_COMPARE(ido.count(), 1); }
    }
    // El motor abre solo el disco cifrado con la contraseña del llavero, y lo deja como estaba
    void motorCifrado() {
        if (QStandardPaths::findExecutable("rsync").isEmpty() || QStandardPaths::findExecutable("jq").isEmpty()) QSKIP("Faltan rsync o jq");
        const QString bin = m_dir.filePath("bin"), log = m_dir.filePath("ordenes");
        const auto tool = [&](const char *n, const QByteArray &body) { put(bin + "/" + n, "#!/bin/bash\n" + body); QFile(bin + "/" + n).setPermissions(QFile::Permissions(0x7755)); };
        tool("udisksctl", "k=; for a in \"$@\"; do [ \"$p\" = --key-file ] && k=$(cat \"$a\"); p=$a; done; echo \"$1 ${@: -1} $k\" >> '" + log.toUtf8() + "'; exit 1\n");
        tool("secret-tool", "[ \"$*\" = 'lookup application bc-os account luks-de-prueba what disco' ] && printf 'clave larga'\n");
        conf("CIFRADO=luks-de-prueba\n"); QProcess p; QProcessEnvironment e = QProcessEnvironment::systemEnvironment(); e.remove("BC_COPIAS_DISCO"); e.insert("PATH", bin + ":" + e.value("PATH")); e.insert("BC_DISCOS", m_dir.filePath("uuid"));
        put(m_dir.filePath("uuid/luks-de-prueba"), ""); p.setProcessEnvironment(e);
        p.start("bash", {BC_SRC "/../build/overlay/usr/bin/bc-copias", "hacer", "--ya"}); QVERIFY(p.waitForFinished(30000));
        QCOMPARE(QString::fromUtf8(get(log)).trimmed(), QString("unlock /dev/stdin clave larga")); QVERIFY(get(home() + "/.local/state/bc/copias.json").contains("sin-disco")); conf();
    }
    void motor() {
        if (QStandardPaths::findExecutable("rsync").isEmpty() || QStandardPaths::findExecutable("jq").isEmpty()) QSKIP("Faltan rsync o jq");
        put(home() + "/.cache/basura", "x"); put(home() + "/Descargas/grande.iso", "x"); conf("EXCLUIR=" + home().toUtf8() + "/Descargas\n");
        QProcess p; p.start("bash", {BC_SRC "/../build/overlay/usr/bin/bc-copias", "hacer", "--ya"}); QVERIFY(p.waitForFinished(30000)); QCOMPARE(p.exitCode(), 0);
        Backup b; QCOMPARE(b.state().value("estado").toString(), QString("bien")); QVERIFY(!b.running()); b.loadCopies(); QCOMPARE(b.copies().size(), 4);
        const QString last = b.copies().last().toMap().value("id").toString();
        QCOMPARE(get(b.pathOf(last, "Documentos/fijo.txt")), QByteArray("igual")); QVERIFY(!b.has(last, ".cache/basura")); QVERIFY(!b.has(last, "Descargas/grande.iso"));
        QVERIFY(b.summary().contains("hoy"));
        // Lo que no cambia no ocupa otra vez: es el mismo archivo
        QThread::msleep(1100); p.start("bash", {BC_SRC "/../build/overlay/usr/bin/bc-copias", "hacer", "--ya"}); QVERIFY(p.waitForFinished(30000)); b.loadCopies(); QCOMPARE(b.copies().size(), 5);
        QProcess st; st.start("stat", {"-c", "%i", b.pathOf(last, "Documentos/fijo.txt"), b.pathOf(b.copies().last().toMap().value("id").toString(), "Documentos/fijo.txt")}); QVERIFY(st.waitForFinished());
        const auto in = st.readAllStandardOutput().split('\n'); QCOMPARE(in[0], in[1]);
        // «Hacer copia ahora» deja un aviso y el servicio lo recoge
        put(m_dir.filePath("bc-copias.ya"), ""); QThread::msleep(1100); p.start("bash", {BC_SRC "/../build/overlay/usr/bin/bc-copias", "hacer"}); QVERIFY(p.waitForFinished(30000)); b.loadCopies(); QCOMPARE(b.copies().size(), 6);
        QVERIFY(!QFileInfo::exists(m_dir.filePath("bc-copias.ya")));
        p.start("bash", {BC_SRC "/../build/overlay/usr/bin/bc-copias", "hacer"}); QVERIFY(p.waitForFinished(30000)); b.loadCopies(); QCOMPARE(b.copies().size(), 6);   // aún no toca
    }
};
int main(int argc, char **argv) {
    qputenv("DBUS_SYSTEM_BUS_ADDRESS", qgetenv("DBUS_SESSION_BUS_ADDRESS"));
    QCoreApplication app(argc, argv); T t; return QTest::qExec(&t, argc, argv);
}
#include "tst_copias.moc"
