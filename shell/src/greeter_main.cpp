#include <QImageReader>
#include <QQuickImageProvider>
#include <QUrl>
#include <QCommandLineParser>
#include <QDebug>
#include <QFile>
#include <QGuiApplication>
#include <QImage>
#include <QQmlApplicationEngine>
#include <QQmlFileSelector>
#include <QQuickWindow>
#include <QTimer>
#include <QTranslator>
#include <QtQml/qqml.h>
#include "glassprovider.h"
#include "iconprovider.h"
#include "appconfig.h"
#include "appsettings.h"
#include "capslock.h"
#include "textgamma.h"
#include "greetd.h"
#include "powercontrol.h"
#include "sessionlist.h"
#include "userlist.h"
#include "renderengine.h"

static int g_warnings = 0;
static QtMessageHandler g_prev = nullptr;
static void countingHandler(QtMsgType t, const QMessageLogContext &c, const QString &m) {
    if (t == QtWarningMsg || t == QtCriticalMsg || t == QtFatalMsg) ++g_warnings;
    g_prev(t, c, m);
}

int main(int argc, char *argv[]) {
    qputenv("QML_XHR_ALLOW_FILE_READ", "1");
    // El login no tiene sesión D-Bus del usuario: nivel desde la caché del sistema o valores seguros
    RenderEngine::configureBackend();
    QGuiApplication app(argc, argv);
    plainText();
    app.setApplicationName("bc-greeter");
    app.setOrganizationName("BC-OS");

    QCommandLineParser p;
    p.addHelpOption();
    QCommandLineOption oLang("lang", "Idioma", "idioma");
    QCommandLineOption oShot("screenshot", "Guardar captura PNG", "archivo");
    QCommandLineOption oCheck("check", "Verificación: sale con error si hay avisos QML");
    QCommandLineOption oSize("size", "Tamaño de ventana", "AnchoxAlto");
    QCommandLineOption oReduced("reduced-motion", "Movimiento reducido");
    QCommandLineOption oFixed("fixed-time", "Hora fija ISO-8601", "iso");
    QCommandLineOption oTest("test-login", "Prueba: usuario:contraseña", "u:p");
    QCommandLineOption oPasswd("passwd", "Fichero passwd alternativo", "ruta");
    p.addOptions({oLang, oShot, oCheck, oSize, oReduced, oFixed, oTest, oPasswd});
    p.process(app);

    QString lang = p.value(oLang);
    if (lang.isEmpty()) lang = qEnvironmentVariable("BC_LANG", qEnvironmentVariable("LANG", "es_ES").left(5));
    if (!lang.startsWith("en")) lang = "es_ES"; else lang = "en";
    const bool reduced = p.isSet(oReduced) || qEnvironmentVariable("BC_REDUCED_MOTION") == "1";
    QString fixed = p.isSet(oFixed) ? p.value(oFixed) : qEnvironmentVariable("BC_FIXED_TIME");
    if (p.isSet(oShot) && fixed.isEmpty()) fixed = "2026-11-14T07:03:00";

    QLocale::setDefault(lang.startsWith("en") ? QLocale(QLocale::English, QLocale::UnitedStates) : QLocale(QLocale::Spanish, QLocale::Spain));
    QTranslator tr;
    if (tr.load(QLocale(lang), "bcshell", "_", ":/i18n")) app.installTranslator(&tr);

    AppConfig cfg(lang, reduced, fixed);
    GreetdClient greetd;
    PowerControl power;
    UserList users(p.value(oPasswd));
    AppSettings appSettings;
    SessionList sessions;
    qmlRegisterSingletonInstance("BCShell", 1, 0, "AppConfig", &cfg);
    qmlRegisterType<CapsLock>("BCShell", 1, 0, "CapsLock");
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Greetd", &greetd);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Power", &power);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Users", &users);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Settings", &appSettings);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Sessions", &sessions);
    qmlRegisterSingletonInstance("BCShell", 1, 0, "Render", RenderEngine::instance());
    auto applySession = [&] { greetd.setSession(sessions.currentCommand(), sessions.currentEnv()); };
    QObject::connect(&sessions, &SessionList::currentChanged, &app, applySession);
    applySession();

    const QString counter = qEnvironmentVariable("BC_GREETER_DIR", "/run/bc-greeter") + "/count";
    QObject::connect(&greetd, &GreetdClient::succeeded, &app, [&] {
        sessions.rememberLast(sessions.currentId());
        QFile f(counter);
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write("0\n");
    });

    g_prev = qInstallMessageHandler(countingHandler);
    QQmlApplicationEngine engine;
    // Buscaba variantes por idioma y sistema («+es_ES/…») de cada archivo de la interfaz; no hay ninguna y era el 5 % del arranque
    delete engine.findChild<QQmlFileSelector *>();
    // «image://fondo/<ruta>»: el fondo de escritorio del usuario, nítido como en la pantalla de bloqueo. Se lee ya a la
    // medida de la pantalla y recortado: una foto enorme no gasta memoria ni se reescala en cada fotograma
    class UserWallpaper : public QQuickImageProvider {
    public:
        UserWallpaper() : QQuickImageProvider(QQuickImageProvider::Image) {}
        QImage requestImage(const QString &id, QSize *size, const QSize &req) override {
            const QSize out = req.isValid() ? req : QSize(1920, 1080);
            QImage src;
            for (const QString &p : {QUrl::fromPercentEncoding(id.toUtf8()), QStringLiteral("/usr/share/bc/wallpapers/liquid-abismo.jpg"),
                                     QStringLiteral(":/BCShell/assets/wallpaper-default.png")}) {
                QImageReader r(p);
                r.setDecideFormatFromContent(true);   // la copia del fondo no lleva extensión
                r.setAutoTransform(true);
                const QSize full = r.size();
                const bool turned = r.transformation() & QImageIOHandler::TransformationRotate90;
                if (full.isValid()) r.setScaledSize(full.scaled(turned ? out.transposed() : out, Qt::KeepAspectRatioByExpanding));
                src = r.read();
                if (!src.isNull()) break;
            }
            src = src.copy((src.width() - out.width()) / 2, (src.height() - out.height()) / 2, out.width(), out.height()).convertToFormat(QImage::Format_RGB32);
            if (size) *size = src.size();
            return src;
        }
    };
    engine.addImageProvider("icono", new IconProvider);
    engine.addImageProvider("fondo", new UserWallpaper);
    engine.addImageProvider("redonda", new RoundProvider);
    QObject::connect(&engine, &QQmlEngine::quit, &app, [] { QCoreApplication::exit(0); });   // Qt.quit() de QML
    engine.load(QUrl("qrc:/BCShell/Greeter.qml"));
    if (engine.rootObjects().isEmpty()) return 2;
    auto *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    RenderEngine::instance()->watch(win);
    if (!win) return 2;

    if (p.isSet(oSize)) {
        const QStringList wh = p.value(oSize).split('x');
        if (wh.size() == 2 && wh[0].toInt() > 0 && wh[1].toInt() > 0) win->resize(wh[0].toInt(), wh[1].toInt());
        else { qCritical() << "--size inválido"; return 2; }
    }

    if (p.isSet(oTest)) {
        const QStringList up = p.value(oTest).split(':');
        QObject::connect(&greetd, &GreetdClient::succeeded, &app, [&] { app.exit(0); });
        QObject::connect(&greetd, &GreetdClient::authFailed, &app, [&] { app.exit(10); });
        QObject::connect(&greetd, &GreetdClient::errorOccurred, &app, [&](const QString &m) { qCritical() << m; app.exit(11); });
        QTimer::singleShot(800, &app, [&, up] { greetd.login(up.value(0), up.value(1)); });
        QTimer::singleShot(10000, &app, [&] { app.exit(12); });
    } else if (p.isSet(oShot) || p.isSet(oCheck)) {
        QTimer::singleShot(1800, &app, [&] {
            int rc = 0;
            if (p.isSet(oShot)) {
                QImage img = win->grabWindow();
                if (img.isNull() || !img.save(p.value(oShot))) { qCritical() << "Fallo al guardar captura"; rc = 3; }
            }
            if (p.isSet(oCheck) && g_warnings != 0) { qCritical() << "Avisos QML:" << g_warnings; rc = 5; }
            app.exit(rc);
        });
    }
    return app.exec();
}
