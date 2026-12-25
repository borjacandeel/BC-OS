#include "appsettings.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QUrl>
#include <QColor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QTimer>
#include <QRegularExpression>
#include <QProcess>
#include <QStandardPaths>
#include <QTime>
#include <QTimer>

AppSettings::AppSettings(QObject *parent) : QObject(parent) {
    reload();
    watch();
    // En «Automático» se avisa al cruzar las 8:00 y las 20:00
    auto *t = new QTimer(this); t->setInterval(60000);
    connect(t, &QTimer::timeout, this, [this] { static int last = -1; const int d = darkNow(); if (m_appearance == "auto" && d != last) {
        const bool first = last < 0; last = d; emit changed();
        // GTK, Qt de terceros y barras de título siguen el cambio de la tarde/mañana
        if (!first) { const QString exe = QStandardPaths::findExecutable("bc-appearance"); if (!exe.isEmpty()) QProcess::startDetached(exe, {"auto"}); }
        dynamicWallpaper();
    } });
    t->start();
    QTimer::singleShot(0, this, [this] { dynamicWallpaper(); });   // al abrir: el fondo de la hora actual
}

bool AppSettings::darkNow() const {
    if (m_appearance == "light") return false;
    if (m_appearance == "auto") { const int h = QTime::currentTime().hour(); return h < 8 || h >= 20; }
    return true;
}

// Otro proceso (Ajustes del Sistema, el panel) puede cambiar el archivo: se recarga y se avisa en caliente.
void AppSettings::watch() {
    const QString file = QSettings("BC-OS", "bc-shell").fileName();
    QDir().mkpath(QFileInfo(file).absolutePath());
    m_watch = new QFileSystemWatcher(this);
    m_watch->addPath(QFileInfo(file).absolutePath());
    if (QFileInfo::exists(file)) m_watch->addPath(file);
    // Solo si bc-shell.conf ha cambiado de verdad (fecha o tamaño): la carpeta la tocan los archivos de bloqueo y
    // temporales de QSettings y otras apps. Cada aviso reevaluaba TODO lo que depende de los ajustes en todas las
    // superficies (barra, Dock, escritorio a pantalla completa) y se redibujaban enteras: tirones sin hacer nada.
    auto stamp = [file] { const QFileInfo fi(file); return fi.exists() ? fi.lastModified().toMSecsSinceEpoch() * 31 + fi.size() : -1; };
    m_stamp = stamp();
    auto onChange = [this, file, stamp] {
        if (m_reloadPending) return;
        m_reloadPending = true;
        QTimer::singleShot(60, this, [this, file, stamp] {
            m_reloadPending = false;
            if (QFileInfo::exists(file) && !m_watch->files().contains(file)) m_watch->addPath(file);
            const qint64 now = stamp();
            if (now == m_stamp) return;
            m_stamp = now;
            reload();
            emit changed();
        });
    };
    connect(m_watch, &QFileSystemWatcher::fileChanged, this, onChange);
    connect(m_watch, &QFileSystemWatcher::directoryChanged, this, onChange);
}

template <typename T> void AppSettings::store(const char *key, const T &v) {
    QSettings s("BC-OS", "bc-shell");
    s.setValue(key, v);
    s.sync();
    const QFileInfo fi(s.fileName());
    m_stamp = fi.exists() ? fi.lastModified().toMSecsSinceEpoch() * 31 + fi.size() : -1;
    emit changed();
}

void AppSettings::setAppearance(const QString &a) {
    const QString v = a == "light" ? "light" : (a == "auto" ? "auto" : "dark");
    if (v == m_appearance) return;
    m_appearance = v;
    store("aspecto", v);
    // GTK, Qt y sway siguen el aspecto (bc-appearance aplica gsettings y colores de las barras de título)
    const QString exe = QStandardPaths::findExecutable("bc-appearance");
    if (!exe.isEmpty()) QProcess::startDetached(exe, {v});
    dynamicWallpaper();
}
// Fondos dinámicos (como macOS): los que tienen versión de día y de noche cambian con el aspecto claro/oscuro
void AppSettings::dynamicWallpaper() {
    static const QList<QPair<QString, QString>> pares{
        {"bosque-niebla", "bosque-noche"}, {"pinar-alba", "luna"}, {"lago-claro", "lago-noche"},
        {"nieve", "aurora-boreal"}, {"salvia", "bruma-verde"}, {"dunas", "dunas-noche"},
        {"invierno-nevada", "invierno-medianoche"}, {"liquid-alba", "liquid-eclipse"}, {"liquid-escarcha", "liquid-obsidiana"},
        {"liquid-rocio", "liquid-aurora"}, {"liquid-duna", "liquid-brasa"}};   // «Abismo», el de serie, no cambia nunca
    const QFileInfo fi(m_wallpaper);
    if (fi.suffix() != "jpg") return;
    const bool dark = darkNow();
    for (const auto &p : pares) {
        const QString want = dark ? p.second : p.first;
        if ((fi.completeBaseName() == p.first || fi.completeBaseName() == p.second) && fi.completeBaseName() != want) {
            const QString other = fi.absolutePath() + "/" + want + ".jpg";
            if (QFileInfo(other).isFile()) setWallpaper(other);
            return;
        }
    }
}
void AppSettings::setGlassTint(double v) {
    v = qBound(0.0, v, 1.0);
    if (qFuzzyCompare(v + 1, m_glass + 1)) return;
    m_glass = v; store("cristal", v);
}
void AppSettings::setDockAutohide(bool on) { if (on == m_dockAutohide) return; m_dockAutohide = on; store("dockOcultar", on); }
void AppSettings::setAnimatedWallpaper(bool on) { if (on == m_animatedWallpaper) return; m_animatedWallpaper = on; store("fondoAnimado", on); }
void AppSettings::setShakeCursor(bool on) { if (on == m_shakeCursor) return; m_shakeCursor = on; store("agitarPuntero", on); }
static QString cleanNight(const QString &s) {
    static const QRegularExpression ok("^([01]\\d|2[0-3]):[0-5]\\d-([01]\\d|2[0-3]):[0-5]\\d$");
    return s == "sol" || ok.match(s).hasMatch() ? s : QString();
}
void AppSettings::setNightSchedule(const QString &s) { const QString v = cleanNight(s); if (v == m_nightSchedule) return; m_nightSchedule = v; store("nocheHorario", v); }
void AppSettings::setNightTemp(int k) { k = qBound(2700, k, 5500); if (k == m_nightTemp) return; m_nightTemp = k; store("nocheTemperatura", k); }
void AppSettings::setEdgeTiling(bool on) { if (on == m_edgeTiling) return; m_edgeTiling = on; store("mosaicoBordes", on); }
void AppSettings::setDockMagnify(bool on) { if (on == m_dockMagnify) return; m_dockMagnify = on; store("dockAmpliar", on); }
void AppSettings::setDockSize(int px) { px = qBound(32, px, 96); if (px == m_dockSize) return; m_dockSize = px; store("dockTamano", px); }
void AppSettings::setDockApps(const QStringList &l) { if (l == m_dockApps) return; m_dockApps = l; store("dockApps", l); }
void AppSettings::setCcModules(const QString &j) { if (j == m_ccModules) return; m_ccModules = j; store("centroControles", j); }
void AppSettings::setWidgetLayout(const QString &j) { if (j == m_widgetLayout) return; m_widgetLayout = j; store("widgetsPosicion", j); }
void AppSettings::setDockRecent(const QStringList &l) { const QStringList v = l.mid(0, 3); if (v == m_dockRecent) return; m_dockRecent = v; store("dockRecientes", v); }
void AppSettings::setMissionGroup(bool on) { if (on == m_missionGroup) return; m_missionGroup = on; store("missionAgrupar", on); }
void AppSettings::setDockShowRecent(bool on) { if (on == m_dockShowRecent) return; m_dockShowRecent = on; store("dockMostrarRecientes", on); }
void AppSettings::setSounds(bool on) { if (on == m_sounds) return; m_sounds = on; store("sonidos", on); }

void AppSettings::reload() {
    QSettings s("BC-OS", "bc-shell");
    s.sync();
    m_reduced = s.value("movimientoReducido", false).toBool();
    m_solid = s.value("transparenciaReducida", false).toBool();
    m_contrast = s.value("masContraste", false).toBool();
    m_language = s.value("idioma", "es_ES").toString();
    m_style = s.value("estiloEscritorio", "mac").toString();
    if (m_style != "win" && m_style != "minimal") m_style = "mac";
    m_wallpaper = s.value("fondo", "").toString();
    m_accent = s.value("acento", qEnvironmentVariableIntValue("BC_CLASSIC") == 1 ? "#2F7BF5" : "#0A84FF").toString();
    m_welcomed = s.value("bienvenida", false).toBool();
    m_widgets = s.value("widgets", true).toBool();
    m_mode = s.value("modo", "").toString();
    m_appearance = s.value("aspecto", "dark").toString();
    // De serie a 0,4: cristal oscuro y difuminado como los widgets de macOS (0 = casi transparente, 1 = opaco)
    m_glass = qBound(0.0, s.value("cristal", 0.4).toDouble(), 1.0);
    m_highlight = s.value("resaltado", "").toString();
    m_iconStyle = s.value("estiloIconos", "").toString();
    m_widgetStyle = s.value("estiloWidgets", "").toString();
    m_dockPosition = s.value("dockPosicion", "bottom").toString();
    if (m_dockPosition != "left" && m_dockPosition != "right") m_dockPosition = "bottom";
    m_minimizeEffect = s.value("efectoMinimizar", "genio").toString() == "escala" ? "escala" : "genio";
    m_appsAsList = s.value("aplicacionesLista", false).toBool();
    m_appsSuggestions = s.value("aplicacionesSugerencias", true).toBool();
    m_launchpadFolders = s.value("carpetasApps", "[]").toString();
    m_dockAutohide = s.value("dockOcultar", false).toBool();
    m_dockMagnify = s.value("dockAmpliar", true).toBool();
    m_nightSchedule = cleanNight(s.value("nocheHorario").toString());
    m_nightTemp = qBound(2700, s.value("nocheTemperatura", 4000).toInt(), 5500);
    m_edgeTiling = s.value("mosaicoBordes", true).toBool();
    m_animatedWallpaper = s.value("fondoAnimado", true).toBool();
    m_seenVersion = s.value("novedadesVistas").toString();
    m_nearbyShare = s.value("envioCercano", false).toBool(); m_nearbyName = s.value("envioNombre").toString();
    m_shakeCursor = s.value("agitarPuntero", true).toBool();
    m_dockSize = qBound(32, s.value("dockTamano", 49).toInt(), 96);
    m_dockApps = s.value("dockApps").toStringList();
    m_widgetLayout = s.value("widgetsPosicion").toString();
    m_ccModules = s.value("centroControles").toString();
    m_sounds = s.value("sonidos", true).toBool();
    m_dockRecent = s.value("dockRecientes").toStringList();
    m_dockShowRecent = s.value("dockMostrarRecientes", true).toBool();
    m_missionGroup = s.value("missionAgrupar", false).toBool();
    m_clock24 = bcHours24 = s.value("reloj24", false).toBool();
    m_barPercent = s.value("barraPorcentaje", true).toBool();
    m_barSpotlight = s.value("barraSpotlight", true).toBool();
    m_barLayout = s.value("barraTeclado", true).toBool();
    m_scrollBars = s.value("barrasDesplazamiento", "auto").toString();
    m_hot = s.value("esquinas", QStringList{"", "", "", "notes"}).toStringList();
    if (m_hot.size() != 4) m_hot = QStringList{"", "", "", "notes"};
}

void AppSettings::setReducedMotion(bool on) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    if (on == m_reduced) return;
    m_reduced = on;
    QSettings("BC-OS", "bc-shell").setValue("movimientoReducido", on);
    emit changed();
}

bool AppSettings::mouseIn(const QString &devices) {
    static const QRegularExpression pad("touchpad|trackpad|glidepoint|synaptics|trackpoint", QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression handler("^H: Handlers=.*\\bmouse\\d+", QRegularExpression::MultilineOption);
    for (const QString &b : devices.split("\n\n", Qt::SkipEmptyParts))
        if (handler.match(b).hasMatch() && !pad.match(b).hasMatch()) return true;
    return false;
}
bool AppSettings::mousePresent() {
    static const bool has = [] { QFile f("/proc/bus/input/devices"); return f.open(QIODevice::ReadOnly) && mouseIn(QString::fromUtf8(f.readAll())); }();
    return has;
}

static QString hintPath(const QString &user) {
    static const QRegularExpression ok("^[a-z_][a-z0-9_-]{0,31}$");
    return ok.match(user).hasMatch() ? QStringLiteral("/var/lib/bc-greeter/pista-") + user : QString();
}
QString AppSettings::passwordHint(const QString &user) {
    QFile f(hintPath(user.isEmpty() ? QString::fromUtf8(qgetenv("USER")) : user));
    if (f.fileName().isEmpty() || !f.open(QIODevice::ReadOnly)) return {};
    return QString::fromUtf8(f.read(200)).trimmed();
}
bool AppSettings::setPasswordHint(const QString &hint) {
    const QString p = hintPath(QString::fromUtf8(qgetenv("USER")));
    if (p.isEmpty()) return false;
    const QString t = hint.trimmed().left(120);
    if (t.isEmpty()) { QFile::remove(p); return true; }
    QFile::remove(p);
    QFile f(p);
    if (!f.open(QIODevice::WriteOnly)) return false;
    f.write(t.toUtf8());
    f.close();
    QFile::setPermissions(p, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
    return true;
}

static QString hoursPath(const QString &user) {
    static const QRegularExpression ok("^[a-z_][a-z0-9_-]{0,31}$");
    return ok.match(user).hasMatch() ? qEnvironmentVariable("BC_FOTOS_DIR", QStringLiteral("/var/lib/bc-greeter")) + "/hora-" + user : QString();
}
bool AppSettings::hours24(const QString &user) {
    QFile f(hoursPath(user));
    return !f.fileName().isEmpty() && f.open(QIODevice::ReadOnly) && f.read(2) == "24";
}
void AppSettings::syncHours() const {
    const QString p = hoursPath(QString::fromUtf8(qgetenv("USER")));
    if (p.isEmpty() || !QFileInfo(QFileInfo(p).path()).isWritable()) return;
    if (QFileInfo::exists(p) && hours24(QString::fromUtf8(qgetenv("USER"))) == m_clock24) return;
    QFile::remove(p);
    QFile f(p);
    if (!f.open(QIODevice::WriteOnly)) return;
    f.write(m_clock24 ? "24\n" : "12\n"); f.close();
    QFile::setPermissions(p, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
}

static QString photoDir() {
    const QString t = qEnvironmentVariable("BC_FOTOS_DIR", QStringLiteral("/var/lib/bc-greeter"));
    if (QFileInfo(t).isDir()) return t;
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc";
}
// foto-<momento>-<usuario>.png: el nombre cambia con cada foto y la caché de imágenes nunca enseña la anterior
static QStringList photosOf(const QString &user) {
    static const QRegularExpression ok("^[a-z_][a-z0-9_-]{0,31}$");
    if (!ok.match(user).hasMatch()) return {};
    const QRegularExpression mine("^foto-\\d+-" + QRegularExpression::escape(user) + "\\.png$");
    QStringList l;
    for (const QString &f : QDir(photoDir()).entryList({"foto-*.png"}, QDir::Files, QDir::Name | QDir::Reversed))
        if (mine.match(f).hasMatch()) l << photoDir() + '/' + f;
    return l;
}
QString AppSettings::userPhoto(const QString &user) {
    const QStringList l = photosOf(user);
    return l.isEmpty() ? QString() : QUrl::fromLocalFile(l.first()).toString();
}
bool AppSettings::setUserPhoto(const QString &path) {
    const QString user = QString::fromUtf8(qgetenv("USER"));
    static const QRegularExpression ok("^[a-z_][a-z0-9_-]{0,31}$");
    if (!ok.match(user).hasMatch()) return false;
    const QStringList old = photosOf(user);
    if (!path.isEmpty()) {
        QImageReader r(path);
        r.setAutoTransform(true);
        const QSize full = r.size();
        // Fotos enormes: se leen ya reducidas
        if (full.isValid() && qMin(full.width(), full.height()) > 1024) r.setScaledSize(full.scaled(1024, 1024, Qt::KeepAspectRatioByExpanding));
        const QImage src = r.read();
        if (src.isNull()) return false;
        const int s = qMin(src.width(), src.height()), side = 512;
        QImage img = src.copy((src.width() - s) / 2, (src.height() - s) / 2, s, s).scaled(side, side, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        QImage out(side, side, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QBrush(img));
        p.drawEllipse(0, 0, side, side);
        p.end();
        QDir().mkpath(photoDir());
        const QString dst = QStringLiteral("%1/foto-%2-%3.png").arg(photoDir()).arg(QDateTime::currentMSecsSinceEpoch()).arg(user);
        if (!out.save(dst)) return false;
        QFile::setPermissions(dst, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
    }
    for (const QString &f : old) QFile::remove(f);
    emit photoChanged();
    return true;
}
void AppSettings::chooseUserPhoto(const QString &title) {
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus) {
        const QString l = QString::fromUtf8(p->readAllStandardOutput()).section('\n', 0, 0).trimmed();
        if (code == 0 && l.startsWith("file://")) setUserPhoto(QUrl(l).toLocalFile());
        p->deleteLater();
    });
    const QJsonObject req{{"mode", "open"}, {"title", title}, {"folder", QStandardPaths::writableLocation(QStandardPaths::PicturesLocation)},
                          {"filters", QJsonArray{QJsonObject{{"name", "JPG, PNG, WebP"}, {"globs", QJsonArray{"*.jpg", "*.jpeg", "*.png", "*.webp"}}}}}};
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}

void AppSettings::setHighlight(const QString &c) {
    static const QRegularExpression ok("^(#[0-9A-Fa-f]{6})?$");
    if (!ok.match(c).hasMatch() || c == m_highlight) return;
    m_highlight = c; store("resaltado", c);
}
void AppSettings::setDockPosition(const QString &p) {
    const QString v = (p == "left" || p == "right") ? p : QStringLiteral("bottom");
    if (v == m_dockPosition) return;
    m_dockPosition = v; store("dockPosicion", v);
}
void AppSettings::setMinimizeEffect(const QString &e) {
    const QString v = e == "escala" ? QStringLiteral("escala") : QStringLiteral("genio");
    if (v == m_minimizeEffect) return;
    m_minimizeEffect = v; store("efectoMinimizar", v);
}
void AppSettings::setLaunchpadFolders(const QString &j) {
    if (j == m_launchpadFolders) return;
    m_launchpadFolders = j; store("carpetasApps", j);
}
void AppSettings::setIconStyle(const QString &st) {
    const QString v = st == "tintado" ? st : QString();
    if (v == m_iconStyle) return;
    m_iconStyle = v; store("estiloIconos", v);
}
void AppSettings::setWidgetStyle(const QString &st) {
    const QString v = (st == "oscuro" || st == "traslucido" || st == "tintado") ? st : QString();
    if (v == m_widgetStyle) return;
    m_widgetStyle = v; store("estiloWidgets", v);
}

void AppSettings::setReduceTransparency(bool on) {
    reload(); if (on == m_solid) return; m_solid = on; QSettings("BC-OS", "bc-shell").setValue("transparenciaReducida", on); emit changed();
}
void AppSettings::setIncreaseContrast(bool on) {
    reload(); if (on == m_contrast) return; m_contrast = on; QSettings("BC-OS", "bc-shell").setValue("masContraste", on); emit changed();
}

void AppSettings::setLanguage(const QString &l) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    if (l == m_language) return;
    m_language = l;
    QSettings("BC-OS", "bc-shell").setValue("idioma", l);
    emit changed();
}

void AppSettings::setDesktopStyle(const QString &st) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    const QString s = (st == "win" || st == "minimal") ? st : "mac";
    if (s == m_style) return;
    m_style = s;
    QSettings("BC-OS", "bc-shell").setValue("estiloEscritorio", s);
    // Avisa al panel en caliente (bc-ctl habla con org.bcos.Shell por D-Bus)
    const QString ctl = QStandardPaths::findExecutable("bc-ctl");
    if (!ctl.isEmpty()) QProcess::startDetached(ctl, {"style", s});
    emit changed();
}

static void notifyPanel(const QString &key, const QString &value) {
    const QString ctl = QStandardPaths::findExecutable("bc-ctl");
    if (!ctl.isEmpty()) QProcess::startDetached(ctl, {"option", key, value});
}

void AppSettings::setWidgets(bool on) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    if (on == m_widgets) return;
    m_widgets = on;
    QSettings("BC-OS", "bc-shell").setValue("widgets", on);
    notifyPanel("widgets", on ? "1" : "0");
    emit changed();
}

void AppSettings::setMode(const QString &m) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    const QString v = (m == "relax" || m == "focus" || m == "night") ? m : QString();
    if (v == m_mode) return;
    m_mode = v;
    QSettings("BC-OS", "bc-shell").setValue("modo", v);
    notifyPanel("mode", v.isEmpty() ? "-" : v);
    emit changed();
}

void AppSettings::syncWallpaper() {
    const QString p = m_wallpaper.isEmpty() || !QFileInfo(m_wallpaper).isFile() ? QString() : m_wallpaper;
    // El compositor lo lee al arrancar de ~/.config/bc/wallpaper (sway: bc-wm-mode init); en caliente se avisa al panel
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc";
    QFile f(dir + "/wallpaper");
    const QByteArray line = p.toUtf8() + "\n";
    const bool same = f.open(QIODevice::ReadOnly) ? f.readAll() == line : p.isEmpty();
    f.close();
    if (!same) {
        QDir().mkpath(dir);
        if (p.isEmpty()) f.remove();      // sin archivo: el de serie (vacío, Hyprland no pondría ninguno)
        else if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) { f.write(line); f.close(); }
    }
    // El login (usuario «greeter», sin acceso a las carpetas personales) muestra el mismo fondo: copia legible en
    // /var/lib/bc-greeter (carpeta compartida con permisos 1777)
    static const QString gdir = qEnvironmentVariable("BC_FOTOS_DIR", QStringLiteral("/var/lib/bc-greeter"));
    if (!QFileInfo(gdir).isWritable()) return;
    const QString dst = gdir + QStringLiteral("/fondo-") + QString::fromUtf8(qgetenv("USER"));
    const QFileInfo a(p), b(dst);
    if (p.isEmpty()) { if (b.exists()) QFile::remove(dst); return; }
    if (b.exists() && b.size() == a.size() && b.lastModified() >= a.lastModified()) {
        QFile x(p), y(dst);   // mismo tamaño: se mira el principio (dos fondos distintos no empiezan igual)
        if (x.open(QIODevice::ReadOnly) && y.open(QIODevice::ReadOnly) && x.read(65536) == y.read(65536)) return;
    }
    QFile::remove(dst);
    QFile::copy(p, dst);
    QFile::setPermissions(dst, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ReadGroup | QFileDevice::ReadOther);
}

void AppSettings::setWallpaper(const QString &p) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    static const QRegularExpression bad(R"([\"\\\\;,$\n'`])");
    if (!p.isEmpty() && (p.contains(bad) || !QFileInfo(p).isFile())) return;
    if (p == m_wallpaper) return;
    m_wallpaper = p;
    QSettings("BC-OS", "bc-shell").setValue("fondo", p);
    syncWallpaper();
    notifyPanel("wallpaper", p.isEmpty() ? "-" : p);
    emit changed();
}

void AppSettings::setAccent(const QString &c) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    if (c == m_accent || !QColor::isValidColorName(c)) return;
    m_accent = c;
    { QSettings q("BC-OS", "bc-shell"); q.setValue("acento", c); q.sync(); }
    notifyPanel("accent", c);
    // Las apps Qt ajenas también toman el color de énfasis (qt6ct, lo escribe bc-appearance)
    const QString exe = QStandardPaths::findExecutable("bc-appearance");
    if (!exe.isEmpty()) QProcess::startDetached(exe, {m_appearance});
    emit changed();
}

void AppSettings::setWelcomed(bool on) {
    reload();   // otro proceso (panel o ajustes) pudo cambiarlo
    if (on == m_welcomed) return;
    m_welcomed = on;
    QSettings("BC-OS", "bc-shell").setValue("bienvenida", on);
    emit changed();
}
