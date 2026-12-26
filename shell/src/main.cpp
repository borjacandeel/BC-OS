#include <QCommandLineParser>
#include <memory>
#include <QDebug>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlFileSelector>
#include <QQuickWindow>
#include <QPainter>
#include <QSettings>
#include <QTimer>
#include <QElapsedTimer>
#include <QDir>
#include <QFile>
#include <QLocale>
#include <QStorageInfo>
#include <QMutex>
#include "textgamma.h"
#include "proc.h"
#include "revision.h"
#include "peek.h"
#include "camera.h"
#include "htmlview.h"
#include "mail.h"
#include "mailwatch.h"
#include "contacts.h"
#include "dictation.h"
#include "usage.h"
#include "richedit.h"
#include "coverprovider.h"
#include "backup.h"
#include "passwords.h"
#include "qrcode.h"
#include "volumes.h"
#include "firewall.h"
#include "pointer.h"
#include "printers.h"
#include "vpn.h"
#include "installer.h"
#include "portal.h"
#include <QQmlExpression>
#include <QRegularExpression>
#include <QTranslator>
#include <QtQml/qqml.h>
#include "appconfig.h"
#include "pamauth.h"
#include "appindex.h"
#include "appsettings.h"
#include "notifications.h"
#include "packagestore.h"
#include "powercontrol.h"
#include "sysmonitor.h"
#include "systemstatus.h"
#include "userlist.h"
#include "swaycontrol.h"
#include "layerhelper.h"
#include "applink.h"
#include "shellcontrol.h"
#include "globalmenu.h"
#include "clipboardhistory.h"
#include "updatechecker.h"
#include "sessionlist.h"
#include "capslock.h"
#include "dragtrack.h"
#include "filebrowser.h"
#include "imagelab.h"
#include "photoedit.h"
#include "photos.h"
#include "fingerprints.h"
#include "polkitagent.h"
#include "nearbyshare.h"
#include "launcher.h"
#include "glassprovider.h"
#include "iconprovider.h"
#include "genieitem.h"
#include "minimonth.h"
#include "geniemesh.h"
#include "desktopdata.h"
#include "agenda.h"
#include "accounts.h"
#include "weather.h"
#include "nightlight.h"
#include "roundview.h"
#include "shadowframe.h"
#include "renderengine.h"
#include "burstmouse.h"
#include "pasofijo.h"
#include "espera.h"
#include "miniprovider.h"
#include "mpris.h"
#include <QStandardPaths>
#include <QThreadPool>
#include "sysbus.h"

static int g_warnings = 0;
static QtMessageHandler g_prev = nullptr;
static void countingHandler(QtMsgType t, const QMessageLogContext &c, const QString &m) {
    if (t == QtWarningMsg || t == QtCriticalMsg || t == QtFatalMsg) ++g_warnings;
    g_prev(t, c, m);
}

// Medida del arranque (BC_ARRANQUE=1): fases en ms desde main() y salida tras el primer fotograma en pantalla
static QElapsedTimer g_reloj;
static void fase(const char *n) {
    static const bool on = qEnvironmentVariableIntValue("BC_ARRANQUE") == 1;
    if (on) fprintf(stderr, "[arranque] %s %.1f\n", n, g_reloj.nsecsElapsed() / 1e6);
}

int main(int argc, char *argv[]) {
    g_reloj.start();
    // Backend del portal de archivos (activación D-Bus): sin ventanas ni QML
    for (int i = 1; i < argc; ++i) if (qstrcmp(argv[i], "--portal") == 0) { Processes::nameSelf("bc-portal"); return runPortal(argc, argv); }
    // Texto nítido con hinting nativo (como macOS en pantallas sin Retina); con GPU sigue siendo nítido
    QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
    // IconCache lee los SVG de los recursos (qrc:) con XMLHttpRequest para teñirlos.
    qputenv("QML_XHR_ALLOW_FILE_READ", "1");
    // El tema de plataforma GTK es para las apps Qt de terceros; BC Shell dibuja su propio aspecto.
    // Se quita solo para este proceso y se devuelve al entorno para que lo hereden las apps que abre.
    const QByteArray platformTheme = qgetenv("QT_QPA_PLATFORMTHEME");
    qunsetenv("QT_QPA_PLATFORMTHEME");
    // BC Adaptive Renderer: backend de Qt Quick (vulkan → opengl → software) antes de crear ventanas
    RenderEngine::configureBackend();
    QGuiApplication app(argc, argv);
    QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, [] { Proc::leaving() = true; });
    plainText();
    if (!platformTheme.isEmpty()) qputenv("QT_QPA_PLATFORMTHEME", platformTheme);
    fase("qt");
    app.setApplicationName("bc-shell");
    app.setOrganizationName("BC-OS");

    QCommandLineParser p;
    p.addHelpOption();
    QCommandLineOption oLang("lang", "Idioma (es_ES, en)", "idioma");
    QCommandLineOption oShot("screenshot", "Guardar captura PNG", "archivo");
    QCommandLineOption oCheck("check", "Verificación: sale con error si hay avisos QML y termina");
    QCommandLineOption oTitle("expect-title", "Título de notificación esperado", "texto");
    QCommandLineOption oReduced("reduced-motion", "Movimiento reducido");
    QCommandLineOption oNoSplash("no-splash", "Sin pantalla de carga");
    QCommandLineOption oFixed("fixed-time", "Hora fija ISO-8601", "iso");
    QCommandLineOption oSize("size", "Tamaño de ventana, p. ej. 1280x800", "AxA");
    QCommandLineOption oPanel("panel", "Modo panel (por defecto): barra, Dock y ventanas emergentes");
    QCommandLineOption oApp("app", "Modo aplicación: files, monitor, settings, store, calculator, notes o preview", "nombre");
    QCommandLineOption oOpen("open", "Argumento de apertura de la app (carpeta o «trash»)", "arg");
    QCommandLineOption oEspera("espera", "Proceso preparado para abrir la siguiente app al momento (lo gestiona el panel)", "socket");
    p.addOptions({oEspera, oPanel, oApp, oOpen, oLang, oShot, oCheck, oTitle, oReduced, oNoSplash, oFixed, oSize});
    // «Exec=bc-shell --app preview --open %f» sin archivo deja «--open» al final: no es un error, es que no se pide nada.
    // Vista previa, Calendario, Contactos, Correo y Contraseñas no se abrían desde Aplicaciones ni desde otros lanzadores
    QStringList args = app.arguments();
    if (args.last() == "--open") args << QString();
    p.process(args);

    QSettings st;
    QString lang = p.value(oLang);
    if (lang.isEmpty()) lang = qEnvironmentVariable("BC_LANG");
    if (lang.isEmpty()) lang = st.value("idioma", "es_ES").toString();
    const bool reduced = p.isSet(oReduced) || qEnvironmentVariable("BC_REDUCED_MOTION") == "1"
                         || st.value("movimientoReducido", false).toBool();
    QString fixed = p.isSet(oFixed) ? p.value(oFixed) : qEnvironmentVariable("BC_FIXED_TIME");
    if (p.isSet(oShot) && fixed.isEmpty()) fixed = "2026-11-13T18:11:00";

    QLocale::setDefault(lang.startsWith("en") ? QLocale(QLocale::English, QLocale::UnitedStates) : QLocale(QLocale::Spanish, QLocale::Spain));
    QTranslator tr;
    if (tr.load(QLocale(lang), "bcshell", "_", ":/i18n")) app.installTranslator(&tr);
    else qWarning() << "No se pudo cargar la traducción" << lang;

    QString appName = p.value(oApp);
    const bool espera = p.isSet(oEspera);
    const bool appMode = espera || !appName.isEmpty();
    if (appMode && !espera) {
        static const QStringList known{"files", "monitor", "settings", "store", "calculator", "notes", "preview", "reminders", "calendar", "music", "photos", "backup", "passwords", "camera", "mail", "contacts", "installer", "chooser", "clock"};
        if (!known.contains(appName)) { qCritical() << "App desconocida:" << appName; return 2; }
        app.setDesktopFileName("bc-" + appName);  // app_id en sway
        Processes::nameSelf("bc-" + appName);
        app.setApplicationName("bc-" + appName);
    }
    // Ya abierta: se trae la suya (con lo que se pida) en vez de sacar otra igual
    if (appMode && !espera && !(p.isSet(oShot) || p.isSet(oCheck)) && (QGuiApplication::platformName() != "offscreen" || qEnvironmentVariableIsSet("BC_UNICA")) && AppLink::reuse(appName, p.value(oOpen)) > 0) return 0;
    const bool splash = !appMode && !(p.isSet(oShot) || p.isSet(oCheck)) && !p.isSet(oNoSplash);
    AppConfig cfg(lang, reduced, fixed, nullptr, splash);
    cfg.setOpenArg(p.value(oOpen));
    qmlRegisterSingletonInstance("BCShell", 1, 0, "AppConfig", &cfg);

    // Objetos compartidos por ambos modos
    Launcher launcher;
    FileBrowser files;
    AppSettings appSettings;
    SysMonitor monitor;
    PackageStore store;
    SystemStatus status;
    UserList users;
    LayerHelper layer;
    SessionList sessionList;
    WindowControl windowControl;
    Batteries batteries;
    Weather weather;
    Reminders reminders;
    Agenda agenda;
    Accounts accounts;
    SoundPlayer sounds;
    Processes processes;
    NotesStore notesStore;
    MusicPlayer music;
    MprisPlayer::attach(&music);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Settings", &appSettings);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Monitor", &monitor);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Store", &store);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "SystemStatus", &status);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Users", &users);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Launcher", &launcher);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Files", &files);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Layer", &layer);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Sessions", &sessionList);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "WindowControl", &windowControl);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Batteries", &batteries);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Weather", &weather);
    qmlRegisterType<FileBrowser>("BCShell", 1, 0, "FileModel");
    qmlRegisterType<ImageLab>("BCShell", 1, 0, "ImageLab");
    qmlRegisterType<PhotoEdit>("BCShell", 1, 0, "PhotoEdit");
    qmlRegisterSingletonType<Photos>("BCShell", 1, 0, "Photos", [](QQmlEngine *, QJSEngine *) { return new Photos; });   // solo se crea si la app lo usa
    qmlRegisterSingletonType<Passwords>("BCShell", 1, 0, "Passwords", [](QQmlEngine *, QJSEngine *) { return new Passwords; });
    qmlRegisterType<QrCode>("BCShell", 1, 0, "QrCode");
    qmlRegisterSingletonType<Camera>("BCShell", 1, 0, "Camera", [](QQmlEngine *, QJSEngine *) { return new Camera; });
    qmlRegisterType<CameraView>("BCShell", 1, 0, "CameraView");
    qmlRegisterSingletonType<Mail>("BCShell", 1, 0, "Mail", [](QQmlEngine *, QJSEngine *) { return new Mail; });
    qmlRegisterSingletonType<Contacts>("BCShell", 1, 0, "Contacts", [](QQmlEngine *, QJSEngine *) { return new Contacts; });
    qmlRegisterSingletonType<Usage>("BCShell", 1, 0, "Usage", [](QQmlEngine *, QJSEngine *) { return new Usage; });
    qmlRegisterSingletonType<Dictation>("BCShell", 1, 0, "Dictation", [](QQmlEngine *, QJSEngine *) { return new Dictation; });
    qmlRegisterSingletonType<MailWatch>("BCShell", 1, 0, "MailWatch", [](QQmlEngine *, QJSEngine *) { return new MailWatch; });
    qmlRegisterType<HtmlView>("BCShell", 1, 0, "HtmlView");
    qmlRegisterType<RichEdit>("BCShell", 1, 0, "RichEdit"); qmlRegisterType<NoteTitle>("BCShell", 1, 0, "NoteTitle");
    qmlRegisterType<GenieItem>("BCShell", 1, 0, "GenieItem");
    qmlRegisterType<MiniMonthItem>("BCShell", 1, 0, "MiniMonthItem");
    qmlRegisterType<GenieMesh>("BCShell", 1, 0, "GenieMesh");   // genio en la GPU
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Reminders", &reminders);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Agenda", &agenda);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Accounts", &accounts);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Sounds", &sounds);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Processes", &processes);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Notes", &notesStore);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Music", &music);
    Installer installer;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Installer", &installer);

    // Solo del panel
    PamAuth pam;
    PolkitAgent polkit;
    std::unique_ptr<NearbyShare> nearby;
    if (!appMode) nearby = std::make_unique<NearbyShare>();
    Fingerprints fingerprints;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Fingerprints", &fingerprints);
    AppIndex apps(appMode ? QStringList{QStringLiteral("/dev/null")} : QStringList(), lang);      // las apps no leen los .desktop al abrir; solo si lo piden (Tiempo de uso)
    if (appMode) qmlRegisterSingletonType<AppIndex>("BCShell", 1, 0, "Apps", [lang](QQmlEngine *, QJSEngine *) { return new AppIndex({}, lang); });
    std::unique_ptr<SwayControl> swayPtr;
    ShellControl shell;
    FolderService folders;
    QObject::connect(&folders, &FolderService::wanted, &launcher, [&launcher](const QString &what) { launcher.launch("archivos", what); });
    GlobalMenu globalMenu;
    NotificationQueue notifications;
    NotificationServer notifServer(&notifications);
    PowerControl power;
    ClipboardHistory clipboard;
    std::unique_ptr<UpdateChecker> updates;
    WidgetHost widgetHost;
    QuickTools quickTools;
    Peek peek;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Peek", &peek);
    Volumes volumes;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Volumes", &volumes);
    Pointer pointer;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Pointer", &pointer);
    Printers printers;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Printers", &printers);
    Vpn vpn;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Vpn", &vpn);
    Backup backup(&volumes);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Backup", &backup);
    Firewall firewall;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Firewall", &firewall);
    if (!appMode) { swayPtr = std::make_unique<SwayControl>(); if (!(p.isSet(oShot) || p.isSet(oCheck))) updates = std::make_unique<UpdateChecker>(); }
    // Solo de las apps
    NotificationClient notifClient;
    AppActions actions(appName);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Quick", &quickTools);
    qmlRegisterType<CapsLock>("BCShell", 1, 0, "CapsLock");
    qmlRegisterType<RoundView>("BCShell", 1, 0, "RoundView");
    qmlRegisterType<ShadowFrame>("BCShell", 1, 0, "ShadowFrame");
    DragTracker dragTracker;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "DragTracker", &dragTracker);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Render", RenderEngine::instance());   // también en las apps (Archivos: búsqueda, abrir)
    std::unique_ptr<NightLight> night;
    if (!appMode) {
        night = std::make_unique<NightLight>();
        night->place = [&weather](double &lat, double &lon) { return weather.coords(lat, lon); };
        qmlRegisterSingletonInstance("BCShell", 1, 0, "NightLight", night.get());
        notifications.setDnd(status.dnd());
        QObject::connect(&status, &SystemStatus::changed, &notifications, [&] { notifications.setDnd(status.dnd()); });
        qmlRegisterSingletonInstance("BCShell", 1, 0, "PamAuth", &pam);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "PolkitAgent", &polkit);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Nearby", nearby.get());
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Apps", &apps);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Sway", swayPtr.get());
        qmlRegisterSingletonInstance("BCShell", 1, 0, "GlobalMenu", &globalMenu);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Shell", &shell);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Notifications", &notifications);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Power", &power);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Clipboard", &clipboard);
        qmlRegisterSingletonInstance("BCShell", 1, 0, "WidgetHost", &widgetHost);
        if (updates) QObject::connect(updates.get(), &UpdateChecker::updatesFound, &notifications, [&notifications](int n) {
            // Al pulsarla se abre la Terminal con la actualización completa; solo hay que escribir la contraseña
            notifications.push("BC OS", QObject::tr("Actualizaciones disponibles"),
                               QObject::tr("%n paquete(s) por actualizar. Pulsa para actualizar ahora.", "", n), "", 15000,
                               {"bc-terminal", "--actualizar"});
        });
        qmlRegisterSingletonInstance("BCShell", 1, 0, "AppActions", &actions);
        QObject::connect(&volumes, &Volumes::notice, &notifications, [&notifications](const QString &t, const QString &b) { notifications.push("BC OS", t, b, "drive-removable-media-usb", 8000); });
        // Disco casi lleno, como en macOS: un aviso al quedar menos de 1 GB (y otro si después de liberar vuelve a pasar)
        auto lleno = std::make_shared<bool>(false);
        auto mirarDisco = [&notifications, lleno] {
            const QStorageInfo st(QDir::homePath());
            const qint64 libre = st.bytesAvailable(), limite = qEnvironmentVariable("BC_DISCO_MIN", "1000000000").toLongLong();
            if (!st.isValid() || libre > limite * 3 / 2) { *lleno = false; return; }
            if (*lleno || libre > limite) return;
            *lleno = true;
            notifications.push("BC OS", QObject::tr("El disco está casi lleno"),
                               QObject::tr("Quedan %1. Pulsa para ver qué ocupa sitio y liberarlo.").arg(QLocale().formattedDataSize(libre, 1, QLocale::DataSizeSIFormat)),
                               "drive-harddisk", 15000, {"bc-shell", "--app", "settings", "--open", "almacenamiento"});
        };
        if (!(p.isSet(oShot) || p.isSet(oCheck))) {
            auto *t = new QTimer(&app); t->setTimerType(Qt::VeryCoarseTimer);
            QObject::connect(t, &QTimer::timeout, &app, mirarDisco); t->start(10 * 60 * 1000); QTimer::singleShot(20000, &app, mirarDisco);
        }
        QObject::connect(&backup, &Backup::notice, &notifications, [&notifications](const QString &t, const QString &b) { notifications.push(QObject::tr("Copias de seguridad"), t, b, "bc-backup", 10000); });
        if (!(p.isSet(oShot) || p.isSet(oCheck))) backup.serve();
        if (!(p.isSet(oShot) || p.isSet(oCheck))) { volumes.setAutomount(true); notifServer.start(); shell.start(); ShellControl::guardPowerKey(); folders.start(); polkit.start(); AppPool::instance()->start(); MediaLive::instance(); }
    } else {
        qmlRegisterSingletonInstance("BCShell", 1, 0, "Notifications", &notifClient);
        QObject::connect(&volumes, &Volumes::notice, &notifClient, [&notifClient](const QString &t, const QString &b) { notifClient.push("BC OS", t, b, "drive-removable-media-usb", 8000); });
        qmlRegisterSingletonInstance("BCShell", 1, 0, "AppActions", &actions);
        if (!espera && !actions.start()) qWarning() << "[app] no se pudo registrar el servicio D-Bus de la app";
    }

    g_prev = qInstallMessageHandler(countingHandler);
    fase("objetos");
    QQuickWindow::setDefaultAlphaBuffer(true);   // superficies del panel transparentes (y capturas compuestas con alfa)
    QQmlApplicationEngine engine;
    // Buscaba variantes por idioma y sistema («+es_ES/…») de cada archivo de la interfaz; no hay ninguna y era el 5 % del arranque
    delete engine.findChild<QQmlFileSelector *>();
    engine.addImageProvider("icono", new IconProvider);
    engine.addImageProvider("glass", new GlassProvider);
    engine.addImageProvider("redonda", new RoundProvider);
    engine.addImageProvider("mini", new MiniProvider);
    engine.addImageProvider("revelado", new PhotoEditProvider);
    engine.addImageProvider("vista", new PeekProvider);
    engine.addImageProvider("caratula", new CoverProvider);
    engine.addImageProvider("sitio", new SiteIconProvider);
    if (!appMode && !p.isSet(oShot) && !p.isSet(oCheck))
        QTimer::singleShot(60000, &app, [] { QThreadPool::globalInstance()->start([] { MiniProvider::prune(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)); }); });
    // Qt.quit() desde QML (cerrar la ventana de una app) debe terminar el proceso
    // (se usa exit(0): con QCoreApplication::quit() el bucle de eventos seguía vivo en Qt 6.4)
    QObject::connect(&engine, &QQmlEngine::quit, &app, [] { QCoreApplication::exit(0); });
    if (espera) {
        // Todo listo salvo la ventana: se espera a que el panel diga qué app abrir
        Processes::nameSelf("bc-espera");
        Espera e(&engine);
        if (!e.wait(p.value(oEspera), lang, reduced)) return 0;
        g_reloj.restart();
        appName = e.app();
        Processes::nameSelf("bc-" + appName);
        app.setDesktopFileName("bc-" + appName);
        app.setApplicationName("bc-" + appName);
        cfg.setOpenArg(e.open());
        notesStore.reload();      // pudo cambiar mientras esperaba (los recordatorios y los ajustes se vigilan solos)
        weather.load();
        actions.setName(appName);
        if (!actions.start()) qWarning() << "[app] no se pudo registrar el servicio D-Bus de la app";
    }
    if (appMode) {
        const QString n = appName.left(1).toUpper() + appName.mid(1);
        engine.load(QUrl("qrc:/BCShell/" + n + "App.qml"));
    } else {
        engine.load(QUrl("qrc:/BCShell/Panel.qml"));
    }
    if (engine.rootObjects().isEmpty()) return 2;
    auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    RenderEngine::instance()->watch(win);
    if (!win) return 2;
    fase("qml");
    if (qEnvironmentVariableIntValue("BC_ARRANQUE") == 1)
        QObject::connect(win, &QQuickWindow::frameSwapped, &app, [&app] { fase("fotograma"); app.exit(0); });

    if (p.isSet(oSize)) {
        const QStringList wh = p.value(oSize).split('x');
        if (wh.size() == 2 && wh[0].toInt() > 0 && wh[1].toInt() > 0) {
            win->resize(wh[0].toInt(), wh[1].toInt());
        } else { qCritical() << "--size inválido"; return 2; }
    }

    // Captura compuesta de todas las superficies (ver comentario dentro)
    // Fondo con transparencia real (negro y blanco → alfa), para componer la captura de una ventana sobre otra imagen
    auto matte = [](QQuickWindow *qw) -> QImage {
        const QColor old = qw->color();
        qw->setColor(Qt::black);
        const QImage onBlack = qw->grabWindow().convertToFormat(QImage::Format_RGB32);
        qw->setColor(Qt::white);
        const QImage onWhite = qw->grabWindow().convertToFormat(QImage::Format_RGB32);
        qw->setColor(old);
        QImage part(onBlack.size(), QImage::Format_ARGB32);
        for (int y = 0; y < part.height(); ++y) {
            const QRgb *b = reinterpret_cast<const QRgb *>(onBlack.constScanLine(y));
            const QRgb *wl = reinterpret_cast<const QRgb *>(onWhite.constScanLine(y));
            QRgb *o = reinterpret_cast<QRgb *>(part.scanLine(y));
            for (int x = 0; x < part.width(); ++x) {
                const int a = 255 - qBound(0, ((qRed(wl[x]) - qRed(b[x])) + (qGreen(wl[x]) - qGreen(b[x])) + (qBlue(wl[x]) - qBlue(b[x]))) / 3, 255);
                o[x] = a == 0 ? 0 : qRgba(qMin(255, qRed(b[x]) * 255 / a), qMin(255, qGreen(b[x]) * 255 / a), qMin(255, qBlue(b[x]) * 255 / a), a);
            }
        }
        return part;
    };
    auto grabComposite = [&]() -> QImage {
        if (appMode && qEnvironmentVariableIsSet("BC_SHOT_ULTIMA")) { QQuickWindow *w = BurstMouse::last(win); return qEnvironmentVariable("BC_SHOT_MATTE") == QLatin1String("1") ? matte(w) : w->grabWindow(); }
        if (appMode && qEnvironmentVariable("BC_SHOT_MATTE") == QLatin1String("1")) return matte(win);
        QImage img = win->grabWindow();
        // Captura compuesta: sin layer-shell (pruebas) cada superficie del panel es una ventana aparte;
        // se pintan encima en orden de capa y en su posición en pantalla (originX/originY de LayerWindow).
        if (!img.isNull() && !LayerHelper().supported()) {
            QPainter pa(&img);
            const QStringList order{"background", "bottom", "top", "overlay"};
            for (const QString &layerName : order) {
                for (QWindow *w : QGuiApplication::topLevelWindows()) {
                    auto *qw = qobject_cast<QQuickWindow *>(w);
                    if (!qw || qw == win || !qw->isVisible() || qw->property("layer").toString() != layerName) continue;
                    // La plataforma de pruebas devuelve RGB sin alfa: se renderiza sobre negro y sobre blanco
                    // y se recupera el alfa de la diferencia (matting), para componer igual que el compositor.
                    const QColor old = qw->color();
                    qw->setColor(Qt::black);
                    const QImage onBlack = qw->grabWindow().convertToFormat(QImage::Format_RGB32);
                    qw->setColor(Qt::white);
                    const QImage onWhite = qw->grabWindow().convertToFormat(QImage::Format_RGB32);
                    qw->setColor(old);
                    QImage part(onBlack.size(), QImage::Format_ARGB32);
                    for (int y = 0; y < part.height(); ++y) {
                        const QRgb *b = reinterpret_cast<const QRgb *>(onBlack.constScanLine(y));
                        const QRgb *wl = reinterpret_cast<const QRgb *>(onWhite.constScanLine(y));
                        QRgb *o = reinterpret_cast<QRgb *>(part.scanLine(y));
                        for (int x = 0; x < part.width(); ++x) {
                            const int a = 255 - qBound(0, ((qRed(wl[x]) - qRed(b[x])) + (qGreen(wl[x]) - qGreen(b[x])) + (qBlue(wl[x]) - qBlue(b[x]))) / 3, 255);
                            o[x] = a == 0 ? 0 : qRgba(qMin(255, qRed(b[x]) * 255 / a), qMin(255, qGreen(b[x]) * 255 / a), qMin(255, qBlue(b[x]) * 255 / a), a);
                        }
                    }
                    // Posición lógica × escala de pantalla (la captura está en píxeles físicos: en HiDPI se descolocaba)
                    const qreal k = img.devicePixelRatio() > 1 ? 1.0 : qw->devicePixelRatio();
                    pa.drawImage(QPointF(qw->property("originX").toReal() * k, qw->property("originY").toReal() * k), part);
                }
            }
        }
        return img;
    };

    // Ráfaga para revisar animaciones a ritmo real: BC_BURST=<propiedad de UiState>:<fotogramas>. Pone la propiedad
    // a true y guarda fotogramas compuestos seguidos con el tiempo transcurrido en el nombre (captura-<ms>.png).
    const QString burst = qEnvironmentVariable("BC_BURST");
    if (const QString t = qEnvironmentVariable("BC_TEXTOS"); !t.isEmpty()) QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, [t] { Revision::textos(t); });
    if (p.isSet(oShot) && !burst.isEmpty()) {
        QTimer::singleShot(qEnvironmentVariableIntValue("BC_SHOT_DELAY") > 0 ? qEnvironmentVariableIntValue("BC_SHOT_DELAY") : 1500, &app, [&, burst] {
            const QString prop = burst.section(':', 0, 0);
            static const QRegularExpression okProp("^[A-Za-z]+$");
            if (!okProp.match(prop).hasMatch()) { qCritical() << "BC_BURST inválido"; app.exit(7); return; }
            // Con puntero guionizado (BC_BURST_MOUSE) se permiten escenas largas (hasta 2 min de animación)
            const QString mouseScript = qEnvironmentVariable("BC_BURST_MOUSE");
            const int n = qBound(1, burst.section(':', 1, 1).toInt(), mouseScript.isEmpty() ? 240 : 7200);
            // BC_FRAMES=1 (con BC_ANIM_SLOW=k, p. ej. 40): fotogramas exactos de 60 Hz. Las animaciones van k veces más
            // lentas y se captura cada 16,67·k ms reales = cada 1/60 s de animación (fotograma-NNN.png + fotogramas.csv)
            const bool fixed = qEnvironmentVariable("BC_FRAMES") == QLatin1String("1");
            const double slow = qMax(1.0, qEnvironmentVariable("BC_ANIM_SLOW").toDouble());
            auto *t = new QElapsedTimer; t->start();
            // Se evalúa en el contexto del panel (tiene importado BCShell y su UiState)
            // «aviso»: un aviso de prueba que entra, dura 500 ms y sale (para ver las dos animaciones)
            // «mover»: seguir la ventana como al arrastrarla (con un sway simulado que la desplaza)
            const QString js = prop == "aviso" ? QStringLiteral("Notifications.push(\"BC OS\", \"Aviso de prueba\", \"Entra, espera y sale\", \"\", 500)")
                             : prop == "mover" ? QStringLiteral("Quick.followWindowMove()")
                             // «expose»: Exposé de la app de la primera ventana (Mission Control solo con sus ventanas)
                             // «escritorio»: Mostrar escritorio (las ventanas se apartan a los bordes)
                             : prop == "escritorio" ? QStringLiteral("showDesktop()")
                             : prop == "expose" ? QStringLiteral("UiState.run(\"bc:expose:\" + (Sway.windows.length ? Sway.windows[0].appId : \"\"))")
                             // «genio»: minimizar una ventana de prueba (el fondo de pantalla) hacia el Dock
                             : prop == "genio" ? QStringLiteral("fxBox(Qt.rect(UiState.sw * 0.2, UiState.sh * 0.12, UiState.sw * 0.55, UiState.sh * 0.55), Qt.point(UiState.sw * 0.62, UiState.sh - 40), 48); genieWin.shown = true; genie.run(\"qrc:/BCShell/assets/wallpaper-default.png\", Qt.rect(UiState.sw * 0.2, UiState.sh * 0.12, UiState.sw * 0.55, UiState.sh * 0.55), Qt.point(UiState.sw * 0.62, UiState.sh - 40), 48, false)")
                                               : "UiState." + prop + " = true";
            // BC_BURST_JS: orden propia para grabar una escena (solo pruebas con --screenshot: vídeos de presentación)
            const QString customJs = qEnvironmentVariable("BC_BURST_JS");
            QQmlExpression ex(QQmlEngine::contextForObject(win), win, customJs.isEmpty() ? js : customJs);
            ex.evaluate();
            if (ex.hasError()) { qCritical() << ex.error().toString(); app.exit(7); return; }
            // BC_BURST_CLOSE=1: se abre, se espera a que termine y se capturan los fotogramas del CIERRE
            const bool closing = qEnvironmentVariable("BC_BURST_CLOSE") == QLatin1String("1") && js.startsWith("UiState.");
            auto *count = new int(0);
            auto *mouse = new BurstMouse;
            if (mouseScript.isEmpty() || !mouse->load(mouseScript, win, appMode)) { delete mouse; mouse = nullptr; }
            // BC_FRAMES=1: fotogramas exactos de 60 Hz (fotograma-NNN.png) y coste de dibujar cada uno (fotogramas.csv)
            auto *tick = new QTimer(&app); tick->setInterval(fixed ? int(16.667 * slow) : qMax(1, qEnvironmentVariableIntValue("BC_BURST_MS")));
            QObject::connect(tick, &QTimer::timeout, &app, [&, t, count, n, tick, fixed, slow, mouse] {
                QElapsedTimer cost; cost.start();
                const qint64 ms = fixed ? qint64(t->elapsed() / slow) : t->elapsed();   // tiempo de ANIMACIÓN
                if (mouse) mouse->step(ms);
                // BC_BURST_SCOPE=<scope de LayerWindow> captura solo esa superficie (mucho más rápido que la compuesta)
                QImage img;
                const QString scope = qEnvironmentVariable("BC_BURST_SCOPE");
                if (!scope.isEmpty()) {
                    for (QWindow *w : QGuiApplication::topLevelWindows())
                        if (auto *qw = qobject_cast<QQuickWindow *>(w); qw && qw->isVisible() && qw->property("scope").toString() == scope) { img = qw->grabWindow(); break; }
                } else img = grabComposite();
                const qint64 drawMs = cost.elapsed();
                const QString base = p.value(oShot);
                const QString out = fixed ? base.left(base.lastIndexOf('/') + 1) + QString("fotograma-%1.png").arg(*count + 1, 3, 10, QChar('0'))
                                          : base.left(base.lastIndexOf('.')) + QString("-%1.png").arg(ms, 4, 10, QChar('0'));
                img.save(out);
                if (fixed) {
                    QFile csv(base.left(base.lastIndexOf('/') + 1) + "fotogramas.csv");
                    if (csv.open(QIODevice::Append)) csv.write((QString("%1,%2,%3").arg(*count + 1).arg(ms).arg(drawMs)
                                                         + (mouse ? QString(",%1,%2,%3,%4").arg(mouse->pos().x(), 0, 'f', 1).arg(mouse->pos().y(), 0, 'f', 1)
                                                                        .arg(mouse->pressed() ? 1 : 0).arg(mouse->clicks()) : QString()) + "\n").toUtf8());
                }
                if (++*count >= n) { tick->stop(); app.exit(0); }
            });
            if (PasoFijo::on()) {
                auto *clock = new PasoFijo(&app); auto *next = new QTimer(&app);
                QObject::connect(next, &QTimer::timeout, &app, [&, clock, next, mouse, count, n] {
                    if (mouse) mouse->step(qRound64(*count * 1000.0 / 60));
                    clock->step();
                    QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
                    // BC_BURST_SCOPE: solo esa superficie del panel (la compuesta tarda diez veces más)
                    QImage img; const QString scope = qEnvironmentVariable("BC_BURST_SCOPE");
                    if (scope.isEmpty()) img = grabComposite();
                    else if (QQuickWindow *q = BurstMouse::scoped(scope)) { if (q->isVisible()) img = q->grabWindow(); else { img = QImage(q->size() * q->devicePixelRatio(), QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent); } }
                    if (!clock->write(img) || ++*count >= n || (mouse && mouse->toured())) { next->stop(); app.exit(0); }
                });
                next->start(0);
                return;
            }
            if (closing) {
                QTimer::singleShot(int(1200 * slow), &app, [&, t, tick, prop] {
                    QQmlExpression off(QQmlEngine::contextForObject(win), win, "UiState." + prop + " = false");
                    off.evaluate();
                    t->restart();
                    tick->start();
                });
            } else tick->start();
        });
        return app.exec();
    }
    // Banco de fluidez en tiempo real: BC_PERF=<guion> con líneas «<ms> <js>» (JS en el contexto del panel, a su hora
    // real) y «<ms> fin». Escribe en BC_PERF_OUT (CSV) cada fotograma de cada superficie: hora (ms), superficie, coste
    // de sincronizar+dibujar (µs). tools/bench/fluidez.py lo resume (fotogramas, huecos, coste medio y p95).
    if (const QString perf = qEnvironmentVariable("BC_PERF"); !perf.isEmpty()) {
        QFile sf(perf);
        if (!sf.open(QIODevice::ReadOnly)) { qCritical() << "BC_PERF: no se puede leer" << perf; return 7; }
        auto *clock = new QElapsedTimer; clock->start();
        auto *out = new QFile(qEnvironmentVariable("BC_PERF_OUT", QStringLiteral("/tmp/bc-perf.csv")));
        out->open(QIODevice::WriteOnly | QIODevice::Truncate);
        out->write("ms,superficie,coste_us\n");
        auto *mtx = new QMutex;
        auto hook = [clock, out, mtx](QQuickWindow *qw) {
            if (qw->property("_bcPerf").toBool()) return;
            qw->setProperty("_bcPerf", true);
            auto *t0 = new QElapsedTimer;
            QObject::connect(qw, &QQuickWindow::beforeSynchronizing, qw, [t0] { t0->start(); }, Qt::DirectConnection);
            QObject::connect(qw, &QQuickWindow::afterRendering, qw, [qw, t0, clock, out, mtx] {
                if (!t0->isValid()) return;
                const qint64 us = t0->nsecsElapsed() / 1000; t0->invalidate();
                const QString sc = qw->property("scope").toString();
                QMutexLocker l(mtx);
                out->write(QStringLiteral("%1,%2,%3\n").arg(clock->nsecsElapsed() / 1e6, 0, 'f', 2)
                               .arg(sc.isEmpty() ? QStringLiteral("app") : sc).arg(us).toUtf8());
            }, Qt::DirectConnection);
        };
        auto hookAll = [hook] { for (QWindow *w : QGuiApplication::topLevelWindows()) if (auto *qw = qobject_cast<QQuickWindow *>(w)) hook(qw); };
        hookAll();
        auto *poll = new QTimer(&app); QObject::connect(poll, &QTimer::timeout, &app, hookAll); poll->start(100);
        // Atascos del hilo principal: un latido cada 4 ms; si tarda más de 12, ese hueco es trabajo que retrasa el dibujo
        // («!» en el CSV). Distingue un tirón de verdad de una animación que simplemente ha acabado.
        auto *beat = new QTimer(&app); beat->setTimerType(Qt::PreciseTimer);
        QObject::connect(beat, &QTimer::timeout, &app, [clock, out, mtx, last = 0.0]() mutable {
            const double now = clock->nsecsElapsed() / 1e6;
            if (last > 0 && now - last > 12) { QMutexLocker l(mtx); out->write(QStringLiteral("%1,!,%2\n").arg(last, 0, 'f', 2).arg(qRound64((now - last) * 1000)).toUtf8()); }
            last = now;
        });
        beat->start(4);
        // BC_PERF_MOUSE=<guion de burstmouse.h>: puntero, rueda y teclado en las mismas horas (Dock, menús, arrastrar…)
        if (const QString mf = qEnvironmentVariable("BC_PERF_MOUSE"); !mf.isEmpty()) {
            auto *mouse = new BurstMouse;
            if (!mouse->load(mf, win, appMode)) { qCritical() << "BC_PERF_MOUSE: no se puede leer" << mf; return 7; }
            auto *mt = new QTimer(&app); mt->setTimerType(Qt::PreciseTimer);
            QObject::connect(mt, &QTimer::timeout, &app, [mouse, clock] { mouse->step(clock->elapsed()); }); mt->start(8);
        }
        const QStringList lines = QString::fromUtf8(sf.readAll()).split('\n', Qt::SkipEmptyParts);
        for (const QString &ln : lines) {
            if (ln.startsWith('#')) continue;
            const int ms = ln.section(' ', 0, 0).toInt();
            const QString code = ln.section(' ', 1);
            // Preciso: por encima de 2 s, Qt agrupa los temporizadores normales (hasta un 5 %) y parecían tirones
            QTimer::singleShot(ms, Qt::PreciseTimer, &app, [&app, &win, code, out, mtx, clock] {
                if (code.trimmed() == QLatin1String("fin")) { QMutexLocker l(mtx); out->flush(); app.exit(0); return; }
                { QMutexLocker l(mtx); out->write(QStringLiteral("%1,#,%2\n").arg(clock->nsecsElapsed() / 1e6, 0, 'f', 2).arg(QString(code).replace(',', ';')).toUtf8()); out->flush(); }
                QQmlExpression ex(QQmlEngine::contextForObject(win), win, code);
                ex.evaluate();
                if (ex.hasError()) qWarning() << "BC_PERF:" << ex.error().toString();
            });
        }
        return app.exec();
    }
    if (p.isSet(oShot) || p.isSet(oCheck)) {
        QTimer::singleShot(qEnvironmentVariableIntValue("BC_SHOT_DELAY") > 0 ? qEnvironmentVariableIntValue("BC_SHOT_DELAY") : 1500, &app, [&] {
            int rc = 0;
            if (p.isSet(oShot)) {
                QImage img = grabComposite();
                if (img.isNull() || !img.save(p.value(oShot))) {
                    qCritical() << "Fallo al guardar captura";
                    rc = 3;
                }
            }
            if (p.isSet(oCheck)) {
                const int errs = win->property("loadErrors").toInt();
                if (errs != 0) { qCritical() << "Componentes con error:" << errs; rc = 4; }
                if (g_warnings != 0) { qCritical() << "Avisos QML:" << g_warnings; rc = 5; }
                if (p.isSet(oTitle) && win->property("notifTitle").toString() != p.value(oTitle)) {
                    qCritical() << "Título inesperado:" << win->property("notifTitle").toString();
                    rc = 6;
                }
            }
            app.exit(rc);
        });
    }
    return app.exec();
}
