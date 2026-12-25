#include "appindex.h"
#include "espera.h"
#include <QMutex>
#include <QMutexLocker>
#include <QFileInfo>
#include <QRegularExpression>
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <algorithm>
#include <cmath>

AppIndex::AppIndex(const QStringList &dirs, const QString &lang, QObject *parent) : QObject(parent), m_dirs(dirs), m_lang(lang) {
    // BC_APPS_DIRS (separadas por «:») sustituye a las carpetas estándar: capturas y pruebas reproducibles
    if (m_dirs.isEmpty() && !qEnvironmentVariable("BC_APPS_DIRS").isEmpty())
        m_dirs = qEnvironmentVariable("BC_APPS_DIRS").split(':', Qt::SkipEmptyParts);
    if (m_dirs.isEmpty()) {
        // también las apps de Flatpak (sistema y usuario): si no, no tenían nombre ni icono en el Dock
        const QString data = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
        m_dirs << "/usr/share/applications" << "/usr/local/share/applications" << "/var/lib/flatpak/exports/share/applications"
               << data + "/flatpak/exports/share/applications" << data + "/applications";
    }
    if (m_lang.isEmpty()) m_lang = qEnvironmentVariable("LANG", "es_ES").section('.', 0, 0);
    reload();
}

bool AppIndex::parseDesktop(const QString &text, const QString &lang, Entry &out) {
    bool inEntry = false, noDisplay = false, hidden = false, isApp = false;
    QString name, localized, exec, icon, comment, commentL;
    const QString l2 = lang.section('_', 0, 0);
    for (const QString &raw : text.split('\n')) {
        const QString line = raw.trimmed();
        if (line.startsWith('[')) { inEntry = line == "[Desktop Entry]"; continue; }
        if (!inEntry || line.isEmpty() || line.startsWith('#')) continue;
        const int eq = line.indexOf('=');
        if (eq < 0) continue;
        const QString k = line.left(eq).trimmed(), v = line.mid(eq + 1).trimmed();
        if (k == "Type") isApp = v == "Application";
        else if (k == "Name") name = v;
        else if (k == "Name[" + lang + "]" || (localized.isEmpty() && k == "Name[" + l2 + "]")) localized = v;
        else if (k == "Exec") exec = v;
        else if (k == "Icon") icon = v;
        else if (k == "Comment") comment = v;
        else if (k == "Comment[" + l2 + "]") commentL = v;
        else if (k == "NoDisplay") noDisplay = v == "true";
        else if (k == "Hidden") hidden = v == "true";
        else if (k == "Terminal") out.terminal = v == "true";
        else if (k == "Categories") out.category = categoryFor(v);
        else if (k == "StartupWMClass") out.wmClass = v;
    }
    if (!isApp || noDisplay || hidden || exec.isEmpty()) return false;
    out.name = localized.isEmpty() ? name : localized;
    if (out.name.isEmpty()) return false;
    out.exec = exec; out.icon = icon; out.comment = commentL.isEmpty() ? comment : commentL;
    return true;
}

QStringList AppIndex::commandFor(const QString &exec, bool terminal) {
    static const QRegularExpression codes("%[fFuUdDnNickvm]");
    QString e = exec;
    e.replace("%%", "\x01");
    e.remove(codes);
    e.replace("\x01", "%");
    QStringList args = QProcess::splitCommand(e.simplified());
    if (terminal && !args.isEmpty()) args = QStringList{"bc-terminal", "-e"} + args;
    return args;
}

void AppIndex::reload() {
    clearIconCache();   // apps nuevas o desinstaladas: sus iconos pueden haber cambiado
    m_entries.clear();
    QHash<QString, Entry> byId;
    for (const QString &dir : m_dirs) {
        const QDir d(dir);
        for (const QString &f : d.entryList({"*.desktop"}, QDir::Files)) {
            QFile file(d.filePath(f));
            if (!file.open(QIODevice::ReadOnly)) continue;
            if (isHiddenId(f)) continue;
            Entry e;
            if (!parseDesktop(QString::fromUtf8(file.readAll()), m_lang, e)) { byId.remove(f); continue; }
            e.id = f;
            e.flatpak = dir.contains(QLatin1String("/flatpak/"));   // se puede borrar desde Aplicaciones (como las de la App Store)
            byId.insert(f, e);  // la ruta posterior (usuario) pisa a la del sistema
        }
    }
    m_entries = byId.values();
    std::sort(m_entries.begin(), m_entries.end(), [](const Entry &a, const Entry &b) { return a.name.compare(b.name, Qt::CaseInsensitive) < 0; });
    emit changed();
}

bool AppIndex::isHiddenId(const QString &id) {
    // Herramientas de desarrollo y variantes técnicas que no deben aparecer en el lanzador del usuario.
    static const QStringList prefixes{"cmake", "assistant", "designer", "linguist", "qdbusviewer", "qv4l", "foot-server", "footclient",
                                      "foot.desktop", "Alacritty", "com.mitchellh.ghostty", "avahi", "bssh", "bvnc", "qt6ct", "qtcreator", "org.freedesktop.IBus", "nm-"};
    for (const QString &p : prefixes) if (id.startsWith(p)) return true;
    return false;
}

// Caché de rutas de iconos: cada búsqueda sin caché son hasta ~100 consultas al disco (tamaños × formatos × temas)
// en el hilo de la interfaz; se repetía en cada tecla de Spotlight/Launchpad y en cada fila de Archivos.
static QMutex s_iconMutex;
static QHash<QString, QString> s_iconCache;
void AppIndex::clearIconCache() { QMutexLocker l(&s_iconMutex); s_iconCache.clear(); }
QString AppIndex::resolveIcon(const QString &name, const QStringList &rootsIn) {
    if (name.isEmpty()) return {};
    const QString key = rootsIn.isEmpty() ? name : name + QChar(1) + rootsIn.join(QChar(2));
    {
        QMutexLocker l(&s_iconMutex);
        const auto it = s_iconCache.constFind(key);
        if (it != s_iconCache.constEnd()) return it.value();
    }
    const QString found = resolveIconUncached(name, rootsIn);
    QMutexLocker l(&s_iconMutex);
    if (s_iconCache.size() > 4000) s_iconCache.clear();
    s_iconCache.insert(key, found);
    return found;
}
QString AppIndex::resolveIconUncached(const QString &name, const QStringList &rootsIn) {
    if (name.startsWith('/')) return QFileInfo(name).isFile() ? name : QString();
    static const QRegularExpression ok("^[A-Za-z0-9._+-]+$");
    if (!ok.match(name).hasMatch()) return {};   // nada de «..» ni separadores
    QStringList roots = rootsIn;
    static const QString theme = qEnvironmentVariable("BC_ICON_THEME_DIR", "/usr/share/icons/MacOS-Like-Dark");
    if (roots.isEmpty()) {
        roots = {theme + "/apps/scalable", "/usr/share/icons/Qogir/scalable/apps"};
        // hicolor del sistema, del usuario y de Flatpak, de mayor a menor (las apps de terceros suelen traer solo PNG)
        const QString home = QDir::homePath();
        for (const QString &base : {QStringLiteral("/usr/share/icons/hicolor"), home + "/.local/share/icons/hicolor",
                                    QStringLiteral("/var/lib/flatpak/exports/share/icons/hicolor"), home + "/.local/share/flatpak/exports/share/icons/hicolor"})
            for (const char *sz : {"scalable", "1024x1024", "512x512", "256x256", "192x192", "128x128", "96x96", "64x64", "48x48", "32x32", "24x24", "16x16"})
                roots << base + '/' + QLatin1String(sz) + "/apps";
        roots << home + "/.local/share/icons" << "/usr/share/pixmaps";
    }
    for (const QString &r : roots)
        for (const char *ext : {".svg", ".svgz", ".png"}) {
            const QString p = r + '/' + name + ext;
            if (QFileInfo(p).isFile()) return p;
        }
    return {};
}

QVariantMap AppIndex::toMap(const Entry &e) {
    return {{"id", e.id}, {"name", e.name}, {"icon", e.icon}, {"comment", e.comment}, {"iconPath", resolveIcon(e.icon)}, {"category", e.category}, {"flatpak", e.flatpak}};
}

QString AppIndex::usagePath() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/bc/uso-apps.json"); }

static QJsonObject readUsage(const QString &path) {
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object() : QJsonObject();
}
// Peso de una app: cada apertura vale 1 y pierde la mitad cada semana sin usarla
static double weightNow(const QJsonObject &o, double now) { return o["n"].toDouble() * std::pow(0.5, qMax(0.0, now - o["t"].toDouble()) / (7 * 86400.0)); }

void AppIndex::noteUse(const QString &id) {
    if (std::none_of(m_entries.cbegin(), m_entries.cend(), [&](const Entry &e) { return e.id == id; })) return;
    const QString path = usagePath();
    QJsonObject u = readUsage(path);
    const double now = QDateTime::currentSecsSinceEpoch();
    if (now - u[id].toObject()["t"].toDouble() < 4) return;   // la misma apertura, vista al lanzarla y al aparecer su ventana
    u[id] = QJsonObject{{"n", weightNow(u[id].toObject(), now) + 1}, {"t", now}};
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(u).toJson(QJsonDocument::Compact)); f.commit(); }
}

QVariantList AppIndex::suggestions(int n) const {
    const QJsonObject u = readUsage(usagePath());
    const double now = QDateTime::currentSecsSinceEpoch();
    // Sin uso todavía: las de siempre, en este orden
    static const QStringList first{"firefox.desktop", "bc-files.desktop", "bc-store.desktop", "bc-music.desktop", "bc-terminal.desktop", "bc-calendar.desktop", "bc-notes.desktop"};
    struct W { double w; const Entry *e; };
    QList<W> l;
    for (const Entry &e : m_entries) {
        double w = u.contains(e.id) ? weightNow(u[e.id].toObject(), now) : 0;
        const int i = first.indexOf(e.id);
        if (i >= 0) w += 0.01 * (first.size() - i) / first.size();
        if (w > 1e-6) l.append({w, &e});
    }
    std::stable_sort(l.begin(), l.end(), [](const W &a, const W &b) { return a.w > b.w; });
    QVariantList out;
    for (const W &x : l) { if (out.size() >= n) break; out.append(toMap(*x.e)); }
    return out;
}

QVariantList AppIndex::search(const QString &query) const {
    const QString q = query.trimmed();
    QVariantList out;
    struct Scored { int score; const Entry *e; };
    QList<Scored> hits;
    for (const Entry &e : m_entries) {
        int s = 0;
        if (q.isEmpty()) s = 1;
        else if (e.name.startsWith(q, Qt::CaseInsensitive)) s = 100;
        else if (e.name.contains(" " + q, Qt::CaseInsensitive)) s = 70;
        else if (e.name.contains(q, Qt::CaseInsensitive)) s = 50;
        else if (e.comment.contains(q, Qt::CaseInsensitive) || e.exec.contains(q, Qt::CaseInsensitive)) s = 20;
        if (s > 0) hits.append({s, &e});
    }
    std::stable_sort(hits.begin(), hits.end(), [](const Scored &a, const Scored &b) { return a.score > b.score; });
    for (const Scored &h : hits)
        out.append(toMap(*h.e));
    return out;
}

bool AppIndex::launch(const QString &id) {
    for (const Entry &e : m_entries) {
        if (e.id != id) continue;
        const QStringList a = commandFor(e.exec, e.terminal);
        if (a.isEmpty()) return false;
        // Las apps de BC las abre el proceso que ya estaba preparado, si lo hay
        const QStringList bc = AppPool::parse(a);
        if (!bc.isEmpty() && AppPool::instance()->open(bc[0], bc[1]) > 0) { noteUse(id); return true; }
        const QString exe = QStandardPaths::findExecutable(a.first());
        const bool ok = QProcess::startDetached(exe.isEmpty() ? a.first() : exe, a.mid(1));
        if (ok) noteUse(id);
        return ok;
    }
    return false;
}

QVariantMap AppIndex::infoFor(const QString &appId) const {
    if (appId.isEmpty()) return {};
    QString a = appId.toLower();
    if (a.endsWith(QLatin1String(".desktop"))) a.chop(8);   // «app:bc-restore.desktop» del Dock salía con el icono genérico
    // Las terminales reales (ocultas en el lanzador) se presentan como «Terminal» de BC
    if (a == "com.mitchellh.ghostty" || a == "alacritty" || a == "foot") a = "bc-terminal";
    auto info = [](const Entry &e) { return QVariantMap{{"id", e.id}, {"name", e.name}, {"icon", e.icon}, {"iconPath", resolveIcon(e.icon)}, {"category", e.category}}; };
    // 1) coincidencias exactas: StartupWMClass (Electron, Chrome…), nombre del .desktop SIN extensión (antes se comparaba
    //    con «.desktop» incluido y apps como Claude o VS Code salían sin icono ni nombre), ID inverso y programa
    for (const Entry &e : m_entries) {
        const QString id = e.id.toLower().chopped(e.id.endsWith(".desktop") ? 8 : 0);
        const QString prog = commandFor(e.exec, false).value(0).section('/', -1).toLower();
        if (e.wmClass.toLower() == a || id == a || id.endsWith("." + a) || a.endsWith("." + id) || prog == a) return info(e);
    }
    // 2) aproximadas: «claude» ↔ «claude-desktop», «code» ↔ «visual-studio-code», nombre visible igual al app_id
    for (const Entry &e : m_entries) {
        const QString id = e.id.toLower().chopped(e.id.endsWith(".desktop") ? 8 : 0);
        const QString prog = commandFor(e.exec, false).value(0).section('/', -1).toLower();
        if (e.name.toLower() == a || id.startsWith(a + "-") || id.endsWith("-" + a) || prog.startsWith(a + "-") || a.startsWith(id + "-"))
            return info(e);
    }
    return {};
}

QString AppIndex::categoryFor(const QString &cats) {
    const QStringList c = cats.split(';', Qt::SkipEmptyParts);
    auto has = [&](std::initializer_list<const char *> l) { for (const char *x : l) if (c.contains(QLatin1String(x))) return true; return false; };
    if (has({"Game"})) return "juegos";
    if (has({"Development", "IDE", "WebDevelopment"})) return "desarrollo";
    if (has({"Chat", "InstantMessaging", "VideoConference", "Telephony", "IRCClient"})) return "social";
    if (has({"Graphics", "Photography", "AudioVideoEditing", "Midi", "Mixer", "Sequencer", "Recorder", "2DGraphics", "3DGraphics"})) return "creatividad";
    if (has({"AudioVideo", "Audio", "Video", "Player", "Music", "TV"})) return "entretenimiento";
    if (has({"Education", "Science", "News", "Dictionary", "Literature", "Documentation", "Feed"})) return "informacion";
    if (has({"Office", "Calendar", "TextEditor", "WordProcessor", "Spreadsheet", "Email", "ProjectManagement", "Finance", "WebBrowser"})) return "productividad";
    return "utilidades";
}
