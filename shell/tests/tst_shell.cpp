#include "../src/imagelab.h"
#include "../src/polkitagent.h"
#include "../src/pick.h"
#include "../src/proc.h"
#include <QImage>
#include <QPainter>
#include <QDBusMetaType>
#include <QDir>
#include <QFile>
#include <QSignalSpy>
#include <QTemporaryDir>
#include "../src/frontheld.h"
#include <QtTest>
#include "../src/filebrowser.h"
#include "../src/filework.h"
#include <sys/stat.h>
#include "../src/appindex.h"
#include "../src/clipboardhistory.h"
#include "../src/updatechecker.h"
#include "../src/sessionlist.h"
#include "../src/sysmonitor.h"
#include "../src/greetd.h"
#include "../src/launcher.h"
#include "../src/packagestore.h"
#include "../src/powercontrol.h"
#include "../src/systemstatus.h"
#include "../src/userlist.h"
#include "../src/swaycontrol.h"
#include "../src/usablearea.h"
#include "../src/installer.h"
#include "../src/weather.h"
#include "../src/appsettings.h"
#include "../src/desktopdata.h"
#include "../src/fileindex.h"

#include "../src/globalmenu.h"
#include <QDBusConnectionInterface>

// Una app cualquiera que publica sus menús (com.canonical.dbusmenu)
struct NodoMenu { int id = 0; QVariantMap p; QList<NodoMenu> hijos; };
Q_DECLARE_METATYPE(NodoMenu)
inline QDBusArgument &operator<<(QDBusArgument &a, const NodoMenu &n) {
    a.beginStructure(); a << n.id << n.p; a.beginArray(QMetaType::fromType<QDBusVariant>());
    for (const NodoMenu &h : n.hijos) a << QDBusVariant(QVariant::fromValue(h));
    a.endArray(); a.endStructure(); return a;
}
inline const QDBusArgument &operator>>(const QDBusArgument &a, NodoMenu &) { return a; }
class MenuDePrueba : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "com.canonical.dbusmenu")
public:
    int pulsada = 0, abierto = 0, sorda = 0;
    bool vacio = false;       // los menús llegan vacíos hasta que se abren (Firefox)
public slots:
    uint GetLayout(int, int, const QStringList &, NodoMenu &todo) {
        NodoMenu nuevo; nuevo.id = 2; nuevo.p = {{"label", "_Nuevo"}, {"shortcut", QVariant::fromValue(QList<QStringList>{{"Control", "n"}})}};
        NodoMenu otro; otro.id = 3; otro.p = {{"label", "Reciente"}};
        NodoMenu archivo; archivo.id = 1; archivo.p = {{"label", "_Archivo"}, {"children-display", "submenu"}}; if (!vacio || abierto) archivo.hijos = {nuevo}; if (abierto) archivo.hijos << otro;
        todo.hijos = {archivo}; return 1;
    }
    bool AboutToShow(int id) { if (sorda-- > 0) return false; abierto = id; return true; }
    void Event(int id, const QString &que, const QDBusVariant &, uint) { if (que == "clicked") pulsada = id; }
};

class TstShell : public QObject {
    Q_OBJECT
private slots:
    // Al cerrar una app, no se queda viva y sin ventana esperando a un programa (leer texto de una foto: hasta un minuto)
    void alCerrarNoEspera() {
        QElapsedTimer t; t.start(); QProcess a; a.start("sleep", {"30"}); QVERIFY(a.waitForStarted()); QVERIFY(!Proc::wait(a, 300)); QCOMPARE(a.state(), QProcess::NotRunning); QVERIFY(t.elapsed() < 2500);
        QProcess ok; ok.start("sh", {"-c", "sleep .3; exit 3"}); QVERIFY(Proc::wait(ok, 5000)); QCOMPARE(ok.exitCode(), 3); QVERIFY(Proc::wait(ok, 5000));
        QTimer::singleShot(300, qApp, [] { Proc::leaving() = true; }); int code = 9; QObject o; t.restart();
        Proc::run(&o, "sleep", {"30"}, [&](int c, const QString &, const QString &) { code = c; }, 60000); QTRY_COMPARE_WITH_TIMEOUT(code, -1, 8000); QVERIFY(t.elapsed() < 6000);
        QProcess b; b.start("sleep", {"30"}); QVERIFY(b.waitForStarted()); t.restart(); QVERIFY(!Proc::wait(b, 60000)); QVERIFY(t.elapsed() < 1500); Proc::leaving() = false;
    }
    // Pulsar dos veces «Guardar…» no abre dos paneles; cerrado el primero, se puede abrir otro
    void unSoloPanelDeArchivos() {
        QObject o; const auto up = [&] { return o.findChildren<QProcess *>().size(); }; bool got = false;
        Pick::open(&o, {}, [&](const QStringList &) { got = true; }); QCOMPARE(up(), 1); Pick::open(&o, {}, [](const QStringList &) {}); QCOMPARE(up(), 1);
        QTRY_COMPARE_WITH_TIMEOUT(up(), 0, 10000); QVERIFY(!got); Pick::open(&o, {}, [](const QStringList &) {}); QCOMPARE(up(), 1); QTRY_COMPARE_WITH_TIMEOUT(up(), 0, 10000);
    }
    // Foto de usuario: recortada en círculo, sustituye a la anterior y se puede quitar; no confunde usuarios parecidos
    void fotoDeUsuario() {
        QTemporaryDir d;
        qputenv("BC_FOTOS_DIR", d.path().toUtf8());
        const QByteArray antes = qgetenv("USER");
        qputenv("USER", "ana");
        QFile f(d.path() + "/foto-9-otra-ana.png"); QVERIFY(f.open(QIODevice::WriteOnly)); f.write("x"); f.close();
        QImage a(300, 200, QImage::Format_RGB32); a.fill(Qt::red);
        QVERIFY(a.save(d.path() + "/a.jpg"));
        AppSettings s;
        QSignalSpy spy(&s, &AppSettings::photoChanged);
        QVERIFY(AppSettings::userPhoto("ana").isEmpty());
        QVERIFY(s.setUserPhoto(d.path() + "/a.jpg"));
        const QString uno = AppSettings::userPhoto("ana");
        const QImage r(QUrl(uno).toLocalFile());
        QCOMPARE(r.size(), QSize(512, 512));
        QCOMPARE(qAlpha(r.pixel(2, 2)), 0);
        QVERIFY(qRed(r.pixel(256, 256)) > 240);
        QTest::qWait(3);
        QVERIFY(s.setUserPhoto(d.path() + "/a.jpg"));
        QVERIFY(AppSettings::userPhoto("ana") != uno);
        QVERIFY(!QFile::exists(QUrl(uno).toLocalFile()));
        QVERIFY(!s.setUserPhoto(d.path() + "/foto-9-otra-ana.png"));   // no es una imagen: se queda la que había
        QVERIFY(!AppSettings::userPhoto("ana").isEmpty());
        QVERIFY(s.setUserPhoto(""));
        QVERIFY(AppSettings::userPhoto("ana").isEmpty());
        QVERIFY(QFile::exists(d.path() + "/foto-9-otra-ana.png"));
        QVERIFY(AppSettings::userPhoto("../x").isEmpty());
        QCOMPARE(spy.count(), 3);
        qputenv("USER", antes); qunsetenv("BC_FOTOS_DIR");
    }
    // El inicio de sesión enseña la hora en 12 o 24 horas, como la tenga cada usuario en Ajustes
    void horaDelLogin() {
        QTemporaryDir d;
        qputenv("BC_FOTOS_DIR", d.path().toUtf8());
        const QByteArray antes = qgetenv("USER");
        qputenv("USER", "ana");
        AppSettings s; const bool de = s.clock24();
        s.setClock24(!de); s.setClock24(true);
        s.syncHours();
        QVERIFY(AppSettings::hours24("ana"));
        s.setClock24(false);
        QVERIFY(QFile::exists(d.path() + "/hora-ana"));
        QVERIFY(!AppSettings::hours24("ana"));
        QVERIFY(!AppSettings::hours24("otra"));
        QVERIFY(!AppSettings::hours24("../ana"));
        s.setClock24(de);
        qputenv("USER", antes); qunsetenv("BC_FOTOS_DIR");
    }
    void carpetaConContenido() {
        QTemporaryDir d;
        QVERIFY(!QuickTools::folderHasItems(d.path()));
        { QFile f(d.filePath(".oculto")); QVERIFY(f.open(QIODevice::WriteOnly)); }
        QVERIFY(!QuickTools::folderHasItems(d.path()));
        { QFile f(d.filePath("a")); QVERIFY(f.open(QIODevice::WriteOnly)); }
        QVERIFY(QuickTools::folderHasItems(d.path()));
        QVERIFY(!QuickTools::folderHasItems(d.filePath("nada")));
    }
    void indiceDeArchivos() {
        QTemporaryDir d; QDir r(d.path());
        r.mkpath("Documentos/Viajes/a/b"); r.mkpath(".oculto"); r.mkpath("Música");
        const auto touch = [&](const QString &p) { QFile f(r.filePath(p)); QVERIFY(f.open(QIODevice::WriteOnly)); };
        for (const char *p : {"Documentos/Presupuesto 2027.pdf", "Documentos/viejo presupuesto.txt", "Documentos/Viajes/a/b/Camión.txt", ".oculto/presupuesto.txt", "Música/superpresupuesto.mp3"}) touch(p);
        QFile::link(d.path(), r.filePath("bucle"));                       // un enlace a sí misma no la recorre sin fin
        FileIndex i(d.path());
        QVERIFY(i.refresh()); QVERIFY(!i.refresh());
        const auto h = i.search("presupuesto");
        QCOMPARE(h.size(), 3);
        QVERIFY(h[0].path.endsWith("Presupuesto 2027.pdf")); QVERIFY(h[1].path.endsWith("viejo presupuesto.txt")); QVERIFY(h[2].path.endsWith(".mp3"));
        QCOMPARE(i.search("CAMION").value(0).path, r.filePath("Documentos/Viajes/a/b/Camión.txt"));
        QVERIFY(i.search("viajes").value(0).dir); QVERIFY(!i.search("camión").value(0).dir);
        QVERIFY(i.search("t p").isEmpty()); QVERIFY(i.search("").isEmpty()); QCOMPARE(i.search("musica").size(), 1);
        touch("Documentos/Viajes/Nuevo.txt"); QVERIFY(QFile::remove(r.filePath("Música/superpresupuesto.mp3"))); QVERIFY(QDir(r.filePath("Documentos/Viajes/a")).removeRecursively());
        QVERIFY(i.refresh());
        QCOMPARE(i.search("nuevo").size(), 1); QCOMPARE(i.search("presupuesto").size(), 2); QVERIFY(i.search("camion").isEmpty());
    }
    void direccionesDeRed() {
        const QString route = "Iface\tDestination\tGateway \tFlags\tRefCnt\tUse\tMetric\tMask\n"
                              "enp1s0\t0001A8C0\t00000000\t0001\t0\t0\t100\t00FFFFFF\nenp1s0\t00000000\t0101A8C0\t0003\t0\t0\t100\t00000000\n";
        QCOMPARE(QuickTools::parseGateway(route, "enp1s0"), QString("192.168.1.1"));
        QVERIFY(QuickTools::parseGateway(route, "wlan0").isEmpty());
        QCOMPARE(QuickTools::parseResolv("# x\nnameserver 127.0.0.53\nnameserver 9.9.9.9\nnameserver 9.9.9.9\nsearch casa\n"), QStringList{"9.9.9.9"});
    }
    void letrasDeCanciones() {
        const QVariantList l = MusicPlayer::parseLyrics("[ar:Los Pinares]\r\n[00:05.50][01:05]Vuelve\n[00:01]Uno\n");
        QCOMPARE(l.size(), 3);
        QCOMPARE(l[0].toMap().value("text").toString(), QString("Uno"));
        QCOMPARE(l[1].toMap().value("t").toDouble(), 5.5);
        QCOMPARE(l[2].toMap().value("t").toDouble(), 65.0);
        QCOMPARE(MusicPlayer::parseLyrics("Uno\n\nDos\n").size(), 3);
        QCOMPARE(MusicPlayer::parseLyrics("Uno")[0].toMap().value("t").toDouble(), -1.0);
        QVERIFY(MusicPlayer::parseLyrics("").isEmpty());
    }
    void ratonYBarras() {
        const QString raton = "I: Bus=0003\nN: Name=\"USB Optical Mouse\"\nH: Handlers=event3 mouse0 \n";
        const QString pad = "I: Bus=0018\nN: Name=\"ELAN Touchpad\"\nH: Handlers=event5 mouse1 \n";
        const QString teclado = "I: Bus=0011\nN: Name=\"AT Keyboard\"\nH: Handlers=sysrq kbd event0 \n";
        QVERIFY(AppSettings::mouseIn(teclado + "\n" + raton));
        QVERIFY(!AppSettings::mouseIn(teclado + "\n" + pad));       // solo trackpad: barras al desplazarse
        QVERIFY(AppSettings::mouseIn(pad + "\n" + raton));
        QVERIFY(!AppSettings::mouseIn(""));
    }
    void tamanosComoMacOS() {
        const QLocale antes;
        QLocale::setDefault(QLocale("es_ES"));
        QCOMPARE(SysMonitor::formatBytes(0), QString("0 B"));
        QCOMPARE(SysMonitor::formatBytes(4096), QString("4 KB"));
        QCOMPARE(SysMonitor::formatBytes(qint64(1572864)), QString("1,5 MB"));
        QCOMPARE(SysMonitor::formatBytes(qint64(2) << 30), QString("2 GB"));
        QCOMPARE(SysMonitor::formatBytes(qint64(183.74 * 1073741824.0)), QString("183,74 GB"));
        QLocale::setDefault(antes);
    }
    void almacenamientoPorCarpetas() {
        QuickTools q;
        QSignalSpy sp(&q, &QuickTools::storageScanned);
        q.scanStorage();
        QVERIFY(sp.wait(20000));
        for (const QVariant &v : sp[0][0].toMap()) QVERIFY(v.toLongLong() >= 0);
    }
    // Buscar en todo Inicio: lo que no existe también termina (para poder decir «Sin resultados»)
    void buscarEnInicio() {
        QTemporaryDir t; const QByteArray old = qgetenv("HOME"); qputenv("HOME", t.path().toUtf8());
        QVERIFY(QDir(t.path()).mkpath("Viajes/Lago")); QFile f(t.filePath("Viajes/Lago azul.txt")); QVERIFY(f.open(QIODevice::WriteOnly)); f.close();
        {
            QuickTools q; q.searchFiles("zzzz");
            QTRY_COMPARE(q.fileQuery(), QString("zzzz")); QVERIFY(q.fileResults().isEmpty());
            q.searchFiles("lago"); QTRY_COMPARE(q.fileQuery(), QString("lago")); QCOMPARE(q.fileResults().size(), 2);
        }
        qputenv("HOME", old);
    }
    // Finder: deshacer, ocultos, «Ir a la carpeta» y renombrar varios
    void archivosDeshacer() {
        QTemporaryDir t; QDir d(t.path());
        const QByteArray old = qgetenv("XDG_DATA_HOME"); qputenv("XDG_DATA_HOME", (t.path() + "/datos").toUtf8());
        QVERIFY(d.mkpath("a/dentro"));
        auto put = [&](const QString &n) { QFile f(d.filePath("a/" + n)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(n.toUtf8()); };
        auto has = [&](const QString &n) { return QFileInfo::exists(d.filePath("a/" + n)); };
        auto read = [&](const QString &n) { QFile f(d.filePath("a/" + n)); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); };
        for (const char *n : {"1.txt", "2.txt", "3.txt", ".oculto"}) put(n);
        FileBrowser b; b.open(d.filePath("a"));
        QCOMPARE(b.rowCount(), 4);
        b.setShowHidden(true); QCOMPARE(b.rowCount(), 5);
        b.setShowHidden(false); QCOMPARE(b.rowCount(), 4);
        QVERIFY(b.renamePath(d.filePath("a/1.txt"), "uno.txt")); QVERIFY(has("uno.txt"));
        QVERIFY(!b.renamePath(d.filePath("a/uno.txt"), "2.txt"));                     // ya existe: no se pisa
        QVERIFY(b.undo()); QVERIFY(has("1.txt") && !has("uno.txt"));
        QVERIFY(b.transfer(d.filePath("a/1.txt"), d.filePath("a/dentro"), false)); QVERIFY(!has("1.txt"));
        QVERIFY(b.undo()); QVERIFY(has("1.txt") && !has("dentro/1.txt"));
        QVERIFY(b.transfer(d.filePath("a/1.txt"), d.filePath("a/dentro"), true)); QTRY_VERIFY(has("dentro/1.txt") && !b.working());
        QVERIFY(b.undo()); QVERIFY(has("1.txt") && !has("dentro/1.txt"));
        b.group(true); b.trashFile(d.filePath("a/1.txt")); b.trashFile(d.filePath("a/2.txt")); b.group(false);
        QVERIFY(!has("1.txt") && !has("2.txt"));
        QVERIFY(b.undo()); QVERIFY(has("1.txt") && has("2.txt"));                      // los dos de una vez
        // «1, 2, 3» → «2, 3, 4»: ningún archivo se pierde ni se pisa, y se deshace igual
        const QStringList p{d.filePath("a/1.txt"), d.filePath("a/2.txt"), d.filePath("a/3.txt")};
        QVERIFY(b.renameMany(p, {"2.txt", "3.txt", "4.txt"}));
        QCOMPARE(read("2.txt"), QString("1.txt")); QCOMPARE(read("4.txt"), QString("3.txt")); QVERIFY(!has("1.txt"));
        QVERIFY(b.undo()); QCOMPARE(read("1.txt"), QString("1.txt")); QCOMPARE(read("3.txt"), QString("3.txt")); QVERIFY(!has("4.txt"));
        QVERIFY(!b.renameMany(p, {"x", "x", "y"})); QVERIFY(!b.renameMany(p, {"dentro", "y", "z"})); QVERIFY(has("1.txt"));
        const QString made = b.createFolder("nueva"); QVERIFY(QFileInfo(made).isDir());
        QVERIFY(b.undo()); QVERIFY(!QFileInfo::exists(made));
        // Pegar varios: con nombre libre, avisa al terminar y se deshace de una vez
        QSignalSpy landed(&b, &FileBrowser::landed);
        QVERIFY(b.bring({d.filePath("a/1.txt"), d.filePath("a/dentro"), d.filePath("a/no-existe")}, d.filePath("a"), true));
        QVERIFY(landed.count() || landed.wait(5000)); QCOMPARE(landed.count(), 1);
        QCOMPARE(landed[0][1].toStringList(), (QStringList{d.filePath("a/1 copia.txt"), d.filePath("a/dentro copia")}));
        QVERIFY(has("1 copia.txt") && has("dentro copia"));
        QVERIFY(b.undo()); QVERIFY(!has("1 copia.txt") && !has("dentro copia") && has("1.txt") && has("dentro"));
        QCOMPARE(b.complete(d.filePath("a/DEN")), QStringList{d.filePath("a/dentro")});
        QVERIFY(b.goTo("dentro")); QCOMPARE(b.path(), d.filePath("a/dentro"));
        QVERIFY(b.goTo(d.filePath("a/1.txt"))); QCOMPARE(b.path(), d.filePath("a"));   // un archivo: su carpeta
        QVERIFY(!b.goTo("no-existe")); QVERIFY(!b.goTo("  "));
        qputenv("XDG_DATA_HOME", old);
        if (old.isEmpty()) qunsetenv("XDG_DATA_HOME");
    }
    // Copiar o llevar algo a otro disco no para la ventana, se ve cuánto va, se puede cancelar y nunca deja medio archivo
    void archivosEnSegundoPlano() {
        QTemporaryDir t, far("/dev/shm/bc-prueba-XXXXXX");
        const QByteArray old = qgetenv("XDG_DATA_HOME"), path = qgetenv("PATH"); qputenv("XDG_DATA_HOME", (t.path() + "/datos").toUtf8());
        QDir d(t.path()); for (const char *n : {"a", "b", "c", "bin"}) QVERIFY(d.mkpath(n));
        const auto put = [&](const QString &n, const QByteArray &x) { QFile f(d.filePath(n)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(x); };
        const auto rest = [](const QString &dir) { return QDir(dir).entryList({".bc-copia-*"}, QDir::AllEntries | QDir::Hidden); };
        FileBrowser b; b.open(d.filePath("c")); QSignalSpy landed(&b, &FileBrowser::landed), bad(&b, &FileBrowser::operationFailed);
        // Dos con el mismo nombre en el mismo viaje: ninguno pisa al otro
        put("a/x.txt", "a"); put("b/x.txt", "b");
        QVERIFY(b.bring({d.filePath("a/x.txt"), d.filePath("b/x.txt")}, d.filePath("c"), true)); QVERIFY(landed.wait(5000));
        QCOMPARE(QDir(d.filePath("c")).entryList(QDir::Files), (QStringList{"x copia.txt", "x.txt"})); QVERIFY(b.undo());
        // Un cp que no acaba nunca: la ventana sigue viva y cancelar no deja rastro
        put("bin/cp", "#!/bin/sh\nfor f; do :; done\necho a medias > \"$f\"\nexec sleep 60\n"); QFile::setPermissions(d.filePath("bin/cp"), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        qputenv("PATH", (d.filePath("bin") + ":").toUtf8() + path); landed.clear();
        QElapsedTimer took; took.start(); QVERIFY(b.bring({d.filePath("a/x.txt")}, d.filePath("c"), true)); QVERIFY(took.elapsed() < 1000);
        QVERIFY(b.working() && b.workStoppable()); QCOMPARE(b.workLabel(), QString("Copiando «x.txt» a «c»"));
        QTRY_COMPARE(rest(d.filePath("c")).size(), 1); b.reload(); QCOMPARE(b.rowCount(), 0);     // lo que está a medias no se enseña
        b.stopWork(); QTRY_VERIFY(!b.working()); QCOMPARE(rest(d.filePath("c")).size(), 0); QCOMPARE(landed.count(), 0); QCOMPARE(bad.count(), 0);
        qputenv("PATH", path);
        // Lo que no cabe se dice antes de empezar
        { QFile f(d.filePath("a/enorme")); QVERIFY(f.open(QIODevice::WriteOnly)); if (f.resize(qint64(1) << 43)) { f.close(); QVERIFY(b.bring({f.fileName()}, far.isValid() ? far.path() : d.filePath("c"), true)); QVERIFY(bad.wait(5000)); QVERIFY2(bad[0][0].toString().startsWith("No cabe en "), qPrintable(bad[0][0].toString())); bad.clear(); f.remove(); } }
        struct stat s1, s2; const bool two = far.isValid() && ::stat(qPrintable(t.path()), &s1) == 0 && ::stat(qPrintable(far.path()), &s2) == 0 && s1.st_dev != s2.st_dev;
        if (two) {
            put("a/grande.bin", QByteArray(48 << 20, 'x')); { QFile f(d.filePath("a/grande.bin")); QVERIFY(f.open(QIODevice::ReadWrite)); f.setFileTime(QDateTime(QDate(2020, 2, 3), QTime(4, 5)), QFileDevice::FileModificationTime); }
            b.open(far.path()); landed.clear(); bool half = false; connect(&b, &FileBrowser::workChanged, &b, [&] { half = half || (b.workProgress() > 0 && b.workProgress() < 1); });
            QVERIFY(b.bring({d.filePath("a/grande.bin")}, far.path(), false)); QVERIFY(b.working()); QVERIFY(landed.wait(20000));
            const QFileInfo there(far.filePath("grande.bin")); QCOMPARE(there.size(), qint64(48 << 20)); QCOMPARE(there.lastModified().date(), QDate(2020, 2, 3)); QVERIFY(!QFileInfo::exists(d.filePath("a/grande.bin")));
            QVERIFY(b.undo() && b.working()); QTRY_VERIFY(!b.working()); QVERIFY(QFileInfo::exists(d.filePath("a/grande.bin")) && !QFileInfo::exists(far.filePath("grande.bin")));
            // De otro disco a la papelera, y de vuelta
            QVERIFY(QFile::copy(d.filePath("b/x.txt"), far.filePath("x.txt"))); QCOMPARE(b.trash({far.filePath("x.txt")}), 1); QTRY_VERIFY(!b.working() && !QFileInfo::exists(far.filePath("x.txt")));
            QVERIFY(QFileInfo::exists(t.path() + "/datos/Trash/info/x.txt.trashinfo") || QFileInfo::exists(t.path() + "/datos/Trash/info/x 2.txt.trashinfo"));
            QVERIFY(b.undo()); QTRY_VERIFY(!b.working() && QFileInfo::exists(far.filePath("x.txt"))); QCOMPARE(bad.count(), 0);
        }
        QCOMPARE(FileWork::left(38), QString("quedan unos 40 segundos")); QCOMPARE(FileWork::left(70), QString("queda 1 minuto")); QCOMPARE(FileWork::left(7200), QString("quedan unas 2 horas"));
        qputenv("XDG_DATA_HOME", old); if (old.isEmpty()) qunsetenv("XDG_DATA_HOME");
    }
    void navegacionYFiltro() {
        QTemporaryDir t;
        QVERIFY(t.isValid());
        QDir d(t.path());
        QVERIFY(d.mkpath("Carpeta/Sub"));
        for (const char *n : {"nota.txt", "foto.png", "Carpeta/dentro.md"}) {
            QFile f(d.filePath(n));
            QVERIFY(f.open(QIODevice::WriteOnly));
        }
        FileBrowser b;
        b.open(t.path());
        QCOMPARE(b.path(), QDir::cleanPath(t.path()));
        QCOMPARE(b.rowCount(), 3);
        QCOMPARE(b.data(b.index(0), FileBrowser::NameRole).toString(), QString("Carpeta"));  // carpetas primero
        QCOMPARE(b.data(b.index(0), FileBrowser::KindRole).toString(), QString("carpeta"));
        QCOMPARE(b.data(b.index(1), FileBrowser::KindRole).toString(), QString("imagen"));
        b.setFilter("NOTA");
        QCOMPARE(b.rowCount(), 1);
        b.setFilter("zzz");
        QCOMPARE(b.rowCount(), 0);
        b.setFilter("");
        b.activate(0);  // entra en Carpeta
        QVERIFY(b.path().endsWith("/Carpeta"));
        QCOMPARE(b.rowCount(), 2);
        QVERIFY(b.canBack());
        QVERIFY(!b.canForward());
        b.back();
        QCOMPARE(b.rowCount(), 3);
        QVERIFY(b.canForward());
        b.forward();
        QVERIFY(b.path().endsWith("/Carpeta"));
        b.up();
        QCOMPARE(b.path(), QDir::cleanPath(t.path()));
        b.open(d.filePath("Carpeta/Sub"));
        const QVariantList c = b.crumbs();
        QCOMPARE(c.last().toMap().value("name").toString(), QString("Sub"));
        QCOMPARE(c.first().toMap().value("path").toString(), QString("/"));
    }
    void autorizacion() {
        QVERIFY(PolkitAgent::isFingerPrompt("Place your finger on the fingerprint reader")); QVERIFY(PolkitAgent::isFingerPrompt("Pase el dedo por el lector"));
        QVERIFY(!PolkitAgent::isFingerPrompt("Password: "));
        QCOMPARE(PolkitAgent::unescape("Contrase\\303\\261a:\\n"), QString::fromUtf8("Contraseña:")); QCOMPARE(PolkitAgent::unescape("a\\\\b\\\"c"), QString("a\\b\"c"));
        // Quien lo pide es la app, y lo que el sistema trae en inglés se dice en castellano, sin rutas
        QCOMPARE(PolkitAgent::asker("bc-shell\n", QByteArray("/usr/bin/bc-shell\0--app\0files\0", 32)), QString("bc-files")); QCOMPARE(PolkitAgent::asker("bc-shell\n", QByteArray("bc-shell\0--panel\0", 17)), QString("bc-shell")); QCOMPARE(PolkitAgent::asker("firefox\n", {}), QString("firefox"));
        const QMap<QString, QString> disco{{"device.name", "Copias BC OS (/dev/mapper/luks-96d3)"}};
        QCOMPARE(PolkitAgent::wording("org.freedesktop.udisks2.filesystem-mount-system", "Authentication is required to mount Copias BC OS (/dev/mapper/luks-96d3)", disco), QString("Hace falta tu permiso para abrir el disco «Copias BC OS»."));
        QCOMPARE(PolkitAgent::wording("org.bcos.instalar", "Se necesita autorización para instalar programas", {}), QString("Se necesita autorización para instalar programas"));
        // El panel entiende la petición tal como la manda polkit: a(sa{sv})
        PolkitAgent a; QCOMPARE(QString(QDBusMetaType::typeToSignature(QMetaType::fromType<QList<PolkitSubject>>())), QString("a(sa{sv})"));
        QVERIFY(!a.active());
    }
    void herramientasDeImagen() {
        // Sujeto: un círculo claro sobre un fondo liso se separa entero; un fondo sin nada no da sujeto
        QImage foto(400, 300, QImage::Format_RGB32); foto.fill(QColor(40, 90, 60));
        { QPainter p(&foto); p.setRenderHint(QPainter::Antialiasing); p.setPen(Qt::NoPen); p.setBrush(QColor(235, 120, 60)); p.drawEllipse(QPointF(200, 150), 80, 80); p.setBrush(Qt::white); p.drawEllipse(QPointF(175, 130), 14, 14); p.drawEllipse(QPointF(225, 130), 14, 14); }
        const QString modelo = QStringLiteral(BC_SRC "/assets/modelos/u2netp.bin");
        const QImage m = ImageLab::subjectMask(foto, modelo);
        QVERIFY(!m.isNull()); QCOMPARE(m.size(), foto.size());
        QVERIFY(qGray(m.pixel(200, 170)) > 200); QVERIFY(qGray(m.pixel(20, 20)) < 40);
        QVERIFY(ImageLab::subjectMask(foto, "/no/existe").isNull());
        // Borrador: una mancha sobre un degradado desaparece y lo demás no se toca
        QImage g(200, 160, QImage::Format_RGB32);
        for (int y = 0; y < 160; ++y) for (int x = 0; x < 200; ++x) g.setPixel(x, y, qRgb(60 + x / 2, 80 + y / 2, 140));
        QImage sucia = g, mask(200, 160, QImage::Format_Grayscale8); mask.fill(0);
        { QPainter p(&sucia); p.fillRect(90, 70, 20, 20, Qt::red); QPainter q(&mask); q.fillRect(86, 66, 28, 28, Qt::white); }
        const QImage limpia = ImageLab::inpaint(sucia, mask);
        const QColor c(limpia.pixel(100, 80)), e(g.pixel(100, 80));
        QVERIFY2(qAbs(c.red() - e.red()) < 22 && qAbs(c.green() - e.green()) < 22 && qAbs(c.blue() - e.blue()) < 22, qPrintable(c.name() + " / " + e.name()));
        QCOMPARE(limpia.pixel(10, 10), g.pixel(10, 10));
        const QVariantList w = ImageLab::parseTsv("level\tpage\n5\t1\t2\t1\t3\t1\t10\t20\t30\t12\t96.1\tHola\n5\t1\t2\t1\t3\t2\t50\t20\t30\t12\t12\truido\n");
        QCOMPARE(w.size(), 1); QCOMPARE(w[0].toMap()["t"].toString(), QString("Hola")); QCOMPARE(w[0].toMap()["line"].toString(), QString("2.1.3"));
        // Recuerdos: el mismo día de otros años va primero; meses con 3 fotos o más y días con 5 o más
        QList<QPair<QDateTime, QString>> fotos;
        auto foto2 = [&](int a, int me, int d, int n) { for (int k = 0; k < n; ++k) fotos << qMakePair(QDateTime(QDate(a, me, d), QTime(10, k)), QString("%1-%2-%3-%4").arg(a).arg(me).arg(d).arg(k)); };
        foto2(2024, 12, 22, 2); foto2(2025, 8, 3, 6); foto2(2025, 8, 9, 30); foto2(2026, 1, 1, 2);
        const QVariantList r = ImageLab::groupMemories(fotos, QDate(2026, 12, 22));
        QCOMPARE(r.size(), 4);
        QCOMPARE(r[0].toMap()["count"].toInt(), 2); QCOMPARE(r[1].toMap()["title"].toString(), QString("Agosto")); QCOMPARE(r[1].toMap()["paths"].toStringList().size(), 24);
        QCOMPARE(r[2].toMap()["count"].toInt(), 30); QCOMPARE(r[3].toMap()["count"].toInt(), 6);
    }
    void archivosOrdenYFechas() {
        const QDate hoy(2026, 12, 21);
        const QString nb = QString(QChar(0x202f));
        QCOMPARE(FileBrowser::whenText(QDateTime(hoy, QTime(20, 30)), hoy, false), QString("hoy, 8:30%1p.%1m.").arg(nb));
        QCOMPARE(FileBrowser::whenText(QDateTime(hoy.addDays(-2), QTime(13, 5)), hoy, false), QString("anteayer, 1:05%1p.%1m.").arg(nb));
        QCOMPARE(FileBrowser::whenText(QDateTime(hoy.addDays(-1), QTime(0, 7)), hoy, true), QString("ayer, 0:07"));
        QCOMPARE(FileBrowser::whenText(QDateTime(QDate(2026, 12, 18), QTime(18, 21)), hoy, false), QString("18 dic 2026, 6:21%1p.%1m.").arg(nb));
        QCOMPARE(FileBrowser::sizeText(407, false), QString("407 bytes"));
        QCOMPARE(FileBrowser::sizeText(4096, false), QString("4 KB"));
        QCOMPARE(FileBrowser::sizeText(928800000, false), QString("928,8 MB"));
        QCOMPARE(FileBrowser::sizeText(12000000, false), QString("12 MB"));
        QCOMPARE(FileBrowser::sizeText(183740000000, false), QString("183,74 GB"));
        QCOMPARE(FileBrowser::sizeText(9, true), QString("--"));
        QTemporaryDir t;
        const QDir d(t.path());
        QVERIFY(d.mkpath("Z carpeta"));
        const QList<QPair<QString, int>> files{{"Tema 10.txt", 10}, {"Tema 2.txt", 500}, {"foto.png", 90}};
        int i = 0;
        for (const auto &[n, s] : files) {
            QFile f(d.filePath(n)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(QByteArray(s, 'x'));
            f.flush(); f.setFileTime(QDateTime(QDate(2026, 1, 1 + i++), QTime(12, 0)), QFileDevice::FileModificationTime);
        }
        FileBrowser b;
        b.open(t.path());
        auto names = [&b] { QStringList l; for (int k = 0; k < b.rowCount(); ++k) l << b.nameAt(k); return l; };
        QCOMPARE(names(), (QStringList{"Z carpeta", "foto.png", "Tema 2.txt", "Tema 10.txt"}));     // natural, carpetas primero
        b.sortBy("tamano");
        QVERIFY(b.sortDesc());
        QCOMPARE(names(), (QStringList{"Tema 2.txt", "foto.png", "Tema 10.txt", "Z carpeta"}));
        b.sortBy("tamano");
        QCOMPARE(names().last(), QString("Tema 2.txt"));
        b.sortBy("fecha");
        QCOMPARE(names().mid(1), (QStringList{"foto.png", "Tema 2.txt", "Tema 10.txt"}));
        b.setGroups(true);
        QCOMPARE(b.data(b.index(0), FileBrowser::SectionRole).toString(), QString("Hoy"));
        QVERIFY(FileBrowser::isArchive("a.tar.gz") && FileBrowser::isArchive("B.ZIP") && !FileBrowser::isArchive("zip.txt"));
    }
    void papeleraYOperaciones() {
        QTemporaryDir t;
        QVERIFY(t.isValid());
        qputenv("XDG_DATA_HOME", (t.path() + "/data").toUtf8());
        QDir d(t.path());
        QVERIFY(d.mkpath("trabajo"));
        QFile f(d.filePath("trabajo/nota.txt"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("hola");
        f.close();
        FileBrowser b;
        b.open(d.filePath("trabajo"));
        QCOMPARE(b.rowCount(), 1);
        QVERIFY(b.newFolder("Nueva"));
        QVERIFY(b.newFolder("Nueva"));  // nombre repetido: "Nueva 2"
        QCOMPARE(b.rowCount(), 3);
        int row = -1;
        for (int i = 0; i < b.rowCount(); ++i) if (b.nameAt(i) == "nota.txt") row = i;
        QVERIFY(row >= 0);
        QVERIFY(b.renameAt(row, "apuntes.txt"));
        QVERIFY(QFile::exists(d.filePath("trabajo/apuntes.txt")));
        QVERIFY(!b.renameAt(0, "a/b"));
        for (int i = 0; i < b.rowCount(); ++i) if (b.nameAt(i) == "apuntes.txt") row = i;
        QVERIFY(b.trashAt(row));
        QVERIFY(!QFile::exists(d.filePath("trabajo/apuntes.txt")));
        QVERIFY(QFile::exists(t.path() + "/data/Trash/files/apuntes.txt"));
        QFile info(t.path() + "/data/Trash/info/apuntes.txt.trashinfo");
        QVERIFY(info.open(QIODevice::ReadOnly));
        QVERIFY(QString::fromUtf8(info.readAll()).contains("Path=" + d.filePath("trabajo/apuntes.txt")));
        b.openTrash();
        QVERIFY(b.inTrash());
        QCOMPARE(b.rowCount(), 1);
        QVERIFY(b.restoreAt(0));
        QVERIFY(QFile::exists(d.filePath("trabajo/apuntes.txt")));
        b.open(d.filePath("trabajo"));
        for (int i = 0; i < b.rowCount(); ++i) if (b.nameAt(i) == "apuntes.txt") row = i;
        QVERIFY(b.trashAt(row));
        b.openTrash();
        QVERIFY(b.deleteAt(0));
        QTRY_COMPARE(b.rowCount(), 0);
        QVERIFY(b.emptyTrash());
        QTRY_VERIFY(!b.working());
        // Papelera con contenido: se vacía en segundo plano con progreso
        b.open(d.filePath("trabajo"));
        QFile f2(d.filePath("trabajo/borrar.txt")); QVERIFY(f2.open(QIODevice::WriteOnly)); f2.write("x"); f2.close();
        b.reload(); row = -1;
        for (int i = 0; i < b.rowCount(); ++i) if (b.nameAt(i) == "borrar.txt") row = i;
        QVERIFY(row >= 0 && b.trashAt(row));
        b.openTrash();
        QCOMPARE(b.rowCount(), 1);
        QVERIFY(b.emptyTrash());
        QTRY_VERIFY(!b.working());
        QCOMPARE(b.workProgress(), 1.0);
        QCOMPARE(b.rowCount(), 0);
        QVERIFY(!b.trashAt(0));  // no se puede enviar a la papelera desde la papelera
    }
    void carpetaInexistente() {
        FileBrowser b;
        b.open("/no/existe/bc");
        QVERIFY(!b.available());
        QCOMPARE(b.rowCount(), 0);
    }
    void lanzador() {
        Launcher l;
        QCOMPARE(Launcher::appIdFor("archivos"), QString("bc-files"));
        QCOMPARE(Launcher::appIdFor("terminal"), QString("Alacritty"));
        QVERIFY(AppIndex::isHiddenId("cmake-gui.desktop"));
        QVERIFY(AppIndex::isHiddenId("lstopo.desktop"));     // viene con flatpak: «Hardware Locality lstopo» salía al buscar
        QVERIFY(!AppIndex::isHiddenId("firefox.desktop"));
        QCOMPARE(Launcher::appIdFor("navegador"), QString("firefox"));
        qputenv("BC_SHELL_BIN", "/bin/true");
        QCOMPARE(l.launch("tienda"), QString("started"));
        QCOMPARE(l.launch("musica"), QString("started"));          // Música ya es una app de BC
        QCOMPARE(l.launch("no-existe"), QString("unavailable"));
        // Pedir otra carpeta con Archivos ya abierto se perdía: el segundo disco del escritorio no se abría
        { QTemporaryDir d; const QString log = d.filePath("pedidas"), sh = d.filePath("app"); QFile f(sh); QVERIFY(f.open(QIODevice::WriteOnly));
          f.write(("#!/bin/sh\necho \"$@\" >> '" + log + "'\nsleep 5\n").toUtf8()); f.close(); f.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); qputenv("BC_SHELL_BIN", sh.toUtf8());
          const auto asked = [&] { QFile l(log); return l.open(QIODevice::ReadOnly) ? QString::fromUtf8(l.readAll()).split('\n', Qt::SkipEmptyParts) : QStringList(); };
          Launcher k; k.launch("archivos", "/uno"); QTRY_COMPARE(asked().size(), 1); k.launch("archivos", "/dos"); QTRY_COMPARE(asked().size(), 2); QVERIFY(asked()[1].endsWith("--open /dos"));
          k.launch("archivos"); QTest::qWait(300); QCOMPARE(asked().size(), 2); }                          // sin pedir nada, aún está saliendo: una sola
        qputenv("BC_TERMINAL", "bc-no-existe-xyz");
        QCOMPARE(l.launch("terminal"), QString("failed"));
        qputenv("BC_TERMINAL", "sleep");  // sin argumentos termina con error; basta para ver el ciclo de vida
        QCOMPARE(l.launch("terminal"), QString("started"));
        QVERIFY(l.isRunning("terminal"));
        QTRY_VERIFY_WITH_TIMEOUT(!l.isRunning("terminal"), 6000);
    }
    void analizadoresDeEstado() {
        auto v = SystemStatus::parseWpctl("Volume: 0.45\n");
        QVERIFY(v.ok); QCOMPARE(v.value, 0.45); QVERIFY(!v.muted);
        v = SystemStatus::parseWpctl("Volume: 0.80 [MUTED]\n");
        QVERIFY(v.ok); QVERIFY(v.muted);
        QVERIFY(!SystemStatus::parseWpctl("Could not connect").ok);
        const auto n = SystemStatus::parseNmcliDevices("lo:loopback:unmanaged:\nwlan0:wifi:connected:Casa\\:5G\neth0:ethernet:unavailable:\n");
        QVERIFY(n.hasWifi); QVERIFY(n.online); QVERIFY(!n.wired); QCOMPARE(n.connection, QString("Casa:5G"));
        const auto x = SystemStatus::parseNmcliDevices("enp0s5:ethernet:connected (externally):enp0s5\n");
        QVERIFY(x.online);
        const auto e = SystemStatus::parseNmcliDevices("eth0:ethernet:connected:Wired connection 1\n");
        QVERIFY(!e.hasWifi); QVERIFY(e.online); QVERIFY(e.wired);
        QCOMPARE(SystemStatus::parseNmcliSignal("no:40:Otra\nyes:78:Casa\n"), 78);
        QCOMPARE(SystemStatus::parseNmcliSignal("no:40:Otra\n"), -1);
        QCOMPARE(SystemStatus::signalBars(10), 0);
        QCOMPARE(SystemStatus::signalBars(30), 1);
        QCOMPARE(SystemStatus::signalBars(60), 2);
        QCOMPARE(SystemStatus::signalBars(90), 3);
        QVERIFY(SystemStatus::parseBluetoothPowered("Controller AA\n\tPowered: yes\n"));
        QVERIFY(!SystemStatus::parseBluetoothPowered("Controller AA\n\tPowered: no\n"));
        bool ok = false; double f = 0;
        SystemStatus::parseBrightnessctl("intel_backlight,backlight,500,50%,1000\n", ok, f);
        QVERIFY(ok); QCOMPARE(f, 0.5);
    }
    void tiempo() {
        QCOMPARE(Weather::cityFromZone("Europe/Madrid"), QString("Madrid"));
        QCOMPARE(Weather::cityFromZone("America/New_York"), QString("Nueva York"));
        QCOMPARE(Weather::iconFor(0, false), QString("weather-clear-night-fill-symbolic"));
        QCOMPARE(Weather::iconFor(3, true, 50), QString("weather-windy-symbolic"));
        QCOMPARE(Weather::iconFor(61, true, 50), QString("weather-showers-symbolic"));   // la lluvia manda sobre el viento
        QTemporaryDir d;
        Weather w(nullptr, d.filePath("tiempo.json"));
        QVERIFY(!w.parse("{}"));
        QVERIFY(!w.parse("{\"error\":true,\"reason\":\"limit\"}"));
        QStringList t, te, co, da, wi;
        for (int i = 0; i < 48; ++i) { t << QString::number(1798000000 / 3600 * 3600 + i * 3600); te << QString::number(10 + i * 0.5); co << "3"; da << "1"; wi << "5"; }
        const QString j = QString("{\"utc_offset_seconds\":3600,\"current\":{\"temperature_2m\":10.6,\"weather_code\":3,\"is_day\":0,\"wind_speed_10m\":4},"
            "\"hourly\":{\"time\":[%1],\"temperature_2m\":[%2],\"weather_code\":[%3],\"is_day\":[%4],\"wind_speed_10m\":[%5]},"
            "\"daily\":{\"temperature_2m_max\":[14.4],\"temperature_2m_min\":[6.5]}}").arg(t.join(','), te.join(','), co.join(','), da.join(','), wi.join(','));
        const qint64 base = 1798000000 / 3600 * 3600;
        QVERIFY(w.parse(j.toUtf8(), QDateTime::fromSecsSinceEpoch(base + 5 * 3600 + 60)));
        QCOMPARE(w.now().value("temp").toInt(), 11);
        QCOMPARE(w.now().value("max").toInt(), 14);
        QCOMPARE(w.now().value("text").toString(), QString("Nublado"));
        QCOMPARE(w.hours().size(), 6);
        QCOMPARE(w.hours().first().toMap().value("temp").toInt(), 13);   // la primera hora en punto que viene
        QCOMPARE(w.hours().first().toMap().value("time").toString(), QDateTime::fromSecsSinceEpoch(base + 7 * 3600, Qt::UTC).toString("yyyy-MM-ddTHH:mm:ss"));
    }
    void indiceDeAplicaciones() {
        AppIndex::Entry e;
        QVERIFY(AppIndex::parseDesktop("[Desktop Entry]\nType=Application\nName=Terminal\nName[es]=Terminal de BC\nExec=foot %U\nIcon=foot\n", "es_ES", e));
        QCOMPARE(e.name, QString("Terminal de BC"));
        QVERIFY(!AppIndex::parseDesktop("[Desktop Entry]\nType=Application\nName=X\nExec=x\nNoDisplay=true\n", "es_ES", e));
        QVERIFY(!AppIndex::parseDesktop("[Desktop Entry]\nType=Link\nName=X\nExec=x\n", "es_ES", e));
        QCOMPARE(AppIndex::commandFor("foot --title \"A B\" %U", false), QStringList({"foot", "--title", "A B"}));
        QCOMPARE(AppIndex::commandFor("htop", true), QStringList({"bc-terminal", "-e", "htop"}));
        // «TryExec»: sin su programa no se ofrece; al instalarlo sale solo y al quitarlo se va (opencode)
        { QTemporaryDir d; QDir(d.path()).mkpath("a"); QDir(d.path()).mkpath("bin"); const QString exe = d.filePath("bin/prog");
          QFile k(d.filePath("a/prog.desktop")); QVERIFY(k.open(QIODevice::WriteOnly)); k.write("[Desktop Entry]\nType=Application\nName=Prog\nExec=prog\nTryExec=" + exe.toUtf8() + "\n"); k.close();
          AppIndex ix({d.filePath("a")}); QCOMPARE(ix.count(), 0);
          QFile p(exe); QVERIFY(p.open(QIODevice::WriteOnly)); p.write("#!/bin/sh\n"); p.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); p.close();
          QTRY_COMPARE_WITH_TIMEOUT(ix.count(), 1, 8000); QVERIFY(QFile::remove(exe)); QTRY_COMPARE_WITH_TIMEOUT(ix.count(), 0, 8000); }
        QTemporaryDir t;
        QDir(t.path()).mkpath("apps");
        QFile f(t.filePath("apps/navegador.desktop"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("[Desktop Entry]\nType=Application\nName=Navegador web\nExec=true\nComment=Internet\n");
        f.close();
        AppIndex idx({t.filePath("apps")}, "es_ES");
        // Una app instalada con la sesión abierta sale sola, con su nombre y su icono (el Dock enseñaba el icono genérico)
        QSignalSpy cambio(&idx, &AppIndex::changed); QVERIFY(idx.infoFor("ai.storyteller.wordcraft").isEmpty());
        { QFile f(t.filePath("apps/ai.storyteller.wordcraft.desktop")); QVERIFY(f.open(QIODevice::WriteOnly));
          f.write("[Desktop Entry]\nType=Application\nName=WordCraft\nExec=wordcraft %F\nIcon=ai.storyteller.wordcraft\nStartupWMClass=ai.storyteller.wordcraft\n"); }
        QTRY_COMPARE_WITH_TIMEOUT(cambio.count(), 1, 3000); QCOMPARE(idx.infoFor("ai.storyteller.wordcraft").value("name").toString(), QString("WordCraft"));
        QFile::remove(t.filePath("apps/ai.storyteller.wordcraft.desktop")); QTRY_COMPARE_WITH_TIMEOUT(cambio.count(), 2, 3000); QVERIFY(idx.infoFor("ai.storyteller.wordcraft").isEmpty());
        QCOMPARE(idx.count(), 1);
        // Lo que ofrece su .desktop sale en el menú Archivo, y la clase decide los demás menús
        { AppIndex::Entry e; QVERIFY(AppIndex::parseDesktop("[Desktop Entry]\nType=Application\nName=Web\nExec=web %u\nCategories=Network;WebBrowser;\nActions=privada;rota;\n"
                                                             "[Desktop Action privada]\nName=New Private Window\nName[es]=Ventana privada nueva\nExec=web --private %u\n[Desktop Action rota]\nName=Rota\n", "es_ES", e));
          QCOMPARE(e.actions, (QStringList{"privada", "Ventana privada nueva", "web --private %u"})); QCOMPARE(e.kind, QString("web")); QCOMPARE(e.name, QString("Web")); QCOMPARE(e.exec, QString("web %u")); }
        { const QVariantMap m = AppIndex::parseAbout("Name            : firefox\nVersion         : 1:146.0.1-2\nDescription     : Fast browser\nLicenses        : MPL-2.0\n"); QCOMPARE(m.value("version").toString(), QString("146.0.1"));
          QCOMPARE(m.value("license").toString(), QString("MPL-2.0")); QCOMPARE(AppIndex::parseAbout("Version: 3.4\n").value("version").toString(), QString("3.4")); }
        QCOMPARE(idx.search("nave").size(), 1);
        QCOMPARE(idx.search("inter").size(), 1);   // por comentario
        QCOMPARE(idx.search("zzz").size(), 0);
        QVERIFY(idx.launch("navegador.desktop"));
        // Ventana → app: StartupWMClass (Electron), nombre sin «.desktop» e ID aproximado («claude» ↔ «claude-desktop»)
        QFile c(t.filePath("apps/claude-desktop.desktop"));
        QVERIFY(c.open(QIODevice::WriteOnly));
        c.write("[Desktop Entry]\nType=Application\nName=Claude\nExec=/usr/bin/claude-desktop %u\nStartupWMClass=Claude\n");
        c.close();
        QFile v(t.filePath("apps/visual-studio-code.desktop"));
        QVERIFY(v.open(QIODevice::WriteOnly));
        v.write("[Desktop Entry]\nType=Application\nName=Visual Studio Code\nExec=code %F\n");
        v.close();
        idx.reload();
        QCOMPARE(idx.infoFor("Claude").value("name").toString(), QString("Claude"));
        QCOMPARE(idx.infoFor("claude-desktop").value("id").toString(), QString("claude-desktop.desktop"));
        QCOMPARE(idx.infoFor("code").value("name").toString(), QString("Visual Studio Code"));
        QCOMPARE(idx.infoFor("navegador").value("id").toString(), QString("navegador.desktop"));
        QVERIFY(idx.infoFor("no-existe").isEmpty());
        // La Terminal es la Terminal, aunque haya apps que se abran dentro de ella y vayan antes por orden alfabético
        { QTemporaryDir d; auto pon = [&](const char *n, const QByteArray &t) { QFile f(d.filePath(n)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write("[Desktop Entry]\nType=Application\n" + t); };
          pon("bc-opencode.desktop", "Name=opencode\nExec=bc-terminal -e opencode\n"); pon("bc-terminal.desktop", "Name=Terminal\nExec=bc-terminal\n");
          AppIndex ix({d.path()}); for (const char *id : {"bc-terminal", "foot", "com.mitchellh.ghostty"}) QCOMPARE(ix.infoFor(id).value("name").toString(), QString("Terminal"));
          QCOMPARE(ix.infoFor("opencode").value("id").toString(), QString("bc-opencode.desktop")); }
        // Categorías de la App Store y sugerencias por uso
        QCOMPARE(AppIndex::categoryFor("Development;IDE;"), QString("desarrollo"));
        QCOMPARE(AppIndex::categoryFor("Network;InstantMessaging;"), QString("social"));
        QCOMPARE(AppIndex::categoryFor("AudioVideo;Player;"), QString("entretenimiento"));
        QCOMPARE(AppIndex::categoryFor("Office;WordProcessor;"), QString("productividad"));
        QCOMPARE(AppIndex::categoryFor("Game;"), QString("juegos"));
        QCOMPARE(AppIndex::categoryFor("System;Settings;"), QString("utilidades"));
        const QByteArray oldData = qgetenv("XDG_DATA_HOME");
        qputenv("XDG_DATA_HOME", t.filePath("datos").toUtf8());
        QCOMPARE(idx.suggestions().size(), 0);
        idx.noteUse("visual-studio-code.desktop");
        idx.noteUse("no-existe.desktop");
        QCOMPARE(idx.suggestions().size(), 1);
        QCOMPARE(idx.suggestions().first().toMap().value("id").toString(), QString("visual-studio-code.desktop"));
        idx.noteUse("navegador.desktop");
        QCOMPARE(idx.suggestions(1).size(), 1);
        if (oldData.isNull()) qunsetenv("XDG_DATA_HOME"); else qputenv("XDG_DATA_HOME", oldData);
    }
    void tiendaPacman() {
        const auto r = PackageStore::parseSearch("extra/firefox 160.0-1 [installed]\n    Standalone web browser from mozilla.org\n"
                                                 "core/linux 6.8 (base) [installed: 6.7]\n    The Linux kernel\nextra/mpv 1:0.41-1\n    Video player\n");
        QCOMPARE(r.size(), 3);
        QCOMPARE(r[0].name, QString("firefox")); QCOMPARE(r[0].repo, QString("extra")); QVERIFY(r[0].installed);
        QCOMPARE(r[0].desc, QString("Standalone web browser from mozilla.org"));
        QVERIFY(r[1].installed); QVERIFY(!r[2].installed);
        QCOMPARE(PackageStore::parseInstalled("bash 5.3\nnano 8.0\n").size(), 2);
        const QVariantMap m = PackageStore::parseInfo("Repository      : extra\nName            : mpv\nVersion         : 1:0.41-1\nDescription     : Video player\nInstalled Size  : 5.00 MiB\n");
        QCOMPARE(m.value("name").toString(), QString("mpv"));
        QCOMPARE(m.value("size").toString(), QString("5.00 MiB"));
        QCOMPARE(PackageStore::sudoArgs({"-S", "x"}), QStringList({"-S", "-p", "", "--", "pacman", "-S", "x"}));
    }
    void installer() {
        // lsblk: solo discos de escritura; marca el disco montado (arranque) y los pequeños
        const QByteArray js = R"({"blockdevices":[
          {"name":"sda","path":"/dev/sda","size":64424509440,"model":"VBOX HARDDISK","type":"disk","rm":false,"ro":false,"tran":"sata","mountpoints":[null]},
          {"name":"sdb","path":"/dev/sdb","size":8000000000,"model":"USB","type":"disk","rm":true,"ro":false,"tran":"usb","mountpoints":[null],
           "children":[{"name":"sdb1","path":"/dev/sdb1","type":"part","mountpoints":["/run/archiso/bootmnt"]}]},
          {"name":"sr0","path":"/dev/sr0","size":1000,"model":"CD","type":"rom","rm":true,"ro":true,"mountpoints":[null]},
          {"name":"loop0","path":"/dev/loop0","size":1000,"type":"loop","rm":false,"ro":false,"mountpoints":["/x"]}]})";
        const QVariantList d = Installer::parseLsblk(js);
        QCOMPARE(d.size(), 2);
        QCOMPARE(d[0].toMap().value("path").toString(), QString("/dev/sda"));
        QVERIFY(!d[0].toMap().value("inUse").toBool());
        QVERIFY(!d[0].toMap().value("tooSmall").toBool());
        QVERIFY(d[1].toMap().value("inUse").toBool());
        QVERIFY(d[1].toMap().value("tooSmall").toBool());
        // Contenido de los discos: Windows en MBR (partición activa) y en GPT (EFI), disco de datos NTFS y disco vacío
        const QByteArray js2 = R"({"blockdevices":[
          {"name":"sda","path":"/dev/sda","size":500107862016,"model":"HDD","type":"disk","rm":false,"ro":false,"pttype":"dos","mountpoints":[null],"children":[
            {"name":"sda1","type":"part","fstype":"ntfs","parttype":"0x7","partflags":"0x80","mountpoints":[null]},
            {"name":"sda2","type":"part","fstype":"ntfs","parttype":"0x7","partflags":null,"mountpoints":[null]}]},
          {"name":"sdb","path":"/dev/sdb","size":240057409536,"model":"SSD","type":"disk","rm":false,"ro":false,"pttype":null,"fstype":null,"mountpoints":[null]},
          {"name":"nvme0n1","path":"/dev/nvme0n1","size":500107862016,"model":"NVME","type":"disk","rm":false,"ro":false,"pttype":"gpt","mountpoints":[null],"children":[
            {"name":"nvme0n1p1","type":"part","fstype":"vfat","parttype":"c12a7328-f81f-11d2-ba4b-00a0c93ec93b","mountpoints":[null]},
            {"name":"nvme0n1p3","type":"part","fstype":"BitLocker","parttype":"ebd0a0a2-b9e5-4433-87c0-68b6b72699c7","mountpoints":[null]}]},
          {"name":"sdc","path":"/dev/sdc","size":500107862016,"model":"DATOS","type":"disk","rm":false,"ro":false,"pttype":"dos","mountpoints":[null],"children":[
            {"name":"sdc1","type":"part","fstype":"ntfs","parttype":"0x7","partflags":null,"mountpoints":[null]}]}]})";
        const QVariantList w = Installer::parseLsblk(js2);
        QCOMPARE(w.size(), 4);
        QVERIFY(w[0].toMap().value("windows").toBool()); QCOMPARE(w[0].toMap().value("windowsMode").toString(), QString("BIOS"));
        QVERIFY(!w[1].toMap().value("windows").toBool()); QVERIFY(!w[1].toMap().value("hasData").toBool());
        QVERIFY(w[2].toMap().value("windows").toBool()); QCOMPARE(w[2].toMap().value("windowsMode").toString(), QString("UEFI"));
        QVERIFY(w[2].toMap().value("bitlocker").toBool());
        QVERIFY(!w[3].toMap().value("windows").toBool()); QVERIFY(w[3].toMap().value("hasData").toBool());
        // El USB de la ISO, expulsado del escritorio: sigue sin poder elegirse
        const QVariantList u = Installer::parseLsblk(R"({"blockdevices":[{"name":"sdc","path":"/dev/sdc","size":31457280000,"type":"disk","rm":true,"ro":false,"fstype":"iso9660","label":"BCOS_LIVE","mountpoints":[null]}]})");
        QCOMPARE(u.size(), 1); QVERIFY(u[0].toMap().value("inUse").toBool());
        // Validación: nada que pueda colarse como opción o ruta
        QVariantMap ok{{"disk", "/dev/sda"}, {"user", "ana"}, {"password", "secreto"}, {"hostname", "bcos"}, {"keymap", "es"}, {"timezone", "Europe/Madrid"}};
        QVERIFY(Installer::validate(ok).isEmpty());
        auto bad = [&](const char *k, const QVariant &v) { QVariantMap m = ok; m[k] = v; return !Installer::validate(m).isEmpty(); };
        QVERIFY(bad("disk", "/dev/sda; rm -rf /"));
        QVERIFY(bad("disk", "--auto"));
        QVERIFY(bad("user", "root"));
        QVERIFY(bad("user", "-x"));
        QVERIFY(bad("password", "abc"));
        QVERIFY(bad("password", "a\nb\nc\nd"));
        QVERIFY(bad("hostname", "-bc"));
        QVERIFY(bad("timezone", "../../etc/passwd"));
        { QVariantMap m = ok; m["timezone"] = "America/Argentina/Buenos_Aires"; QVERIFY(Installer::validate(m).isEmpty()); }
        // Progreso: pasos «[NN%]» y copia «@copia NN» dentro de su 30 %
        Installer in(nullptr, "/bin/true");
        in.feedLine("[8%] Particionando el disco (GPT)...");
        QCOMPARE(in.progress(), 8);
        in.feedLine("[50%] Copiando el sistema (puede tardar unos minutos)...");
        QCOMPARE(in.progress(), 20);
        in.feedLine("@copia 50");
        QCOMPARE(in.progress(), 35);
        in.feedLine("@windows Windows 10"); QCOMPARE(in.windowsFound(), QString("Windows 10"));
        in.feedLine("NOTA: Windows 10 encontrado"); QCOMPARE(in.notes(), QStringList{"Windows 10 encontrado"});
        in.feedLine("ERROR: disco ocupado");
        QCOMPARE(in.error(), QString("disco ocupado"));
        // De extremo a extremo con un bc-install simulado: progreso leído y fichero de contraseña borrado al acabar
        QTemporaryDir tmp; QVERIFY(tmp.isValid());
        const QString fake = tmp.filePath("fake-install");
        { QFile f(fake); QVERIFY(f.open(QIODevice::WriteOnly));
          f.write("#!/bin/sh\nwhile [ $# -gt 0 ]; do [ \"$1\" = --password-file ] && pw=\"$2\"; shift; done\ntest -f \"$pw\" || exit 9\n"
                  "echo '[8%] Particionando' >&2; echo '[50%] Copiando el sistema' >&2; echo '@copia 100' >&2; echo '[100%] Fin' >&2; exit 0\n"); }
        QFile::setPermissions(fake, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        qputenv("BC_INSTALL_TEST", "1"); qputenv("BC_INSTALL_RUNNER", "-"); qputenv("XDG_RUNTIME_DIR", tmp.path().toUtf8());
        Installer e2e(nullptr, fake);
        QSignalSpy spy(&e2e, &Installer::stateChanged);
        QCOMPARE(e2e.start(ok), QString());
        QTRY_VERIFY_WITH_TIMEOUT(e2e.finished() || !e2e.error().isEmpty(), 5000);
        QVERIFY2(e2e.finished(), qPrintable(e2e.error()));
        QCOMPARE(e2e.progress(), 100);
        QCOMPARE(QDir(tmp.path()).entryList({"bc-install-*"}, QDir::Files).size(), 0);
        qunsetenv("BC_INSTALL_TEST"); qunsetenv("BC_INSTALL_RUNNER");
    }
    void hyprland() {
        const QByteArray j = R"([{"address":"0x5a1b2c3d","mapped":true,"at":[100,80],"size":[800,600],"workspace":{"id":1,"name":"1"},
          "floating":true,"fullscreen":0,"class":"Alacritty","title":"bc@bcos","pid":42,"focusHistoryID":0,"monitor":0},
          {"address":"0x5a1b2c4e","mapped":true,"at":[0,0],"size":[10,10],"workspace":{"id":-99,"name":"special:minimized"},
          "floating":true,"fullscreen":false,"class":"firefox","title":"Web","pid":43,"focusHistoryID":1,"monitor":0}])";
        QHash<int, QString> addr;
        const QVariantList w = SwayControl::parseHyprClients(j, &addr);
        QCOMPARE(w.size(), 2);
        const int id = w[0].toMap().value("id").toInt();
        QCOMPARE(addr.value(id), QString("0x5a1b2c3d"));
        QVERIFY(w[0].toMap().value("focused").toBool());
        QVERIFY(w[1].toMap().value("minimized").toBool());
        const QString t = QString::number(id);
        QCOMPARE(SwayControl::translateToHyprland("[con_id=" + t + "] focus", addr, "1"),
                 (QStringList{"hl.dispatch(hl.dsp.focus({ window = [==[address:0x5a1b2c3d]==] }))",
                              "hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", window = [==[address:0x5a1b2c3d]==] }))"}));
        QCOMPARE(SwayControl::translateToHyprland("[con_id=" + t + "] move scratchpad", addr, "1"),
                 QStringList{"hl.dispatch(hl.dsp.window.move({ workspace = \"special:minimized\", window = [==[address:0x5a1b2c3d]==] }))"});
        QCOMPARE(SwayControl::translateToHyprland("[con_id=" + t + "] floating enable, resize set 400 300, move absolute position 8 40", addr, "1").size(), 3);
        QCOMPARE(SwayControl::translateToHyprland("workspace \"3\"", addr, "1"), QStringList{"hl.dispatch(hl.dsp.focus({ workspace = 3 }))"});
        QCOMPARE(SwayControl::translateToHyprland("exec bc-shell --app files", addr, "1"),
                 QStringList{"hl.dispatch(hl.dsp.exec_cmd([==[bc-shell --app files]==]))"});
        QCOMPARE(SwayControl::translateToHyprland("kill", addr, "1"), QStringList{"hl.dispatch(hl.dsp.window.close())"});
        // Menú del Dock: «exec swaymsg '[con_id=N]' focus» se traduce a la orden de dentro (antes se descartaba)
        QCOMPARE(SwayControl::translateToHyprland("exec swaymsg '[con_id=" + t + "]' focus", addr, "1"),
                 SwayControl::translateToHyprland("[con_id=" + t + "] focus", addr, "1"));
        QCOMPARE(SwayControl::translateToHyprland("exec swaymsg '[app_id=\"foot\"]' kill", addr, "1").size(), 1);
        QVERIFY(!SwayControl::translateToHyprland("exec swaymsg workspace next", addr, "1").isEmpty());
        // Todas las órdenes de los menús tienen traducción en Hyprland
        for (const char *c : {"floating toggle", "fullscreen toggle", "kill", "move scratchpad", "exec xdg-open https://example.org"})
            QVERIFY2(!SwayControl::translateToHyprland(QString::fromLatin1(c), addr, "1").isEmpty(), c);
    }
    void datosDeLaFoto() {
        // Cabecera JPEG con EXIF (Apple iPhone 15 Pro, 1/120 s, ƒ/1,78, ISO 50, 6,78 mm)
        const QByteArray j = QByteArray::fromBase64("/9j/4QEQRXhpZgAATU0AKgAAAAgABAEPAAIAAAAGAAAAPgEQAAIAAAAOAAAARAEyAAIAAAAUAAAAUodpAAQAAAABAAAAZgAAAABBcHBsZQBpUGhvbmUgMTUgUHJvADIwMjY6MTE6MzAgMTg6NDI6MTAAAAaCmgAFAAAAAQAAALSCnQAFAAAAAQAAALyIJwADAAAAAQAyAACQAwACAAAAFAAAAMSSCgAFAAAAAQAAANikNAACAAAAKAAAAOAAAAAAAAAAAQAAAHgAAABZAAAAMjIwMjY6MTE6MzAgMTg6NDI6MTAAAAABUwAAADJpUGhvbmUgMTUgUHJvIGJhY2sgY2FtZXJhIDYuODZtbSBmLzEuNzgA");
        const QVariantMap m = FileBrowser::parseExif(j);
        QCOMPARE(m.value("camera").toString(), QString("Apple iPhone 15 Pro"));
        QVERIFY(m.value("exposure").toString().contains("1/120 s"));
        QVERIFY(m.value("exposure").toString().contains("ISO 50"));
        QVERIFY(m.value("lens").toString().startsWith("iPhone 15 Pro back camera"));
        QVERIFY(m.value("taken").toString().contains("2026"));
        QVERIFY(FileBrowser::parseExif("no es un jpeg").isEmpty());
    }
    void mosaicoAlArrastrar() {
        const QRect mon(0, 0, 1440, 900), area(0, 28, 1440, 782);
        // Ventana ajena que no cabe (1440 × 920 en una pantalla de 1280 × 800): entre la barra y el Dock, centrada
        const QRect util(0, 30, 1280, 690);
        QCOMPARE(SwayControl::fitRect({-80, -60, 1440, 920}, util, 12), QRect(12, 42, 1256, 666));
        QCOMPARE(SwayControl::fitRect({0, 0, 1280, 800}, util, 12), QRect(12, 42, 1256, 666));
        QCOMPARE(SwayControl::fitRect({300, 10, 600, 400}, util, 12), QRect(300, 30, 600, 400));       // cabe: solo baja de la barra
        QVERIFY(SwayControl::fitRect({150, 89, 980, 560}, util, 12).isEmpty());                       // ya está bien
        // Menú del botón verde, también en una segunda pantalla: siempre dentro del sitio que dejan la barra y el Dock
        const QRectF dos(1440, 28, 1000, 700);
        QCOMPARE(SwayControl::tileRect("fill", dos, 8), QRect(1448, 36, 984, 684));
        QCOMPARE(SwayControl::tileRect("left", dos, 8), QRect(1448, 36, 488, 684));
        QCOMPARE(SwayControl::tileRect("right", dos, 8), QRect(1944, 36, 488, 684));
        for (const char *h : {"left", "right", "top", "bottom", "fill", "center", "leftq", "rightq"}) QVERIFY2(dos.toRect().contains(SwayControl::tileRect(h, dos, 8)), h);
        QVERIFY(SwayControl::snapZone({700, 400}, mon, area).isEmpty());                              // lejos de los bordes
        QCOMPARE(SwayControl::snapZone({0, 400}, mon, area), QRect(8, 36, 708, 766));                  // mitad izquierda
        QCOMPARE(SwayControl::snapZone({1439, 400}, mon, area), QRect(724, 36, 708, 766));             // mitad derecha
        QCOMPARE(SwayControl::snapZone({0, 60}, mon, area), QRect(8, 36, 708, 379));                   // cuarto de arriba
        QCOMPARE(SwayControl::snapZone({1439, 880}, mon, area), QRect(724, 423, 708, 379));            // cuarto de abajo
        QCOMPARE(SwayControl::snapZone({700, 0}, mon, area), QRect(8, 36, 1424, 766));                 // arriba: llenar
    }
    // Menús de las apps que no son de BC en la barra de arriba
    void menusDeApps() {
        QCOMPARE(GlobalMenu::label("_Abrir..."), QString::fromUtf8("Abrir…")); QCOMPARE(GlobalMenu::label("G__TK _x"), QString("G_TK x"));
        QCOMPARE(GlobalMenu::shortcut(QVariantList{QVariant(QStringList{"Control", "Shift", "s"})}), QString::fromUtf8("Ctrl+Mayús+S"));
        QCOMPARE(GlobalMenu::shortcut(QVariantList{QVariant(QStringList{"Control", "plus"})}), QString("Ctrl++")); QVERIFY(GlobalMenu::shortcut({}).isEmpty());
        QCOMPARE(GlobalMenu::gtkShortcut("<Primary><Shift>s"), QString::fromUtf8("Ctrl+Mayús+S")); QCOMPARE(GlobalMenu::gtkShortcut("<Shift><Control>Delete"), QString::fromUtf8("Ctrl+Mayús+Supr")); QCOMPARE(GlobalMenu::gtkShortcut("F11"), QString("F11"));
        { const QVariantList m = GlobalMenu::withKeys({QVariantMap{{"title", "Archivo"}, {"items", QVariantList{QVariantMap{{"label", "Nuevo"}}, QVariantMap{{"label", "Abrir"}, {"key", "F3"}}}}}}, {{"Archivo\tNuevo", "Ctrl+N"}, {"Archivo\tAbrir", "Ctrl+O"}});
          const QVariantList i = m[0].toMap().value("items").toList(); QCOMPARE(i[0].toMap().value("key").toString(), QString("Ctrl+N")); QCOMPARE(i[1].toMap().value("key").toString(), QString("F3")); }
        const auto n = [](int id, QVariantMap p, QList<DBusMenuNode> k = {}) { DBusMenuNode x; x.id = id; x.props = p; x.kids = k; return x; };
        const DBusMenuNode raiz = n(0, {}, {
            n(1, {{"label", "_Archivo"}, {"children-display", "submenu"}}, {
                n(2, {{"type", "separator"}}), n(3, {{"label", "_Nuevo"}}), n(4, {{"type", "separator"}}), n(5, {{"label", "Oculta"}, {"visible", false}}), n(6, {{"type", "separator"}}),
                n(7, {{"label", "_Guardar"}, {"enabled", false}}), n(8, {{"label", "Recientes"}, {"children-display", "submenu"}}, {n(9, {{"label", "uno.txt"}})}), n(10, {{"type", "separator"}}) }),
            n(20, {{"label", "_Ver"}, {"children-display", "submenu"}}, {n(21, {{"label", "Barra"}, {"toggle-type", "checkmark"}, {"toggle-state", 1}})}), n(30, {{"label", "Nada"}, {"visible", false}}), n(40, {{"label", "_Archivo"}, {"children-display", "submenu"}}, {n(41, {{"label", "_Nuevo"}})}) });
        const QVariantList m = GlobalMenu::toMenus(raiz);
        QCOMPARE(m.size(), 2);     // la barra repetida de Mousepad sale una vez
        QCOMPARE(m[0].toMap().value("title").toString(), QString("Archivo")); QCOMPARE(m[0].toMap().value("top").toInt(), 1);
        const QVariantList a = m[0].toMap().value("items").toList();
        QCOMPARE(a.size(), 4);                                           // ni rayas dobles ni al principio o al final, ni órdenes ocultas
        QCOMPARE(a[0].toMap().value("cmd").toString(), QString("gm:3")); QVERIFY(a[1].toMap().value("sep").toBool()); QVERIFY(a[2].toMap().value("disabled").toBool());
        QCOMPARE(a[3].toMap().value("items").toList().size(), 1); QVERIFY(!a[3].toMap().contains("cmd"));
        QVERIFY(m[1].toMap().value("items").toList()[0].toMap().value("checked").toBool());

        // De verdad, por D-Bus: una app Qt que se apunta en el registrador y otra a la que el compositor le sabe la dirección
        QDBusConnection app = QDBusConnection::connectToBus(QDBusConnection::SessionBus, "app-de-prueba");
        if (!app.isConnected()) QSKIP("sin bus de sesión");
        qDBusRegisterMetaType<NodoMenu>(); qDBusRegisterMetaType<QList<QStringList>>();
        MenuDePrueba menu; QVERIFY(app.registerObject("/MenuBar/1", &menu, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        GlobalMenu g; g.setWanted(true);
        QSignalSpy llegan(&g, &GlobalMenu::found);
        const int pid = int(QCoreApplication::applicationPid());
        g.follow({{"id", 1}, {"appId", "kate"}, {"pid", pid}, {"menuAt", ""}});
        QVERIFY(g.looking()); QVERIFY(g.menus().isEmpty());
        QDBusMessage r = QDBusMessage::createMethodCall("com.canonical.AppMenu.Registrar", "/com/canonical/AppMenu/Registrar", "com.canonical.AppMenu.Registrar", "RegisterWindow");
        r.setArguments({uint(77), QVariant::fromValue(QDBusObjectPath("/MenuBar/1"))}); app.asyncCall(r);
        QTRY_COMPARE(g.menus().size(), 1); QVERIFY(!g.looking()); QCOMPARE(llegan.last()[0].toString(), QString("kate"));
        const QVariantMap orden = g.menus()[0].toMap().value("items").toList()[0].toMap();
        QCOMPARE(orden.value("label").toString(), QString("Nuevo")); QCOMPARE(orden.value("key").toString(), QString("Ctrl+N"));
        g.activate(2); QTRY_COMPARE(menu.pulsada, 2);
        g.aboutToShow(1); QTRY_COMPARE(menu.abierto, 1); QTRY_COMPARE(g.menus()[0].toMap().value("items").toList().size(), 2);     // lo rellena al abrirse
        g.follow({{"id", 2}, {"appId", "bc-notes"}, {"pid", 1}}); QVERIFY(g.menus().isEmpty()); QVERIFY(!g.looking());              // una de BC: los suyos
        g.follow({{"id", 3}, {"appId", "otra"}, {"pid", 2}, {"menuAt", app.baseService() + " /MenuBar/1"}}); QTRY_COMPARE(g.menus().size(), 1); QCOMPARE(g.app(), QString("otra"));
        g.follow({{"id", 4}, {"appId", "muda"}, {"pid", 3}}); QVERIFY(g.looking()); QTRY_VERIFY(!g.looking()); QVERIFY(g.menus().isEmpty());
        // Una que aún se está abriendo: no hace caso a la primera, y el menú tiene que acabar saliendo
        menu.abierto = 0; menu.sorda = 2; menu.vacio = true;
        g.follow({{"id", 5}, {"appId", "firefox"}, {"pid", 4}, {"menuAt", app.baseService() + "  /MenuBar/1"}}); QTRY_VERIFY(!g.menus().isEmpty());
        QTRY_VERIFY(g.menus()[0].toMap().value("items").toList().isEmpty()); g.aboutToShow(1); QTRY_VERIFY(!g.menus()[0].toMap().value("items").toList().isEmpty()); g.closed();
        g.setWanted(false); QVERIFY(!QDBusConnection::sessionBus().interface()->isServiceRegistered("com.canonical.AppMenu.Registrar"));
        QDBusConnection::disconnectFromBus("app-de-prueba");
    }
    void arbolDeSway() {
        const QByteArray j = R"({"type":"root","nodes":[{"type":"output","nodes":[
          {"type":"workspace","name":"1","nodes":[
            {"type":"con","id":10,"pid":100,"app_id":"foot","name":"bc@bcos: ~","focused":true,"deco_rect":{"x":4,"y":8,"width":300,"height":24},"rect":{"x":10,"y":64,"width":300,"height":200},"nodes":[],"floating_nodes":[]},
            {"type":"con","id":11,"pid":101,"app_id":null,"window_properties":{"class":"Firefox"},"name":"Web","nodes":[],"floating_nodes":[]}],
           "floating_nodes":[{"type":"floating_con","id":12,"pid":102,"app_id":"bc-files","name":"Archivos","nodes":[],"floating_nodes":[]}]},
          {"type":"workspace","name":"__i3_scratch","nodes":[],"floating_nodes":[
            {"type":"floating_con","id":13,"pid":103,"app_id":"bc-store","name":"Tienda","nodes":[],"floating_nodes":[]}]}]}]})";
        // Semáforo dibujado por el sway de BC: llega como un cambio de ventana con nombre propio
        int fid = 0;
        const QByteArray zoom = R"({"change":"bc-zoom","container":{"id":42,"app_id":"foot"}})", titulo = "{\"change\":\"title\",\"container\":{\"id\":7,\"name\":\"\\\"bc-zoom\\\"\"}}";
        QCOMPARE(SwayControl::frameButton(zoom, &fid), QString("zoom")); QCOMPARE(fid, 42);
        QCOMPARE(SwayControl::frameButton(titulo, &fid), QString()); QCOMPARE(fid, 42);
        const QByteArray cerca = R"({"change":"bc-tile-near","container":{"id":43}})", fuera = R"({"change":"bc-tile-out","container":{"id":43}})";
        QCOMPARE(SwayControl::frameButton(cerca, &fid), QString("tile-near")); QCOMPARE(fid, 43);
        QCOMPARE(SwayControl::frameButton(fuera, &fid), QString("tile-out"));
        // El sitio entre la barra y el Dock (el escritorio de sway ya viene sin ellos): el que ocupa el botón verde
        const QByteArray sitio = R"({"type":"root","nodes":[{"type":"output","nodes":[{"type":"workspace","name":"1","rect":{"x":0,"y":22,"width":1280,"height":695},"nodes":[],
          "floating_nodes":[{"type":"floating_con","id":3,"pid":77,"app_id":"bc-files","rect":{"x":0,"y":22,"width":1280,"height":695},"nodes":[],"floating_nodes":[]}]}]}]})";
        const QVariantMap ampliada = SwayControl::parseTree(sitio).value(0).toMap();
        QCOMPARE(ampliada.value("area").toRect(), QRect(0, 22, 1280, 695));
        QCOMPARE(SwayControl().frameOf(ampliada, 1920), QRectF(0, 22, 1280, 695));       // ampliada: sin margen de sombra
        QVariantMap rellena = ampliada;       // «Rellenar»: con su sombra es más ancha que la pantalla, pero no está ampliada
        rellena["decoX"] = -24; rellena["decoY"] = -2; rellena["rectW"] = 1328; rellena["rectH"] = 743;
        QCOMPARE(SwayControl().frameOf(rellena, 1280), QRectF(8, 30, 1264, 679));
        QRect win, util;
        QVERIFY(findWindow(QJsonDocument::fromJson(sitio).object(), 77, &win, &util)); QCOMPARE(util, QRect(0, 22, 1280, 695));
        QRect mon;
        const QByteArray hypr = R"({"x":1920,"y":0,"width":3840,"height":2160,"scale":2,"transform":0,"reserved":[0,30,0,86]})";
        QCOMPARE(monitorArea(QJsonDocument::fromJson(hypr).object(), &mon), QRect(1920, 30, 1920, 964)); QCOMPARE(mon, QRect(1920, 0, 1920, 1080));
        // Dónde publica sus menús una ventana ajena
        const QByteArray con = R"({"type":"root","nodes":[{"type":"con","id":5,"pid":9,"app_id":"org.xfce.mousepad","bc_menu":[":1.7","/org/appmenu/gtk/window/0"],"nodes":[],"floating_nodes":[]}]})";
        QCOMPARE(SwayControl::parseTree(con).value(0).toMap().value("menuAt").toString(), QString(":1.7 /org/appmenu/gtk/window/0"));
        const QVariantList w = SwayControl::parseTree(j);
        QCOMPARE(w.size(), 4);
        QCOMPARE(w[0].toMap().value("appId").toString(), QString("foot"));
        QVERIFY(w[0].toMap().value("focused").toBool());
        QCOMPARE(w[0].toMap().value("decoH").toInt(), 24);
        QCOMPARE(w[0].toMap().value("decoX").toInt(), 10);
        QCOMPARE(w[0].toMap().value("decoY").toInt(), 40);   // rect empieza bajo la barra de título
        QCOMPARE(w[0].toMap().value("rectH").toInt(), 224);
        QCOMPARE(w[1].toMap().value("appId").toString(), QString("Firefox"));
        QVERIFY(w[2].toMap().value("floating").toBool());
        QVERIFY(w[3].toMap().value("minimized").toBool());
        // Oculta con ⌘H (sin miniatura en el Dock) no es lo mismo que minimizada
        const auto v = [](bool away) { return QVariantList{QVariantMap{{"id", 1}, {"minimized", away}}, QVariantMap{{"id", 2}, {"minimized", true}}}; };
        const auto oculta = [](const QVariantList &l, int i) { return l[i].toMap().value("hidden").toBool(); };
        QHash<int, bool> h{{1, false}};
        QVERIFY(!oculta(SwayControl::markHidden(v(false), h), 0)); QVERIFY(h.contains(1));      // pedida: aún se ve
        QVERIFY(oculta(SwayControl::markHidden(v(true), h), 0)); QVERIFY(!oculta(SwayControl::markHidden(v(true), h), 1));
        QVERIFY(!oculta(SwayControl::markHidden(v(false), h), 0)); QVERIFY(h.isEmpty());         // ha vuelto
        QVERIFY(!oculta(SwayControl::markHidden(v(true), h), 0));                                // y si ahora se minimiza, es otra cosa
        // «Guardar como» es otro proceso, pero cuenta como la app que lo ha pedido: la que estaba delante al salir
        const QVariantList d{QVariantMap{{"id", 1}, {"appId", "gimp"}, {"pid", 10}}, QVariantMap{{"id", 2}, {"appId", "firefox"}, {"pid", 20}}, QVariantMap{{"id", 3}, {"appId", "bc-chooser"}, {"pid", 30}}};
        QHash<int, int> de;
        const auto due = [&](int front) { return SwayControl::adoptDialogs(d, de, front)[2].toMap(); };
        QCOMPARE(due(2).value("owner").toString(), QString("firefox")); QCOMPARE(due(2).value("ownerPid").toInt(), 20);
        QCOMPARE(due(1).value("owner").toString(), QString("firefox"));      // aunque luego se active otra ventana
        QVERIFY(!SwayControl::adoptDialogs(d, de, 1)[0].toMap().contains("dialog"));
        QVERIFY(SwayControl::adoptDialogs(d.mid(0, 2), de, 1).size() == 2 && de.isEmpty());      // cerrado, se olvida
        QCOMPARE(due(-1).value("owner").toString(), QString());              // no se sabe de quién es: sin nombre inventado
    }
    // Con un menú abierto la ventana de delante no se pone en gris; las demás, y en cuanto se cierra, sí
    void delanteConElMenuAbierto() {
        QTemporaryDir d; const QByteArray antes = qgetenv("XDG_RUNTIME_DIR"); qputenv("XDG_RUNTIME_DIR", d.path().toUtf8());
        QFile::setPermissions(d.path(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
        QVERIFY(!FrontHeld::mine());
        FrontHeld::set(QCoreApplication::applicationPid()); QVERIFY(FrontHeld::mine());
        FrontHeld::set(1); QVERIFY(!FrontHeld::mine());
        FrontHeld::set(0); QVERIFY(!QFile::exists(FrontHeld::path()));
        qputenv("XDG_RUNTIME_DIR", antes);
    }
    void flatpakAnalizador() {
        const auto l = PackageStore::parseFlatpak("org.mozilla.firefox\tFirefox\t128.0\tWeb browser\nSin coincidencias\norg.gimp.GIMP\tGIMP\t3.0\tImage editor\n", false);
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].id, QString("org.mozilla.firefox"));
        QCOMPARE(l[1].name, QString("GIMP"));
        QCOMPARE(l[0].repo, QString("flathub"));
    }
    void datosDelSistema() {
        QCOMPARE(SysMonitor::cpuNameFromInfo("processor\t: 0\nCPU implementer\t: 0x61\nCPU part\t: 0x022\n"), QString("Apple Silicon (ARM64)"));
        QCOMPARE(SysMonitor::cpuNameFromInfo("model name\t: Cortex-A72\n"), QString("Cortex-A72"));
        QCOMPARE(SysMonitor::cpuNameFromInfo("model name\t: Intel(R) Core(TM) i5-4590 CPU @ 3.30GHz\n"), QString("Intel Core i5-4590"));
        QCOMPARE(SysMonitor::cpuNameFromInfo("model name\t: AMD Ryzen 7 5800X 8-Core Processor\n"), QString("AMD Ryzen 7 5800X"));
        QCOMPARE(SysMonitor::cpuNameFromInfo(""), QString("ARM64"));
        QCOMPARE(SysMonitor::osNameFromRelease("NAME=\"BC OS\"\nPRETTY_NAME=\"BC OS 0.4.1-beta\"\n"), QString("BC OS 0.4.1-beta"));
        QCOMPARE(SysMonitor::osNameFromRelease(""), QString("BC OS"));
    }
    void sesiones() {
        QTemporaryDir d, st;
        QVERIFY(d.isValid() && st.isValid());
        auto w = [&](const char *n, const char *body) { QFile f(d.filePath(n)); QVERIFY(f.open(QIODevice::WriteOnly)); f.write(body); };
        w("bc.desktop", "[Desktop Entry]\nName=BC OS\nExec=bc-session --greetd\nX-BC-Order=1\n");
        w("dotfiles.desktop", "[Desktop Entry]\nName=Dotfiles (bspwm)\nExec=bc-session-bspwm --greetd\nX-BC-Type=x11\nX-BC-Order=2\n");
        w("mal id.desktop", "[Desktop Entry]\nName=Mal\nExec=x\n");
        SessionList s(d.path(), st.path());
        QCOMPARE(s.sessions().size(), 2);
        QCOMPARE(s.currentId(), QString("bc"));
        QCOMPARE(s.currentCommand(), QStringList({"bc-session", "--greetd"}));
        s.setCurrent(1);
        QCOMPARE(s.currentId(), QString("dotfiles"));
        QVERIFY(s.currentEnv().contains("XDG_SESSION_TYPE=x11"));
        QVERIFY(s.remember("borja", "dotfiles"));
        QVERIFY(!s.remember("../x", "dotfiles"));
        QVERIFY(!s.remember("borja", "inexistente"));
        s.setCurrent(0);
        s.selectFor("borja");
        QCOMPARE(s.currentId(), QString("dotfiles"));
        s.rememberLast("bc");
        SessionList s2(d.path(), st.path());
        QCOMPARE(s2.currentId(), QString("bc"));
    }
    void historialPortapapeles() {
        const auto l = ClipboardHistory::parseList("12\thola mundo\n11\t[[ binary data 12 KiB png 10x10 ]]\nabc\tno numerico\n10\t   \n9\tadiós\n");
        QCOMPARE(l.size(), 2);
        QCOMPARE(l[0].toMap().value("id").toString(), QString("12"));
        QCOMPARE(l[1].toMap().value("text").toString(), QString("adiós"));
    }
    void avisoDeActualizaciones() {
        QCOMPARE(UpdateChecker::parseCount("linux 6.1-1 -> 6.2-1\nfoo 1-1 -> 1-2\n"), 2);
        QCOMPARE(UpdateChecker::parseCount(""), 0);
    }
    void iconosDeApps() {
        QTemporaryDir d;
        QVERIFY(d.isValid());
        QFile f(d.filePath("miapp.svg")); QVERIFY(f.open(QIODevice::WriteOnly)); f.write("<svg/>"); f.close();
        QCOMPARE(AppIndex::resolveIcon("miapp", {d.path()}), d.filePath("miapp.svg"));
        QCOMPARE(AppIndex::resolveIcon("../miapp", {d.path()}), QString());
        QCOMPARE(AppIndex::resolveIcon("noexiste", {d.path()}), QString());
        QCOMPARE(AppIndex::resolveIcon(d.filePath("miapp.svg")), d.filePath("miapp.svg"));
        QCOMPARE(AppIndex::resolveIcon(""), QString());
    }
    void listaDeUsuarios() {
        QTemporaryDir t;
        QFile f(t.filePath("passwd"));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write("root:x:0:0:root:/root:/bin/bash\nbc:x:1000:1000:Borja Candel,,,:/home/bc:/bin/bash\n"
                "nadie:x:65534:65534:Nobody:/:/usr/bin/nologin\nsvc:x:1001:1001::/var/svc:/usr/bin/nologin\n");
        f.close();
        const QVariantList u = UserList::parse(t.filePath("passwd"));
        QCOMPARE(u.size(), 1);
        QCOMPARE(u[0].toMap().value("name").toString(), QString("bc"));
        QCOMPARE(u[0].toMap().value("display").toString(), QString("Borja Candel"));
    }
    void protocoloGreetd() {
        const QByteArray fr = GreetdClient::frame({{"type", "cancel_session"}});
        quint32 n; memcpy(&n, fr.constData(), 4);
        QCOMPARE(int(n), fr.size() - 4);
        GreetdClient g;
        // sin GREETD_SOCK no hay conexión: error claro, no cuelgue
        qunsetenv("GREETD_SOCK");
        QSignalSpy err(&g, &GreetdClient::errorOccurred);
        g.login("bc", "x");
        QCOMPARE(err.count(), 1);
        // máquina de estados: auth_message secreto -> respuesta con la contraseña
        qputenv("GREETD_SOCK", "/tmp/no-existe-greetd.sock");
    }
    void energia() {
        qputenv("BC_POWER_DRYRUN", "1");
        PowerControl p;
        QSignalSpy sp(&p, &PowerControl::executed);
        p.poweroff();
        QCOMPARE(sp.count(), 1);
        QCOMPARE(sp.at(0).at(0).toString(), QString("poweroff"));
        QCOMPARE(PowerControl::commandFor("reboot"), QStringList({"systemctl", "reboot"}));
        QVERIFY(PowerControl::commandFor("nada").isEmpty());
    }
    void accionesDelPanel() {      // todo lo que acepta bc-ctl llega al panel y el panel lo atiende (la captura se perdía por el camino)
        auto leer = [](const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); };
        const QString src = QStringLiteral(BC_SRC), ctl = leer(src + "/../build/overlay/usr/bin/bc-ctl"), h = leer(src + "/src/shellcontrol.h"), panel = leer(src + "/qml/Panel.qml");
        const auto m = QRegularExpression("\\n  (spotlight\\|[a-z|-]+)\\) m=Action").match(ctl); QVERIFY(m.hasMatch());
        const QString ok = h.mid(h.indexOf("QStringList ok{"), h.indexOf("};", h.indexOf("QStringList ok{")) - h.indexOf("QStringList ok{"));
        for (const QString &a : m.captured(1).split('|')) { QVERIFY2(ok.contains('"' + a + '"'), qPrintable(a)); QVERIFY2(panel.contains("name === \"" + a + '"'), qPrintable(a)); }
        // Y las que llevan algo detrás («focus:…», «thumb:…», «green:…»)
        auto it = QRegularExpression("a=\"([a-z]+:)").globalMatch(ctl); int n = 0;
        for (; it.hasNext(); ++n) { const QString a = it.next().captured(1); QVERIFY2(h.mid(h.indexOf("void Action(")).section("public:", 0, 0).contains(a), qPrintable(a)); QVERIFY2(panel.contains('"' + a) || panel.contains("on" + a.left(1).toUpper() + a.mid(1).chopped(1) + "Requested"), qPrintable(a)); }
        QVERIFY(n >= 3);
    }
    // El color y el brillo del fondo salen de una miniatura que se hace una vez: abrir otra app ya no vuelve a leer el fondo
    void miniaturaDelFondo() {
        QTemporaryDir d; qputenv("XDG_CACHE_HOME", d.filePath("c").toUtf8());
        QImage im(1600, 900, QImage::Format_RGB32); im.fill(Qt::black);
        for (int y = 0; y < 450; ++y) for (int x = 0; x < 1600; ++x) im.setPixel(x, y, qRgb(255, 255, 255));
        const QString a = d.filePath("fondo.png"); QVERIFY(im.save(a));
        QuickTools q;
        QVERIFY(QuickTools::wallpaperTopLight(a)); QVERIFY(!QuickTools::wallpaperTopMixed(a));
        QVERIFY2(qAbs(q.wallpaperLuma(a) - 0.5) < 0.03, qPrintable(QString::number(q.wallpaperLuma(a))));
        QCOMPARE(q.glassFloor(a, 0, 1000, 1920, 60, 1920, 1080, true), 0.0);          // abajo es negro: el texto blanco se lee solo
        QVERIFY(q.glassFloor(a, 0, 0, 1920, 60, 1920, 1080, true) > 0.5);              // arriba es blanco: hace falta tinte
        const QStringList l = QDir(d.filePath("c/bc/glass")).entryList({"fondo-*.png"}); QCOMPARE(l.size(), 1);
        QCOMPARE(QImage(d.filePath("c/bc/glass/" + l[0])).size(), QSize(256, 144));
    }
    // Monitor de Actividad: cada app de BC con su nombre, también la que se abrió desde la que esperaba preparada
    void nombreDeCadaApp() {
        QCOMPARE(Processes::title("bc-files"), QString("Archivos")); QCOMPARE(Processes::title("bc-shell"), QString("Escritorio")); QCOMPARE(Processes::title("firefox"), QString("firefox"));
        const auto comm = [] { QFile f("/proc/self/comm"); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString(); };
        const QString antes = comm(); Processes::nameSelf("bc-files"); QCOMPARE(comm(), QString("bc-files")); QCOMPARE(PolkitAgent::asker("bc-files\n", "bc-shell\0--espera\0/run/x\0"), QString("bc-files")); Processes::nameSelf(antes);
        QFile m(BC_SRC "/src/main.cpp"); QVERIFY(m.open(QIODevice::ReadOnly)); const QString s = QString::fromUtf8(m.readAll()); QCOMPARE(s.count("Processes::nameSelf(\"bc-\" + appName)"), 2);
        const QString known = s.section("known{", 1).section('}', 0, 0);
        for (const QString &a : known.split(',')) { const QString n = "bc-" + a.trimmed().remove('"'); QVERIFY2(Processes::title(n) != n, qPrintable(n)); }
    }
    // Un % en el nombre no se toma por un hueco: la copia de «a%2Fb» se llamaba «a2Fb»
    void nombreRepetidoConPorcentaje() {
        QTemporaryDir d; FileBrowser b; b.open(d.path()); for (int i = 0; i < 3; ++i) QVERIFY(b.newFolder("a%2Fb"));
        QCOMPARE(QDir(d.path()).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name), (QStringList{"a%2Fb", "a%2Fb 2", "a%2Fb 3"}));
    }
    // Monitor de Actividad: cada columna ordena por lo suyo («Tiempo de CPU» y «Usuario» ordenaban por % de CPU), el
    // segundo clic le da la vuelta y los iguales no se barajan
    void ordenDelMonitor() {
        Processes p; p.refresh(); QVERIFY(p.list().size() > 2);
        for (const QString k : {"cpu", "cpuTime", "mem", "threads", "pid", "name", "user"}) {
            const QString c = k == "cpuTime" ? QString("ticks") : k; const bool text = k == "name" || k == "user", up = text || k == "pid";
            QList<int> pids[2];
            for (const bool rev : {false, true}) {
                p.setSortKey(k); p.setReverse(rev); QVariantMap prev;
                for (const QVariant &v : p.list()) {
                    const QVariantMap m = v.toMap(); pids[rev] << m["pid"].toInt();
                    if (!prev.isEmpty()) { const double d = text ? prev[c].toString().compare(m[c].toString(), Qt::CaseInsensitive) : prev[c].toDouble() - m[c].toDouble();
                                           QVERIFY2(up != rev ? d <= 0 : d >= 0, qPrintable(k + (rev ? " al revés" : ""))); }
                    prev = m;
                }
            }
            std::reverse(pids[1].begin(), pids[1].end()); if (pids[0].size() < 300) QCOMPARE(pids[0], pids[1]);
            p.setReverse(false);
        }
        const QString t = p.list().value(0).toMap()["cpuTime"].toString(); QVERIFY2(QRegularExpression("^\\d+:\\d\\d" + QRegularExpression::escape(QString(bcLocale().decimalPoint())) + "\\d\\d$").match(t).hasMatch(), qPrintable(t));
        QVERIFY(!p.list().value(0).toMap()["memText"].toString().contains("iB"));
    }
    // Una ventana nueva cabe entre la barra de menús y el Dock: se mira el monitor con el foco
    void sitioLibre() {
        const auto j = [](const char *t) { return QJsonDocument::fromJson(t).array(); };
        QCOMPARE(focusedArea(j(R"([{"focused":false,"rect":{"x":0,"y":0,"width":9,"height":9}},{"focused":true,"rect":{"x":1920,"y":28,"width":1280,"height":690}}])"), false), QRect(1920, 28, 1280, 690));
        QCOMPARE(focusedArea(j(R"([{"focused":true,"x":0,"y":0,"width":2560,"height":1600,"scale":2,"transform":0,"reserved":[0,30,0,80]}])"), true), QRect(0, 30, 1280, 690));
        QVERIFY(focusedArea({}, true).isEmpty()); QVERIFY(QuickTools().room().isEmpty());      // sin compositor no se toca nada
    }
    // La sombra de una ventana no recibe el puntero: antes se tragaba los clics en la ventana de detrás, a menos de 32 px
    void sombraDejaPulsar() {
        const QRegion r = QuickTools::hitRegion({980, 560}, 32); const QRect marco(32, 32, 916, 496);
        QVERIFY(QRegion(marco).subtracted(r).isEmpty()); QVERIFY(QuickTools::hitRegion({980, 560}, 0).isEmpty());        // sin sombra, la ventana entera
        for (const QPoint &p : {QPoint(26, 280), QPoint(953, 280), QPoint(490, 26), QPoint(490, 533), QPoint(20, 20), QPoint(959, 539), QPoint(20, 539)}) QVERIFY(r.contains(p));     // bordes y esquinas se agarran
        for (const QPoint &p : {QPoint(25, 280), QPoint(954, 280), QPoint(490, 25), QPoint(490, 534), QPoint(19, 19), QPoint(5, 5), QPoint(970, 280)}) QVERIFY(!r.contains(p));     // el resto pasa a lo de detrás
        QFile w(BC_SRC "/qml/AppWindow.qml"); QVERIFY(w.open(QIODevice::ReadOnly)); const QString q = w.readAll();
        for (const char *h : {"onShChanged: touchArea()", "Component.onCompleted: { fitDesk(); touchArea() }", "onWidthChanged: { touchArea();", "onHeightChanged: { touchArea();"}) QVERIFY2(q.contains(h), h);
    }
};

QTEST_GUILESS_MAIN(TstShell)
#include "tst_shell.moc"
