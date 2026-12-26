#include "pointer.h"
#include "swaycontrol.h"
#include <utility>
#include <QMetaMethod>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QRegularExpression>
#include <QLocalSocket>
#include <QFileInfo>
#include <QProcess>
#include <QTimer>
#include <memory>
#include <cstring>
#include "usablearea.h"

namespace {
void walk(const QJsonObject &n, bool inScratch, QVariantList &out, const QString &ws = QString(), const QString &outName = QString(), const QRect &area = QRect()) {
    const QString type = n.value("type").toString();
    const QJsonArray kids = n.value("nodes").toArray(), fkids = n.value("floating_nodes").toArray();
    const bool leaf = kids.isEmpty() && fkids.isEmpty();
    if ((type == "con" || type == "floating_con") && leaf && n.value("pid").toInt() > 0) {
        QString app = n.value("app_id").toString();
        if (app.isEmpty()) app = n.value("window_properties").toObject().value("class").toString();
        // deco_rect es relativo al contenedor padre; rect es absoluto pero (como en i3) empieza DEBAJO de la barra de título
        const QJsonObject deco = n.value("deco_rect").toObject(), rect = n.value("rect").toObject();
        const QJsonArray menu = n.value("bc_menu").toArray();       // dónde publica sus menús (sway de BC); y su número de ventana X11
        out.append(QVariantMap{{"id", n.value("id").toInt()}, {"appId", app}, {"title", n.value("name").toString()},
                               {"menuAt", menu.size() == 2 ? menu[0].toString() + ' ' + menu[1].toString() : QString()}, {"xid", n.value("window").toVariant().toUInt()},
                               {"focused", n.value("focused").toBool()}, {"floating", type == "floating_con"},
                               {"minimized", inScratch}, {"pid", n.value("pid").toInt()},
                               {"fullscreen", n.value("fullscreen_mode").toInt() > 0},
                               // barra de título dibujada por sway (x, y, ancho, alto): ahí se colocan los botones de la ventana
                               {"decoX", rect.value("x").toInt()}, {"decoY", rect.value("y").toInt() - deco.value("height").toInt()},
                               {"decoW", deco.value("width").toInt()}, {"decoH", deco.value("height").toInt()},
                               {"workspace", ws}, {"output", outName}, {"area", area},
                               {"handle", n.value("foreign_toplevel_identifier").toString()},   // sway ≥ 1.11: para capturar solo esta ventana
                               {"rectW", rect.value("width").toInt()}, {"rectH", rect.value("height").toInt() + deco.value("height").toInt()}});
        return;
    }
    const bool scratch = inScratch || (type == "workspace" && n.value("name").toString() == "__i3_scratch");
    const QString w = type == "workspace" ? n.value("name").toString() : ws;
    const QString o = type == "output" ? n.value("name").toString() : outName;
    const QRect a = scratch ? QRect() : type == "workspace" ? jsonRect(n.value("rect")) : area;
    for (const QJsonValue &v : kids) walk(v.toObject(), scratch, out, w, o, a);
    for (const QJsonValue &v : fkids) walk(v.toObject(), scratch, out, w, o, a);
}
}  // namespace

QString SwayControl::modeFilePath() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/layout-mode";
}

SwayControl::SwayControl(QObject *parent) : QObject(parent) {
    connect(&m_ipc, &QLocalSocket::readyRead, this, [this] { m_ipc.readAll(); });     // las respuestas no se guardan: se tiran
    // Hyprland (animaciones fluidas con GPU) o sway (por software): misma interfaz para el QML
    m_hypr = !qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE").isEmpty();
    m_frames = !m_hypr && qEnvironmentVariable("BC_SWAY") == QLatin1String("1");
    m_exe = QStandardPaths::findExecutable(m_hypr ? "hyprctl" : "swaymsg");
    m_available = !m_exe.isEmpty() && (m_hypr || !qEnvironmentVariable("SWAYSOCK").isEmpty());
    readMode();
    const QString dir = QFileInfo(modeFilePath()).absolutePath();
    QDir().mkpath(dir);
    m_watch.addPath(dir);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { readMode(); });
    connect(&m_watch, &QFileSystemWatcher::fileChanged, this, [this] { readMode(); });
    if (!m_available) return;
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(80);
    connect(&m_debounce, &QTimer::timeout, this, &SwayControl::refresh);
    m_slow.setSingleShot(true);
    m_slow.setInterval(500);
    connect(&m_slow, &QTimer::timeout, this, &SwayControl::refresh);
    m_poll.setInterval(10000);
    connect(&m_poll, &QTimer::timeout, this, [this] { m_poll.interval() >= 10000 ? refresh() : followChrome(); });
    m_poll.start();
    if (m_hypr) { hyprConnect(); QTimer::singleShot(300, this, &SwayControl::refresh); return; }
    m_events.setProcessChannelMode(QProcess::SeparateChannels);
    connect(&m_events, &QProcess::readyReadStandardOutput, this, [this] {
        const QByteArray d = m_events.readAllStandardOutput();
        // sway: {"change": "urgent", "container": {"urgent": true, "app_id": …}}
        bool news = false;
        for (const QByteArray &line : d.split('\n')) {
            // Atajos: solo interesa Control pulsado solo (dictado); no cambian ninguna ventana, así que no hay que releerlas
            if (line.contains("\"binding\"")) { if (line.contains("nop bc-control")) emit controlTapped(); continue; }
            if (int id = 0; m_frames && line.contains("\"bc-")) if (const QString b = frameButton(line, &id); !b.isEmpty()) { emit framePressed(id, b); continue; }
            news = news || !line.trimmed().isEmpty();
            const bool born = line.contains("\"new\"");
            if (!line.contains("\"change\"") || (!born && !line.contains("urgent"))) continue;
            const QJsonObject ev = QJsonDocument::fromJson(line).object();
            if (born && ev.value("change").toString() == "new") {
                const QJsonObject c = ev.value("container").toObject(); const QString id = c.value("app_id").toString();
                emit opening(c.value("id").toInt(), id.isEmpty() ? c.value("window_properties").toObject().value("class").toString() : id);
            }
            if (ev.value("change").toString() != "urgent") continue;
            const QJsonObject c = ev.value("container").toObject();
            if (c.value("urgent").toBool() && !c.value("focused").toBool()) {
                const QString id = c.value("app_id").toString();
                emit attention(id.isEmpty() ? c.value("window_properties").toObject().value("class").toString() : id);
            }
        }
        if (news) m_debounce.start();
    });
    connect(&m_events, &QProcess::finished, this, [this] {
        QTimer::singleShot(2000, this, [this] { m_events.start(m_exe, {"-t", "subscribe", "-m", "-r", "[\"window\",\"workspace\",\"input\",\"binding\"]"}); });
    });
    m_events.start(m_exe, {"-t", "subscribe", "-m", "-r", "[\"window\",\"workspace\",\"input\",\"binding\"]"});
    QTimer::singleShot(300, this, &SwayControl::refresh);
}

void SwayControl::readMode() {
    QFile f(modeFilePath());
    bool t = false;
    if (f.open(QIODevice::ReadOnly)) t = QString::fromUtf8(f.readAll()).trimmed() == "tiling";
    if (QFileInfo::exists(modeFilePath())) m_watch.addPath(modeFilePath());
    if (t != m_tiling) { m_tiling = t; emit tilingChanged(); }
}

QVariantList SwayControl::parseTree(const QByteArray &json) {
    QVariantList out;
    const QJsonObject root = QJsonDocument::fromJson(json).object();
    if (root.isEmpty()) return out;
    walk(root, false, out);
    return out;
}

// Un evento que llega mientras se consulta el árbol no se pierde: se repite la consulta al acabar (antes el estado
// quedaba viejo hasta el sondeo de 10 s: ventanas que no aparecían en el Dock o foco equivocado)
void SwayControl::doneRefresh() {
    m_busy = false;
    if (m_dirty) { m_dirty = false; m_debounce.start(); }
}
void SwayControl::fresh(const QJSValue &cb) {
    m_fresh << cb;
    if (m_available) refresh(); else runFresh();
}

void SwayControl::runFresh() {
    if (m_dirty) return;      // hay otra petición en camino, más reciente
    const QList<QJSValue> l = std::exchange(m_fresh, {});
    for (QJSValue cb : l) {
        const QJSValue r = cb.call();
        if (r.isError()) qWarning("Sway.fresh: %s", qPrintable(r.toString()));   // si no, el fallo se perdía en silencio
    }
}

void SwayControl::refresh() {
    m_slow.stop();
    if (m_busy) { m_dirty = true; return; }
    if (m_hypr) { refreshHypr(); return; }
    if (!m_available) return;
    m_busy = true;
    query("get_tree", [this](const QByteArray &tree) {
        doneRefresh();
        applyTree(tree);
        runFresh();
    });
    query("get_workspaces", [this](const QByteArray &j) {
        if (j.isEmpty()) return;
        const QVariantList ws = parseWorkspaces(j);
        if (ws != m_workspaces) { m_workspaces = ws; emit workspacesChanged(); }
    });
    if (++m_inputTick % 6 == 1) query("get_inputs", [this](const QByteArray &j) {
        if (j.isEmpty()) return;
        const QString l = parseLayout(j);
        if (l != m_layout) { m_layout = l; emit layoutChanged(); }
    });
}

QString SwayControl::frameButton(const QByteArray &event, int *id) {
    const QJsonObject ev = QJsonDocument::fromJson(event).object();
    const QString c = ev.value("change").toString();
    static const QStringList known{"bc-minimize", "bc-zoom", "bc-tile", "bc-tile-near", "bc-tile-out"};
    if (!known.contains(c)) return {};
    *id = ev.value("container").toObject().value("id").toInt();
    return c.mid(3);
}

void SwayControl::followChrome() {
    if (m_busy) return;
    m_busy = true;
    query("get_tree", [this](const QByteArray &tree) { doneRefresh(); applyTree(tree); });
}
void SwayControl::applyTree(const QByteArray &tree) {
    if (tree.isEmpty()) return;
    const QVariantList w = adoptDialogs(markHidden(parseTree(tree), m_hidden), m_owners, m_lastFront);
    QVariantList chrome;
    for (const QVariant &v : w) {
        const QVariantMap m = v.toMap();
        if (m.value("minimized").toBool() || m.value("fullscreen").toBool() || m.value("decoH").toInt() <= 0) continue;
        if (m_frames || m.value("appId").toString().startsWith("bc-")) continue;   // las apps de BC llevan su propio semáforo; las demás, el del sway de BC
        chrome.append(QVariantMap{{"id", m.value("id")}, {"x", m.value("decoX")}, {"y", m.value("decoY")}, {"w", m.value("decoW")}, {"h", m.value("decoH")},
                                  {"rw", m.value("rectW")}, {"rh", m.value("rectH")}, {"focused", m.value("focused")}});
    }
    const bool moved = chrome != m_chrome;
    if (moved) { m_chrome = chrome; m_moved.start(); emit chromeChanged(); }
    // sway no avisa mientras se arrastra una ventana, y para arrastrarla hay que pulsarla (queda activa). Así que solo se
    // mira la posición si la activa es una ventana ajena con barra de título: cada medio segundo y, en cuanto se mueve,
    // al ritmo de la pantalla para que los botones vayan pegados a ella. En el resto de casos bastan los avisos.
    bool own = false;
    for (const QVariant &v : std::as_const(m_chrome)) own = own || v.toMap().value("focused").toBool();
    const int every = !own ? 10000 : m_moved.isValid() && m_moved.elapsed() < 700 ? 24 : 500;
    if (m_poll.interval() != every) m_poll.setInterval(every);
    setWindows(w);
}
// La lista de ventanas ha cambiado (sway o Hyprland): apps abiertas y la de delante. Un diálogo cuenta como su app
void SwayControl::setWindows(const QVariantList &w) {
    QStringList ids;
    int fid = -1;
    QString fapp, ftitle;
    for (const QVariant &v : w) {
        const QVariantMap m = v.toMap();
        const bool dialog = m.value("dialog").toBool();
        const QString app = m.value(dialog ? "owner" : "appId").toString();
        if (!dialog) ids << app;
        if (!m.value("focused").toBool() || m.value("minimized").toBool()) continue;
        fid = m.value("id").toInt(); fapp = app; ftitle = m.value("title").toString();
        if (!dialog) m_lastFront = fid;
    }
    if (w == m_windows && fid == m_focusedId) return;
    m_windows = w; m_appIds = ids; m_focusedId = fid; m_focusedApp = fapp; m_focusedTitle = ftitle;
    emit windowsChanged();
}
// El diálogo de Abrir y Guardar es otro proceso (bc-chooser), pero para quien lo usa es de la app que lo ha pedido: la que
// estaba delante al salir. Lleva «dialog» y el identificador y el proceso de su app; si no se sabe cuál es, vacíos
QVariantList SwayControl::adoptDialogs(const QVariantList &windows, QHash<int, int> &owners, int front) {
    QVariantList out;
    QHash<int, int> now;
    for (const QVariant &v : windows) {
        QVariantMap m = v.toMap();
        if (m.value("appId").toString() == QLatin1String("bc-chooser")) {
            const int id = m.value("id").toInt(), own = owners.value(id, front);
            now.insert(id, own);
            m["dialog"] = true; m["owner"] = QString(); m["ownerPid"] = 0;
            for (const QVariant &o : windows) if (const QVariantMap a = o.toMap(); a.value("id").toInt() == own) { m["owner"] = a.value("appId"); m["ownerPid"] = a.value("pid"); }
        }
        out.append(m);
    }
    owners = now;
    return out;
}

// Consulta a sway por su socket IPC (sin lanzar swaymsg: cada proceso duplicaba el panel en el hilo de la interfaz y
// con ventanas externas abiertas se consultaba cada 600 ms). Si no hay socket, swaymsg. Sin respuesta: done(vacío).
void SwayControl::query(const QString &type, std::function<void(const QByteArray &)> done) {
    static const QHash<QString, quint32> types{{"get_workspaces", 1}, {"get_tree", 4}, {"get_inputs", 100}};
    const QString sock = qEnvironmentVariable("SWAYSOCK");
    if (sock.isEmpty() || !types.contains(type)) {
        auto *q = new QProcess(this);
        connect(q, &QProcess::finished, this, [q, done](int code) { done(code == 0 ? q->readAllStandardOutput() : QByteArray()); q->deleteLater(); });
        connect(q, &QProcess::errorOccurred, q, [q, done](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { done({}); q->deleteLater(); } });
        q->start(m_exe, {"-t", type, "-r"});
        return;
    }
    auto *s = new QLocalSocket(this);
    auto buf = std::make_shared<QByteArray>();
    auto fired = std::make_shared<bool>(false);
    auto finish = [s, done, fired](const QByteArray &payload) {
        if (*fired) return;
        *fired = true;
        s->disconnect();
        s->abort();
        s->deleteLater();
        done(payload);
    };
    const quint32 t = types.value(type);
    connect(s, &QLocalSocket::connected, s, [s, t] {
        QByteArray msg("i3-ipc");
        const quint32 len = 0;
        msg.append(reinterpret_cast<const char *>(&len), 4).append(reinterpret_cast<const char *>(&t), 4);
        s->write(msg);
        s->flush();
    });
    connect(s, &QLocalSocket::readyRead, s, [s, buf, finish] {
        *buf += s->readAll();
        if (buf->size() < 14) return;
        quint32 len;
        memcpy(&len, buf->constData() + 6, 4);
        if (buf->size() >= 14 + int(len)) finish(buf->mid(14, len));
    });
    connect(s, &QLocalSocket::errorOccurred, s, [finish](QLocalSocket::LocalSocketError) { finish({}); });
    QTimer::singleShot(5000, s, [finish] { finish({}); });
    s->connectToServer(sock);
}

QVariantList SwayControl::parseWorkspaces(const QByteArray &json) {
    QVariantList out;
    for (const QJsonValue &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject();
        const QJsonObject r = o.value("rect").toObject();
        out.append(QVariantMap{{"num", o.value("num").toInt()}, {"name", o.value("name").toString()}, {"focused", o.value("focused").toBool()},
                               {"visible", o.value("visible").toBool()}, {"output", o.value("output").toString()},
                               {"x", r.value("x").toInt()}, {"y", r.value("y").toInt()}, {"w", r.value("width").toInt()}, {"h", r.value("height").toInt()}});
    }
    return out;
}

// Fuente de entrada activa en abreviatura de dos letras («ES», «EN»…) como en la barra de macOS
QString SwayControl::parseLayout(const QByteArray &json) {
    for (const QJsonValue &v : QJsonDocument::fromJson(json).array()) {
        const QJsonObject o = v.toObject();
        if (o.value("type").toString() != "keyboard") continue;
        const QString name = o.value("xkb_active_layout_name").toString();
        if (name.isEmpty()) continue;
        static const QMap<QString, QString> map{{"Spanish", "ES"}, {"English", "EN"}, {"French", "FR"}, {"German", "DE"},
                                                 {"Portuguese", "PT"}, {"Italian", "IT"}, {"Catalan", "CA"}};
        for (auto it = map.cbegin(); it != map.cend(); ++it) if (name.startsWith(it.key())) return it.value();
        return name.left(2).toUpper();
    }
    return QString();
}

void SwayControl::switchWorkspace(const QString &name) { command("workspace \"" + QString(name).remove('"') + "\""); }
void SwayControl::moveToWorkspace(int id, const QString &name) { command(QString("[con_id=%1] move container to workspace \"%2\"").arg(id).arg(QString(name).remove('"'))); }

bool SwayControl::sendIpc(const QString &cmd) {
    const QString sock = qEnvironmentVariable("SWAYSOCK");
    if (sock.isEmpty()) return false;
    if (m_ipc.state() != QLocalSocket::ConnectedState) {
        m_ipc.connectToServer(sock);
        if (!m_ipc.waitForConnected(150)) return false;
    }
    const QByteArray payload = cmd.toUtf8();
    QByteArray msg("i3-ipc");
    const quint32 len = quint32(payload.size()), type = 0;   // RUN_COMMAND
    msg.append(reinterpret_cast<const char *>(&len), 4);
    msg.append(reinterpret_cast<const char *>(&type), 4);
    msg.append(payload);
    return m_ipc.write(msg) == msg.size() && m_ipc.flush();
}

void SwayControl::command(const QString &cmd) {
    if (!m_available) return;
    if (m_hypr) {
        const QStringList d = translateToHyprland(cmd, m_addr, m_activeWs);
        if (!d.isEmpty()) hyprEval(d.join("; "));
        m_debounce.start();
        return;
    }
    if (!sendIpc(cmd)) QProcess::startDetached(m_exe, {cmd});
    m_debounce.start();
}

void SwayControl::focusWindow(int id) { command(QString("[con_id=%1] focus").arg(id)); }
void SwayControl::closeWindow(int id) { command(QString("[con_id=%1] kill").arg(id)); }
QRectF SwayControl::frameOf(const QVariantMap &w, qreal screenWidth) const {
    const QString app = w.value("appId").toString();
    const qreal W = w.value("rectW").toDouble(), H = w.value("rectH").toDouble();
    // 32 px (AppWindow.qml, «sh») y 18 la Terminal (kShadow); ninguno en Hyprland ni con la ventana ampliada
    const QRectF a = w.value("area").toRectF();
    // Con «Rellenar» también pasa del ancho de la pantalla, por la sombra: ampliada es la que ocupa el sitio exacto
    const bool zoomed = a.width() > 0 ? qAbs(W - a.width()) <= 2 && qAbs(w.value("decoX").toDouble() - a.x()) <= 2 : qAbs(W - screenWidth) <= 2;
    const qreal m = !app.startsWith("bc-") || m_hypr || w.value("fullscreen").toBool() ? 0
                  : app == "bc-terminal" ? 18 : !tiling() && zoomed ? 0 : 32;
    return QRectF(w.value("decoX").toDouble() + m, w.value("decoY").toDouble() + m, qMax(1.0, W - 2 * m), qMax(1.0, H - 2 * m));
}
// Menú del botón verde: dónde va la ventana dentro de `a` (la zona entre la barra y el Dock), con `g` de aire
QRect SwayControl::tileRect(const QString &how, const QRectF &a, qreal g) {
    const qreal W = a.width(), H = a.height();
    const QRectF r = how == "left" ? QRectF(g, g, W / 2 - 1.5 * g, H - 2 * g) : how == "right" ? QRectF(W / 2 + 0.5 * g, g, W / 2 - 1.5 * g, H - 2 * g)
                   : how == "fill" ? QRectF(g, g, W - 2 * g, H - 2 * g)
                   : how == "top" ? QRectF(g, g, W - 2 * g, H / 2 - 1.5 * g) : how == "bottom" ? QRectF(g, H / 2 + 0.5 * g, W - 2 * g, H / 2 - 1.5 * g)
                   : how == "leftq" ? QRectF(g, g, W / 3 - 1.5 * g, H - 2 * g) : how == "rightq" ? QRectF(W / 3 + 0.5 * g, g, W * 2 / 3 - 1.5 * g, H - 2 * g)
                   : QRectF(W * 0.15, H * 0.1, W * 0.7, H * 0.8);
    return r.translated(a.topLeft()).toRect();
}
QString SwayControl::geom(const QRectF &r) {
    return QStringLiteral("%1,%2 %3x%4").arg(qRound(r.x())).arg(qRound(r.y())).arg(qRound(r.width())).arg(qRound(r.height()));
}
// Ocultar y mostrar: el sway de BC lo hace con un fundido; Hyprland ya anima el cambio
QVariantList SwayControl::markHidden(const QVariantList &windows, QHash<int, bool> &hidden) {
    QVariantList out;
    QHash<int, bool> now;
    for (const QVariant &v : windows) {
        QVariantMap m = v.toMap();
        const int id = m.value("id").toInt();
        const bool away = m.value("minimized").toBool(), asked = hidden.contains(id);
        if (asked && (away || !hidden.value(id))) now.insert(id, away);     // guardada, o pedida y aún a la vista
        m["hidden"] = asked && away;
        out.append(m);
    }
    hidden = now;
    return out;
}

void SwayControl::hideWindow(int id) { m_hidden.insert(id, false); command(QString("[con_id=%1] %2move scratchpad").arg(id).arg(m_frames ? "bc_fade out, " : "")); }
void SwayControl::showWindow(int id) { command(QString("[con_id=%1] scratchpad show%2").arg(id).arg(m_frames ? ", bc_fade in" : "")); }
void SwayControl::minimizeWindow(int id) { command(QString("[con_id=%1] move scratchpad").arg(id)); }
void SwayControl::toggleFullscreen(int id) { command(QString("[con_id=%1] fullscreen toggle").arg(id)); }

// Pulsar el icono de una app: primero sus ventanas a la vista; si se ocultó con ⌘H, vuelven todas las que se ocultaron; si
// solo quedan minimizadas, se restaura la última con el genio (lo hace el panel, que escucha restoreAsked)
bool SwayControl::focusApp(const QString &appId, int pid) {
    int away = -1;
    QList<int> hidden;
    for (const QVariant &v : m_windows) {
        const QVariantMap m = v.toMap();
        if (m.value("appId").toString() != appId || (pid > 0 && m.value("pid").toInt() != pid)) continue;
        const int id = m.value("id").toInt();
        if (!m.value("minimized").toBool()) { focusWindow(id); return true; }
        if (m.value("hidden").toBool()) hidden << id; else away = id;
    }
    if (!hidden.isEmpty()) { for (const int id : std::as_const(hidden)) showWindow(id); return true; }
    if (away < 0) return false;
    if (isSignalConnected(QMetaMethod::fromSignal(&SwayControl::restoreAsked))) emit restoreAsked(away);
    else command(QString("[con_id=%1] scratchpad show").arg(away));
    return true;
}

void SwayControl::toggleTiling() {
    QProcess::startDetached(QStandardPaths::findExecutable("bc-wm-mode").isEmpty() ? QStringLiteral("bc-wm-mode") : QStandardPaths::findExecutable("bc-wm-mode"), {"toggle"});
}

void SwayControl::setTiling(bool on) {
    const QString exe = QStandardPaths::findExecutable("bc-wm-mode");
    QProcess::startDetached(exe.isEmpty() ? QStringLiteral("bc-wm-mode") : exe, {on ? "tiling" : "floating"});
}

// ---------------------------------------------------------------------------------------------
// Hyprland
void SwayControl::hyprConnect() {
    const QString sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    QString rt = qEnvironmentVariable("XDG_RUNTIME_DIR");
    QString path = rt + "/hypr/" + sig + "/.socket2.sock";
    if (!QFileInfo::exists(path)) path = "/tmp/hypr/" + sig + "/.socket2.sock";
    m_hyprReqPath = QFileInfo(path).absolutePath() + "/.socket.sock";
    connect(&m_hyprEvents, &QLocalSocket::readyRead, this, [this] {
        const QByteArray d = m_hyprEvents.readAll();
        // workspace, openwindow, closewindow, movewindow, activewindow, fullscreen, changefloatingmode, activelayout…
        // Ventana nueva = ventana activa SIEMPRE (como macOS): foco de teclado y delante, aunque el teclado lo tuviera
        // la barra, el Dock o un menú al abrirse (antes había que hacer clic en ella para poder escribir)
        for (const QByteArray &line : d.split('\n')) {
            // urgent>>DIRECCIÓN (sin 0x): la app de esa ventana pide atención
            if (line.startsWith("urgent>>")) {
                const QString a = "0x" + QString::fromLatin1(line.mid(8)).trimmed();
                for (auto it = m_addr.cbegin(); it != m_addr.cend(); ++it) {
                    if (it.value() != a || it.key() == m_focusedId) continue;
                    for (const QVariant &v : std::as_const(m_windows))
                        if (v.toMap().value("id").toInt() == it.key()) emit attention(v.toMap().value("appId").toString());
                }
                continue;
            }
            // Botón izquierdo pulsado / soltado (atajos de ratón «no consumidores» de hyprland.lua): mosaico al arrastrar
            if (line.startsWith("custom>>bc-boton-")) { line.trimmed().endsWith('1') ? snapPress() : snapRelease(); continue; }
            if (line.startsWith("custom>>bc-control")) { emit controlTapped(); continue; }
            if (line.startsWith("custom>>bc-agitar")) { shakeCursor(); continue; }
            if (!line.startsWith("openwindow>>")) continue;
            const QList<QByteArray> f = line.mid(12).split(',');
            if (f.size() < 2 || f.at(1).startsWith("special")) continue;   // minimizadas (escritorio especial): no
            const QString target = "address:0x" + QString::fromLatin1(f.at(0));
            const QString lua = "hl.dispatch(hl.dsp.focus({ window = \"" + target + "\" })); "
                                "hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", window = \"" + target + "\" }))";
            QTimer::singleShot(40, this, [this, lua] { hyprEval(lua); });
            hyprCascade("0x" + QString::fromLatin1(f.at(0)).trimmed());
        }
        // Solo el título cambió (terminal con progreso, navegador cargando): como mucho una consulta cada 0,5 s y sin
        // retrasar las demás. El resto (abrir, cerrar, foco, escritorios…) a los 60 ms.
        bool structural = false, title = false;
        for (const QByteArray &line : d.split('\n')) {
            if (line.isEmpty()) continue;
            if (line.startsWith("windowtitle")) title = true;
            else if (!line.startsWith("bell>>") && !line.startsWith("screencast>>") && !line.startsWith("custom>>")) structural = true;
        }
        if (structural) m_debounce.start();
        else if (title && !m_slow.isActive() && !m_debounce.isActive()) m_slow.start();
    });
    connect(&m_hyprEvents, &QLocalSocket::disconnected, this, [this, path] {
        QTimer::singleShot(2000, this, [this, path] { m_hyprEvents.connectToServer(path); });
    });
    m_debounce.setSingleShot(true);
    m_debounce.setInterval(60);
    connect(&m_debounce, &QTimer::timeout, this, &SwayControl::refresh, Qt::UniqueConnection);
    m_hyprEvents.connectToServer(path);
    m_cursorAnim.setInterval(55);
    connect(&m_cursorAnim, &QTimer::timeout, this, [this] {
        // Tema y tamaño elegidos en Ajustes ▸ Accesibilidad ▸ Puntero (se leen al empezar a agitar)
        const int base = m_cursorBase; const QString theme = m_cursorTheme;
        const bool grow = m_lastShake.isValid() && m_lastShake.elapsed() < 700;
        // Pocos pasos (Hyprland recarga el tema en cada cambio de tamaño): 24 → 48 → 72 → 96 y vuelta en 4
        const int target = grow ? base * 4 : base;
        if (m_cursorSize == 0) m_cursorSize = base;
        int next = grow ? qMin(target, m_cursorSize + base) : qMax(target, m_cursorSize - base * 3 / 4);
        if (next != m_cursorSize) {
            m_cursorSize = next;
            hyprQuery(QString("setcursor %1 %2").arg(theme).arg(next).toUtf8(), [](bool, const QByteArray &) {}, true);
        } else if (!grow) m_cursorAnim.stop();
    });
    m_snapTimer.setInterval(16);
    connect(&m_snapTimer, &QTimer::timeout, this, &SwayControl::snapTick);
}

// ---- Ventanas en cascada (como macOS) --------------------------------------------------------------
// Las ventanas flotantes se abren centradas: si la nueva cae justo encima de otra del mismo escritorio, se desplaza
// 26 px abajo y a la derecha (y otra vez si también ahí hay una), como la cascada de macOS.
void SwayControl::hyprCascade(const QString &addr) {
    hyprQuery("j/clients", [this, addr](bool ok, const QByteArray &data) {
        if (!ok) return;
        const QJsonArray all = QJsonDocument::fromJson(data).array();
        QJsonObject me;
        for (const QJsonValue &v : all) if (v.toObject().value("address").toString() == addr) { me = v.toObject(); break; }
        if (me.isEmpty() || !me.value("floating").toBool() || me.value("fullscreen").toInt() != 0) return;
        const QJsonArray at = me.value("at").toArray(), sz = me.value("size").toArray();
        if (at.size() < 2 || sz.size() < 2) return;
        const int wsId = me.value("workspace").toObject().value("id").toInt();
        QList<QPoint> taken;
        for (const QJsonValue &v : all) {
            const QJsonObject o = v.toObject();
            if (o.value("address").toString() == addr || !o.value("floating").toBool() || !o.value("mapped").toBool(true)) continue;
            if (o.value("workspace").toObject().value("id").toInt() != wsId) continue;
            const QJsonArray a = o.value("at").toArray();
            if (a.size() >= 2) taken << QPoint(a.at(0).toInt(), a.at(1).toInt());
        }
        const QPoint start(at.at(0).toInt(), at.at(1).toInt());
        QPoint p = start;
        auto busy = [&taken](const QPoint &q) {
            for (const QPoint &t : taken) if (qAbs(t.x() - q.x()) <= 6 && qAbs(t.y() - q.y()) <= 6) return true;
            return false;
        };
        for (int i = 0; i < 12 && busy(p); ++i) p += QPoint(26, 26);
        if (p == start) return;
        hyprEval(QString("hl.dispatch(hl.dsp.window.move({ x = %1, y = %2, window = [==[address:%3]==] }))").arg(p.x()).arg(p.y()).arg(addr));
    });
}

// ---- Agitar el ratón para encontrar el puntero -----------------------------------------------------
// El puntero crece hasta 4 veces su tamaño mientras se sigue agitando y vuelve a su tamaño poco a poco al parar
// (cada paso es una orden «setcursor» por el socket de Hyprland: sin lanzar procesos).
void SwayControl::shakeCursor() {
    if (!m_shakeEnabled || !m_hypr) return;
    m_lastShake.start();
    if (!m_cursorAnim.isActive()) m_cursorTheme = Pointer::current(&m_cursorBase);
    if (!m_cursorAnim.isActive()) m_cursorAnim.start();
}

// ---- Mosaico al arrastrar ----------------------------------------------------------------------
QRect SwayControl::fitRect(const QRectF &win, const QRectF &a, int gap) {
    if (win.isEmpty() || a.isEmpty() || (win.width() <= a.width() && win.height() <= a.height() && a.contains(win))) return {};
    const double w = qMin(win.width(), a.width() - 2 * gap), h = qMin(win.height(), a.height() - 2 * gap);
    // Si cabe y solo asoma por un lado, se mueve lo justo; si no cabía, al centro
    const bool cabe = w == win.width() && h == win.height();
    const double x = cabe ? qBound(a.left(), win.x(), a.right() - w) : a.x() + (a.width() - w) / 2, y = cabe ? qBound(a.top(), win.y(), a.bottom() - h) : a.y() + (a.height() - h) / 2;
    return QRect(qRound(x), qRound(y), qRound(w), qRound(h));
}
QRect SwayControl::snapZone(const QPoint &c, const QRect &mon, const QRect &a, int g) {
    const int edge = 2;
    const bool left = c.x() <= mon.left() + edge, right = c.x() >= mon.right() - edge, top = c.y() <= mon.top() + edge;
    if (!left && !right && !top) return {};
    const int hw = (a.width() - 3 * g) / 2, hh = (a.height() - 3 * g) / 2;
    const int lx = a.x() + g, rx = a.x() + 2 * g + hw, ty = a.y() + g, by = a.y() + 2 * g + hh;
    if (left || right) {
        const int x = left ? lx : rx;
        // Esquinas (la quinta parte de arriba o de abajo del borde): un cuarto de pantalla
        if (c.y() < a.y() + a.height() / 5) return {x, ty, hw, hh};
        if (c.y() > a.y() + a.height() * 4 / 5) return {x, by, hw, hh};
        return {x, ty, hw, a.height() - 2 * g};
    }
    return {lx, ty, a.width() - 2 * g, a.height() - 2 * g};   // borde de arriba: llenar
}

void SwayControl::snapPress() {
    if (!m_snapEnabled) return;
    m_snapBtn = true; m_snapDragging = false; m_snapAddr.clear(); m_snapClock.start();
    hyprQuery("j/monitors", [this](bool ok, const QByteArray &out) { if (ok) m_snapMonitors = out; });
    m_snapTimer.start();
}

void SwayControl::snapRelease() {
    m_snapBtn = false;
    m_snapTimer.stop();
    const QRect r = m_snapRect;
    if (m_snapDragging && !r.isEmpty() && !m_snapAddr.isEmpty()) {
        if (!m_untiled.contains(m_snapAddr)) m_untiled.insert(m_snapAddr, m_snapSize);
        const QString w = "[==[address:" + m_snapAddr + "]==]";
        hyprEval(QString("hl.dispatch(hl.dsp.window.resize({ x = %1, y = %2, window = %5 })); "
                         "hl.dispatch(hl.dsp.window.move({ x = %3, y = %4, window = %5 }))")
                     .arg(r.width()).arg(r.height()).arg(r.x()).arg(r.y()).arg(w));
    }
    m_snapDragging = false;
    if (!m_snapRect.isNull()) { m_snapRect = QRect(); emit snapChanged(); }
}

void SwayControl::snapTick() {
    if (m_snapBusy || !m_snapBtn) return;
    // Por si no llegara el «soltar» (no debería): nunca más de 30 s consultando
    if (m_snapClock.elapsed() > 30000) { m_snapDragging = false; snapRelease(); return; }
    m_snapBusy = true;
    hyprQuery("j/activewindow", [this](bool ok, const QByteArray &win) {
        if (!ok || !m_snapBtn) { m_snapBusy = false; return; }
        hyprQuery("j/cursorpos", [this, win](bool ok2, const QByteArray &cur) {
            m_snapBusy = false;
            if (!ok2 || !m_snapBtn) return;
            const QJsonObject w = QJsonDocument::fromJson(win).object(), c = QJsonDocument::fromJson(cur).object();
            const QString addr = w.value("address").toString();
            const QJsonArray at = w.value("at").toArray(), size = w.value("size").toArray();
            const bool floating = w.value("floating").toBool() && w.value("fullscreen").toInt() == 0;
            if (addr.isEmpty() || !floating || at.size() < 2) { m_snapAddr.clear(); return; }
            const QPoint pos(at.at(0).toInt(), at.at(1).toInt());
            if (addr != m_snapAddr) { m_snapAddr = addr; m_snapAt0 = pos; m_snapDragging = false; m_snapSize = QSize(size.at(0).toInt(), size.at(1).toInt()); return; }
            if (!m_snapDragging) {
                if (pos == m_snapAt0) return;            // se pulsó pero la ventana no se mueve: no es un arrastre
                m_snapDragging = true;
                // Ventana que estaba en mosaico: al arrastrarla recupera su tamaño anterior (como macOS)
                if (m_untiled.contains(addr)) {
                    const QSize o = m_untiled.take(addr);
                    m_snapSize = o;
                    hyprEval(QString("hl.dispatch(hl.dsp.window.resize({ x = %1, y = %2, window = [==[address:%3]==] }))").arg(o.width()).arg(o.height()).arg(addr));
                }
            }
            const QPoint p(qRound(c.value("x").toDouble()), qRound(c.value("y").toDouble()));
            QRect zone;
            for (const QJsonValue &mv : QJsonDocument::fromJson(m_snapMonitors).array()) {
                const QJsonObject m = mv.toObject();
                QRect mon;
                const QRect area = monitorArea(m, &mon);
                if (!mon.contains(p)) continue;
                zone = snapZone(p, mon, area);
                break;
            }
            if (zone != m_snapRect) { m_snapRect = zone; emit snapChanged(); }
        });
    });
}

QVariantList SwayControl::parseHyprClients(const QByteArray &clients, QHash<int, QString> *addr) {
    QVariantList out;
    for (const QJsonValue &v : QJsonDocument::fromJson(clients).array()) {
        const QJsonObject o = v.toObject();
        if (!o.value("mapped").toBool(true)) continue;
        const QString a = o.value("address").toString();
        bool ok = false;
        const qulonglong n = a.mid(2).toULongLong(&ok, 16);
        const int id = ok ? int(n & 0x7fffffff) : -1;
        if (addr) addr->insert(id, a);
        const QJsonArray at = o.value("at").toArray(), size = o.value("size").toArray();
        const QJsonObject ws = o.value("workspace").toObject();
        const QString wsName = ws.value("name").toString();
        const QJsonValue fs = o.value("fullscreen");
        QString app = o.value("class").toString();
        if (app.isEmpty()) app = o.value("initialClass").toString();
        out.append(QVariantMap{{"id", id}, {"appId", app}, {"title", o.value("title").toString()},
                               {"focused", o.value("focusHistoryID").toInt(-1) == 0}, {"floating", o.value("floating").toBool()},
                               {"minimized", wsName.startsWith("special:minimized")}, {"pid", o.value("pid").toInt()},
                               {"fullscreen", fs.isBool() ? fs.toBool() : fs.toInt() > 0},
                               // Sin barra de título del compositor: las apps dibujan la suya (CSD)
                               {"decoX", at.at(0).toInt()}, {"decoY", at.at(1).toInt()}, {"decoW", size.at(0).toInt()}, {"decoH", 0},
                               {"workspace", wsName.startsWith("special:") ? QStringLiteral("__i3_scratch") : wsName},
                               {"output", o.value("monitor").toVariant().toString()},
                               {"rectW", size.at(0).toInt()}, {"rectH", size.at(1).toInt()}});
    }
    return out;
}

void SwayControl::refreshHypr() {
    if (!m_available) return;
    m_busy = true;
    hyprQuery("j/clients", [this](bool ok, const QByteArray &out) {
        doneRefresh();
        if (ok) {
            QHash<int, QString> addr;
            const QVariantList w = adoptDialogs(markHidden(parseHyprClients(out, &addr), m_hidden), m_owners, m_lastFront);
            m_addr = addr;
            setWindows(w);
            if (!m_chrome.isEmpty()) { m_chrome.clear(); emit chromeChanged(); }
        }
        runFresh();
    });
    // Monitores primero (escritorio visible de cada pantalla) y luego escritorios
    hyprQuery("j/monitors", [this](bool okM, const QByteArray &monsJson) {
      if (!okM) return;
      hyprQuery("j/workspaces", [this, monsJson](bool okW, const QByteArray &wsJson) {
        if (okW) {
            const QJsonArray mons = QJsonDocument::fromJson(monsJson).array();
            QStringList visible; QString focusedMon;
            for (const QJsonValue &m : mons) {
                const QJsonObject o = m.toObject();
                visible << o.value("activeWorkspace").toObject().value("name").toString();
                if (o.value("focused").toBool()) { focusedMon = o.value("name").toString(); m_activeWs = o.value("activeWorkspace").toObject().value("name").toString(); }
            }
            QVariantList ws;
            for (const QJsonValue &v : QJsonDocument::fromJson(wsJson).array()) {
                const QJsonObject o = v.toObject();
                const QString name = o.value("name").toString();
                if (name.startsWith("special:")) continue;
                ws.append(QVariantMap{{"num", o.value("id").toInt()}, {"name", name}, {"focused", name == m_activeWs},
                                      {"visible", visible.contains(name)}, {"output", o.value("monitor").toString()},
                                      {"x", 0}, {"y", 0}, {"w", 0}, {"h", 0}});
            }
            std::sort(ws.begin(), ws.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("num").toInt() < b.toMap().value("num").toInt(); });
            if (ws != m_workspaces) { m_workspaces = ws; emit workspacesChanged(); }
        }
      });
    });
    if (++m_inputTick % 6 == 1) {
        hyprQuery("j/devices", [this](bool ok, const QByteArray &out) {
            if (ok) {
                const QJsonArray kbs = QJsonDocument::fromJson(out).object().value("keyboards").toArray();
                QString name;
                for (const QJsonValue &k : kbs) if (k.toObject().value("main").toBool()) name = k.toObject().value("active_keymap").toString();
                if (name.isEmpty() && !kbs.isEmpty()) name = kbs.first().toObject().value("active_keymap").toString();
                static const QMap<QString, QString> map{{"Spanish", "ES"}, {"English", "EN"}, {"French", "FR"}, {"German", "DE"}, {"Portuguese", "PT"}, {"Italian", "IT"}};
                QString l = name.left(2).toUpper();
                for (auto it = map.cbegin(); it != map.cend(); ++it) if (name.startsWith(it.key())) l = it.value();
                if (!name.isEmpty() && l != m_layout) { m_layout = l; emit layoutChanged(); }
            }
        });
    }
}

// Orden Lua para Hyprland por su socket (como «hyprctl eval», sin lanzar un proceso justo cuando se abre una ventana).
// Si Hyprland no responde «ok», se repite con hyprctl.
void SwayControl::hyprEval(const QString &lua) {
    if (m_hyprReqPath.isEmpty() || !QFileInfo::exists(m_hyprReqPath)) { QProcess::startDetached(m_exe, {"eval", lua}); return; }
    hyprQuery("/eval " + lua.toUtf8(), [this, lua](bool ok, const QByteArray &out) {
        // Solo si no llegó (socket caído) o Hyprland no conoce la orden: repetir una orden que sí se ejecutó la
        // duplicaría (y las de alternar, como pantalla completa, se anularían)
        if (!ok || out.contains("unknown request")) QProcess::startDetached(m_exe, {"eval", lua});
    }, true);
}

// Consulta a Hyprland por su socket de órdenes («j/clients»…), sin lanzar hyprctl: cada proceso nuevo duplicaba el
// panel entero (fork) en el hilo de la interfaz, tres veces por evento de ventanas. Si no hay socket, hyprctl.
void SwayControl::hyprQuery(const QByteArray &req, std::function<void(bool, const QByteArray &)> done, bool allowEmpty) {
    if (m_hyprReqPath.isEmpty() || !QFileInfo::exists(m_hyprReqPath)) {
        auto *p = new QProcess(this);
        connect(p, &QProcess::finished, this, [p, done](int code) { done(code == 0, p->readAllStandardOutput()); p->deleteLater(); });
        connect(p, &QProcess::errorOccurred, this, [p, done](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { done(false, {}); p->deleteLater(); } });
        const int slash = req.indexOf('/');
        p->start(m_exe, {"-j", QString::fromLatin1(req.mid(slash + 1))});
        return;
    }
    auto *s = new QLocalSocket(this);
    auto buf = std::make_shared<QByteArray>();
    auto fired = std::make_shared<bool>(false);
    auto finish = [s, buf, done, fired, allowEmpty](bool ok) {
        if (*fired) return;
        *fired = true;
        if (ok) *buf += s->readAll();
        s->deleteLater();
        done(ok && (allowEmpty || !buf->isEmpty()), *buf);
    };
    connect(s, &QLocalSocket::connected, s, [s, req] { s->write(req); s->flush(); });
    connect(s, &QLocalSocket::readyRead, s, [s, buf] { *buf += s->readAll(); });
    connect(s, &QLocalSocket::disconnected, s, [finish] { finish(true); });
    connect(s, &QLocalSocket::errorOccurred, s, [finish](QLocalSocket::LocalSocketError e) { finish(e == QLocalSocket::PeerClosedError); });
    QTimer::singleShot(3000, s, [finish] { finish(false); });
    s->connectToServer(m_hyprReqPath);
}

// Órdenes de sway que usa BC Shell → llamadas Lua de Hyprland 0.57+ (hyprctl eval "hl.dispatch(…)")
static QString luaStr(const QString &s) { return "[==[" + QString(s).remove("]==]") + "]==]"; }
QStringList SwayControl::translateToHyprland(const QString &swayCmd, const QHash<int, QString> &addr, const QString &activeWs) {
    QString cmd = swayCmd.trimmed();
    QString target;   // selector de ventana de Hyprland: «address:0x…» o «class:…»
    static const QRegularExpression crit("^\\[(con_id|app_id)=\"?([^\"\\]]+)\"?\\]\\s*");
    const auto m = crit.match(cmd);
    if (m.hasMatch()) {
        if (m.captured(1) == "con_id") { const QString a = addr.value(m.captured(2).toInt()); if (a.isEmpty()) return {}; target = "address:" + a; }
        else target = "class:^(" + m.captured(2) + ")$";
        cmd = cmd.mid(m.capturedLength());
    }
    const QString w = target.isEmpty() ? QString() : ", window = " + luaStr(target);
    auto d = [](const QString &expr) { return "hl.dispatch(" + expr + ")"; };
    auto ws = [](const QString &n) { bool num = false; n.toInt(&num); return num ? n : luaStr(n); };
    if (cmd.startsWith("exec ")) {
        const QString e = cmd.mid(5).trimmed();
        // «exec swaymsg '[con_id=5]' focus» (menú del Dock, «Escritorio siguiente»…): se traduce la orden de sway que
        // lleva dentro (antes se descartaba y en Hyprland esas opciones no hacían nada)
        if (e.startsWith("swaymsg")) { QString inner = e.mid(7).trimmed(); inner.remove('\''); return inner.isEmpty() ? QStringList() : translateToHyprland(inner, addr, activeWs); }
        return {d("hl.dsp.exec_cmd(" + luaStr(e) + ")")};
    }
    if (cmd.startsWith("output ") && cmd.contains(" bg ")) {
        static const QRegularExpression bg("bg \"([^\"]+)\"");
        const auto b = bg.match(cmd);
        // El fondo nuevo entra (fundido de capas de Hyprland) encima del anterior, que se quita después: antes se
        // cerraba primero y se veía un instante el color de base entre los dos
        if (b.hasMatch()) return {d("hl.dsp.exec_cmd(" + luaStr("sh -c 'v=$(pidof swaybg); swaybg -m fill -i \"" + b.captured(1) + "\" & sleep 2; [ -n \"$v\" ] && kill $v; wait'") + ")")};
        return {};
    }
    static const QRegularExpression wsRe("^workspace (?:number )?\"?([^\"]+)\"?$");
    const auto wm = wsRe.match(cmd);
    if (wm.hasMatch()) {
        QString n = wm.captured(1);
        if (n == "next" || n == "next_on_output") n = "m+1";
        else if (n == "prev" || n == "prev_on_output") n = "m-1";
        return {d("hl.dsp.focus({ workspace = " + ws(n) + " })")};
    }
    QStringList out;
    for (QString part : cmd.split(',', Qt::SkipEmptyParts)) {
        part = part.trimmed();
        QRegularExpressionMatch r;
        // Enfocar y traer delante: con ventanas flotantes (las de BC OS) Hyprland enfocaba la ventana pero la dejaba
        // detrás de las otras, y el Dock / Alt+Tab parecían no cambiar de app
        if (part == "focus") { if (!target.isEmpty()) out << d("hl.dsp.focus({ window = " + luaStr(target) + " })")
                                                          << d("hl.dsp.window.alter_zorder({ mode = \"top\", window = " + luaStr(target) + " })"); }
        else if (part == "kill") out << d("hl.dsp.window.close(" + (target.isEmpty() ? QString() : "{ window = " + luaStr(target) + " }") + ")");
        else if (part == "move scratchpad") out << d("hl.dsp.window.move({ workspace = \"special:minimized\"" + w + " })");
        else if (part == "scratchpad show") {
            out << d("hl.dsp.window.move({ workspace = " + ws(activeWs) + w + " })");
            if (!target.isEmpty()) out << d("hl.dsp.focus({ window = " + luaStr(target) + " })")
                                       << d("hl.dsp.window.alter_zorder({ mode = \"top\", window = " + luaStr(target) + " })");
        }
        else if (part == "fullscreen toggle" || part == "fullscreen") out << d("hl.dsp.window.fullscreen({ action = \"toggle\"" + w + " })");
        else if (part == "floating enable") out << d("hl.dsp.window.float({ action = \"set\"" + w + " })");
        else if (part == "floating disable") out << d("hl.dsp.window.float({ action = \"unset\"" + w + " })");
        else if (part == "floating toggle") out << d("hl.dsp.window.float({ action = \"toggle\"" + w + " })");
        else if ((r = QRegularExpression("^resize set (\\d+) (\\d+)$").match(part)).hasMatch())
            out << d("hl.dsp.window.resize({ x = " + r.captured(1) + ", y = " + r.captured(2) + w + " })");
        else if ((r = QRegularExpression("^move (?:absolute )?position (-?\\d+) (-?\\d+)$").match(part)).hasMatch())
            out << d("hl.dsp.window.move({ x = " + r.captured(1) + ", y = " + r.captured(2) + w + " })");
        else if ((r = QRegularExpression("^move (?:container )?to workspace (?:number )?\"?([^\"]+)\"?$").match(part)).hasMatch())
            out << d("hl.dsp.window.move({ workspace = " + ws(r.captured(1)) + w + " })");
        // «opacity …»: Hyprland ya anima la entrada de las ventanas; el fundido manual de sway no hace falta
    }
    return out;
}
