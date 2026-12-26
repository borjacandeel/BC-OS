#include "globalmenu.h"
#include <QDBusConnectionInterface>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusServiceWatcher>
#include <QDateTime>
#include <QRegularExpression>

static const QString kMenu = QStringLiteral("com.canonical.dbusmenu");
static const QString kRegistrar = QStringLiteral("com.canonical.AppMenu.Registrar");

static QDBusMessage call(const QString &service, const QString &path, const QString &iface, const char *method, const QVariantList &args = {}) {
    QDBusMessage m = QDBusMessage::createMethodCall(service, path, iface, QString::fromLatin1(method));
    m.setArguments(args);
    return m;
}

GlobalMenu::GlobalMenu(QObject *parent) : QObject(parent) {
    m_again.setSingleShot(true);
    m_again.setInterval(60);        // las apps avisan muchas veces seguidas (una por cada orden que cambia)
    connect(&m_again, &QTimer::timeout, this, &GlobalMenu::fetch);
    m_insist.setSingleShot(true);
    m_insist.setInterval(250);
    connect(&m_insist, &QTimer::timeout, this, &GlobalMenu::insist);
    m_late.setSingleShot(true);
    m_late.setInterval(450);        // la que no ha dicho nada en este rato no los publica: salen los de su clase
    connect(&m_late, &QTimer::timeout, this, [this] { setLooking(false); });
}

void GlobalMenu::setWanted(bool on) {
    if (on == m_wanted) return;
    m_wanted = on;
    emit wantedChanged();
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return;
    if (!on) { bus.unregisterService(kRegistrar); bus.unregisterObject("/com/canonical/AppMenu/Registrar"); return; }
    bus.registerObject("/com/canonical/AppMenu/Registrar", this, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals);
    if (!bus.registerService(kRegistrar)) qWarning("Menús de las apps en la barra: ya los atiende otro programa");
    if (findChild<QDBusServiceWatcher *>("gone")) return;
    auto *gone = new QDBusServiceWatcher(this);
    gone->setConnection(bus);
    gone->setWatchMode(QDBusServiceWatcher::WatchForUnregistration);
    connect(gone, &QDBusServiceWatcher::serviceUnregistered, this, [this, gone](const QString &s) {
        gone->removeWatchedService(s);
        m_entries.removeIf([&](const Entry &e) { return e.service == s; });
        m_keys.remove(s);
        for (auto it = m_known.begin(); it != m_known.end();) it = it.key().startsWith(s + ' ') ? m_known.erase(it) : std::next(it);
        if (s == m_service) { m_service.clear(); m_path.clear(); show({}); }
    });
    gone->setObjectName("gone");
}

// ---- Lectura ------------------------------------------------------------------------------------------------------------

DBusMenuNode GlobalMenu::read(const QDBusArgument &a) {
    DBusMenuNode n;
    if (a.currentType() != QDBusArgument::StructureType) return n;
    a.beginStructure();
    a >> n.id >> n.props;
    a.beginArray();
    while (!a.atEnd()) {
        QDBusVariant v;
        a >> v;
        if (v.variant().canConvert<QDBusArgument>()) n.kids.append(read(v.variant().value<QDBusArgument>()));
    }
    a.endArray();
    a.endStructure();
    return n;
}

QString GlobalMenu::label(const QString &raw) {
    QString out;
    for (int i = 0; i < raw.size(); ++i) {
        if (raw[i] != '_') { out += raw[i]; continue; }
        if (i + 1 < raw.size() && raw[i + 1] == '_') { out += '_'; ++i; }       // «__» es un guion bajo de verdad
    }
    if (out.endsWith(QLatin1String("..."))) { out.chop(3); out += QChar(0x2026); }
    return out.simplified();
}

QString GlobalMenu::gtkShortcut(const QString &accel) {
    static const QRegularExpression mod("<([A-Za-z0-9]+)>");
    QStringList k;
    QString rest = accel;
    for (auto it = mod.globalMatch(accel); it.hasNext();) { const QString m = it.next().captured(1).toLower(); k << (m == "mod1" ? "alt" : m == "mod4" ? "super" : m == "ctrl" ? "control" : m); }
    rest.remove(mod);
    if (rest.isEmpty()) return {};
    // Ctrl antes que el resto, como lo dicen las demás apps
    if (k.removeAll("primary") + k.removeAll("control")) k.prepend("control");
    return shortcut(QVariantList{QVariant(k << rest)});
}

QVariantList GlobalMenu::withKeys(const QVariantList &items, const QMap<QString, QString> &keys, const QString &path) {
    QVariantList out;
    for (const QVariant &v : items) {
        QVariantMap m = v.toMap();
        const QString l = m.contains("title") ? m.value("title").toString() : m.value("label").toString(), p = path.isEmpty() ? l : path + '\t' + l;
        if (m.contains("items")) m["items"] = withKeys(m.value("items").toList(), keys, p);
        else if (!m.contains("key") && keys.contains(p)) m["key"] = keys.value(p);
        out.append(m);
    }
    return out;
}

QString GlobalMenu::shortcut(const QVariant &keys) {
    QStringList k;
    if (keys.canConvert<QDBusArgument>()) {
        const QDBusArgument a = keys.value<QDBusArgument>();
        if (a.currentType() != QDBusArgument::ArrayType) return {};
        a.beginArray();
        if (!a.atEnd()) a >> k;
        a.endArray();
    } else k = keys.toList().value(0).toStringList();
    if (k.isEmpty()) return {};
    static const QHash<QString, QString> names{
        {"control", "Ctrl"}, {"shift", "Mayús"}, {"alt", "Alt"}, {"super", "Súper"}, {"meta", "Súper"}, {"primary", "Ctrl"}, {"return", "Intro"}, {"enter", "Intro"},
        {"kp_enter", "Intro"}, {"space", "Espacio"}, {"delete", "Supr"}, {"del", "Supr"}, {"backspace", "Retroceso"}, {"escape", "Esc"}, {"tab", "Tab"}, {"up", "↑"}, {"down", "↓"},
        {"left", "←"}, {"right", "→"}, {"home", "Inicio"}, {"end", "Fin"}, {"page_up", "Re Pág"}, {"prior", "Re Pág"}, {"pgup", "Re Pág"}, {"page_down", "Av Pág"}, {"next", "Av Pág"}, {"pgdown", "Av Pág"},
        {"plus", "+"}, {"minus", "-"}, {"equal", "="}, {"comma", ","}, {"period", "."}, {"slash", "/"}, {"question", "?"}, {"bracketleft", "["}, {"bracketright", "]"}, {"insert", "Ins"}, {"ins", "Ins"}};
    QStringList out;
    for (const QString &x : std::as_const(k)) out << (names.contains(x.toLower()) ? names.value(x.toLower()) : x.size() == 1 ? x.toUpper() : x);
    return out.join('+');
}

static QVariantList itemsOf(const DBusMenuNode &n) {
    QVariantList out;
    for (const DBusMenuNode &k : n.kids) {
        if (!k.props.value("visible", true).toBool()) continue;
        if (k.props.value("type").toString() == QLatin1String("separator")) {
            // Ni dos seguidas ni al principio: al quitar las órdenes ocultas quedaban rayas sueltas
            if (!out.isEmpty() && !out.last().toMap().contains("sep")) out.append(QVariantMap{{"sep", true}});
            continue;
        }
        const QString l = GlobalMenu::label(k.props.value("label").toString());
        if (l.isEmpty()) continue;
        QVariantMap m{{"label", l}, {"cmd", QStringLiteral("gm:%1").arg(k.id)}};
        const QString key = GlobalMenu::shortcut(k.props.value("shortcut"));
        if (!key.isEmpty()) m["key"] = key;
        if (!k.props.value("enabled", true).toBool()) m["disabled"] = true;
        if (!k.props.value("toggle-type").toString().isEmpty() && k.props.value("toggle-state").toInt() == 1) m["checked"] = true;
        if (k.props.value("children-display").toString() == QLatin1String("submenu") || !k.kids.isEmpty()) {
            const QVariantList sub = itemsOf(k);
            if (sub.isEmpty()) m["disabled"] = true; else { m["items"] = sub; m.remove("cmd"); }
            m["top"] = k.id;
        }
        out.append(m);
    }
    if (!out.isEmpty() && out.last().toMap().contains("sep")) out.removeLast();
    return out;
}

QVariantList GlobalMenu::toMenus(const DBusMenuNode &root) {
    QVariantList out;
    for (const DBusMenuNode &k : root.kids) {
        const QString l = label(k.props.value("label").toString());
        if (l.isEmpty() || !k.props.value("visible", true).toBool()) continue;
        // Algunas apps GTK (Mousepad) publican la barra entera dos veces: Archivo, Editar… Archivo, Editar…
        if (std::any_of(out.cbegin(), out.cend(), [&](const QVariant &v) { return v.toMap().value("title").toString() == l; })) continue;
        out.append(QVariantMap{{"title", l}, {"top", k.id}, {"items", itemsOf(k)}});
    }
    return out;
}

// ---- Seguir a la ventana de delante ---------------------------------------------------------------------------------------

void GlobalMenu::show(const QVariantList &menus) {
    if (menus != m_menus) {
        m_menus = menus;
        emit menusChanged();
        if (!m_app.isEmpty()) emit found(m_app, menus);
    }
    if (!menus.isEmpty()) setLooking(false);
}

void GlobalMenu::setLooking(bool on) {
    if (on) m_late.start(); else m_late.stop();
    if (on == m_looking) return;
    m_looking = on;
    emit lookingChanged();
}

// Las apps GTK 4 no tienen barra de menús, pero atienden por D-Bus sus acciones: «about», «preferences», «new-window»…
bool GlobalMenu::gtkName(const QString &app, QString &path) {
    static const QRegularExpression ok("^[A-Za-z_][A-Za-z0-9_-]*(\\.[A-Za-z_][A-Za-z0-9_-]*)+$");
    if (!ok.match(app).hasMatch()) return false;
    path = '/' + QString(app).replace('.', '/').replace('-', '_');
    return true;
}
void GlobalMenu::askSkills(const QString &app) {
    QString path;
    if (m_asked.contains(app) || !gtkName(app, path)) return;
    m_asked.insert(app);
    QDBusMessage m = call(app, path, "org.gtk.Actions", "List");
    m.setAutoStartService(false);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 1500), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, app](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QStringList> r = *w;
        if (!r.isError()) emit skillsFound(app, r.value()); else m_asked.remove(app);
    });
}
void GlobalMenu::act(const QString &name) {
    QString path;
    if (!gtkName(m_app, path)) return;
    QDBusMessage m = call(m_app, path, "org.gtk.Actions", "Activate");
    m.setArguments({name, QVariantList(), QVariantMap()});
    QDBusConnection::sessionBus().asyncCall(m);
}

void GlobalMenu::follow(const QVariantMap &w) {
    if (w == m_window) return;
    const bool other = w.value("id") != m_window.value("id");
    m_window = w;
    if (other) {
        m_app = w.value("appId").toString();
        ++m_ask;
        m_service.clear(); m_path.clear();
        m_menus.clear();
        m_open.clear();
        setLooking(!m_app.isEmpty() && !m_app.startsWith("bc-"));
        if (m_looking) askSkills(m_app);
        look();
        emit menusChanged();
        return;
    }
    if (m_service.isEmpty() || !w.value("menuAt").toString().isEmpty()) look();
}

void GlobalMenu::look() {
    const QStringList at = m_window.value("menuAt").toString().split(' ', Qt::SkipEmptyParts);
    if (at.size() == 2) { use(at[0], at[1]); return; }
    const uint pid = m_window.value("pid").toUInt(), xid = m_window.value("xid").toUInt();
    if (pid == 0 || m_window.value("appId").toString().startsWith("bc-")) return;
    // Qt en X11 da el número de su ventana; en Wayland no significa nada fuera de la app, y vale el del proceso
    for (int i = m_entries.size() - 1; i >= 0; --i)
        if (xid ? m_entries[i].window == xid : m_entries[i].pid == pid) { use(m_entries[i].service, m_entries[i].path); return; }
    if (!m_scanned.contains(pid)) { m_scanned.insert(pid); scan(pid); }
}

// Una app Qt que ya estaba abierta cuando se reinició el panel no vuelve a presentarse: se la busca por su proceso
void GlobalMenu::scan(uint pid) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    const QString me = bus.baseService();
    auto *names = new QDBusPendingCallWatcher(bus.asyncCall(call("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "ListNames"), 1500), this);
    connect(names, &QDBusPendingCallWatcher::finished, this, [this, bus, me, pid](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<QStringList> r = *w;
        for (const QString &n : r.isError() ? QStringList() : r.value()) {
            if (!n.startsWith(':') || n == me) continue;
            auto *p = new QDBusPendingCallWatcher(QDBusConnection(bus).asyncCall(call("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "GetConnectionUnixProcessID", {n}), 1500), this);
            connect(p, &QDBusPendingCallWatcher::finished, this, [this, bus, n, pid](QDBusPendingCallWatcher *w) {
                w->deleteLater();
                const QDBusPendingReply<uint> r = *w;
                if (r.isError() || r.value() != pid) return;
                auto *x = new QDBusPendingCallWatcher(QDBusConnection(bus).asyncCall(call(n, "/MenuBar", "org.freedesktop.DBus.Introspectable", "Introspect"), 1500), this);
                connect(x, &QDBusPendingCallWatcher::finished, this, [this, n, pid](QDBusPendingCallWatcher *w) {
                    w->deleteLater();
                    const QDBusPendingReply<QString> r = *w;
                    if (r.isError()) return;
                    static const QRegularExpression node("<node name=\"(\\d+)\"");
                    int best = 0;
                    for (auto it = node.globalMatch(r.value()); it.hasNext();) best = qMax(best, it.next().captured(1).toInt());
                    if (best == 0) return;
                    m_entries.append({n, QStringLiteral("/MenuBar/%1").arg(best), 0, pid});
                    if (m_service.isEmpty() && m_window.value("pid").toUInt() == pid) look();
                });
            });
        }
    });
}

void GlobalMenu::use(const QString &service, const QString &path) {
    if (service == m_service && path == m_path) return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!m_service.isEmpty()) {
        bus.disconnect(m_service, m_path, kMenu, "LayoutUpdated", this, SLOT(layoutUpdated()));
        bus.disconnect(m_service, m_path, kMenu, "ItemsPropertiesUpdated", this, SLOT(layoutUpdated()));
    }
    m_service = service; m_path = path;
    if (auto *gone = findChild<QDBusServiceWatcher *>("gone")) gone->addWatchedService(service);
    bus.connect(service, path, kMenu, "LayoutUpdated", this, SLOT(layoutUpdated()));
    bus.connect(service, path, kMenu, "ItemsPropertiesUpdated", this, SLOT(layoutUpdated()));
    if (const auto k = m_known.constFind(service + ' ' + path); k != m_known.constEnd()) show(*k);
    fetch();
}

void GlobalMenu::fetch() {
    if (m_service.isEmpty()) return;
    const int ask = ++m_ask;
    const QString key = m_service + ' ' + m_path;
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, kMenu, "GetLayout", {0, -1, QStringList()}), 4000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, ask, key](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusMessage r = w->reply();
        if (r.type() != QDBusMessage::ReplyMessage || r.arguments().size() < 2) return;
        if (!m_open.isEmpty()) m_insist.start();
        const QVariantList menus = withKeys(toMenus(read(r.arguments().at(1).value<QDBusArgument>())), m_keys.value(key.section(' ', 0, 0)));
        askKeys(key.section(' ', 0, 0));
        m_known.insert(key, menus);
        if (ask == m_ask) show(menus);
    });
}

void GlobalMenu::askKeys(const QString &service) {
    if (m_keys.contains(service)) return;
    m_keys.insert(service, {});
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call(service, "/org/bcos/Atajos", "org.bcos.Atajos", "Lista"), 2000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, service](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusMessage r = w->reply();
        if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return;
        QMap<QString, QString> raw, keys;
        r.arguments().at(0).value<QDBusArgument>() >> raw;
        for (auto it = raw.cbegin(); it != raw.cend(); ++it) {
            QStringList p = it.key().split('\t');
            for (QString &x : p) x = label(x);
            const QString k = gtkShortcut(it.value());
            if (!k.isEmpty()) keys.insert(p.join('\t'), k);
        }
        if (keys.isEmpty()) return;
        m_keys[service] = keys;
        if (service == m_service) fetch();
    });
}

void GlobalMenu::activate(int id) {
    if (m_service.isEmpty()) return;
    QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, kMenu, "Event", {id, QStringLiteral("clicked"), QVariant::fromValue(QDBusVariant(0)), uint(QDateTime::currentSecsSinceEpoch())}));
}

// Submenús que la app aún no ha rellenado
void GlobalMenu::emptySubs(const QVariantList &items, QList<int> &out) {
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        if (m.contains("top") && !m.contains("items")) out << m.value("top").toInt();
    }
}

// Un menú abierto que sigue vacío: la app aún se estaba abriendo cuando se le pidió (Firefox) y no vuelve a avisar
void GlobalMenu::insist() {
    for (const QVariant &v : std::as_const(m_menus)) {
        const QVariantMap m = v.toMap();
        const int id = m.value("top").toInt();
        if (!m_open.contains(id) || !m.value("items").toList().isEmpty() || ++m_tries > 20) continue;
        m_open.removeAll(id);
        aboutToShow(id);
        m_again.start();
    }
}

void GlobalMenu::closed() {
    for (int id : std::as_const(m_open))
        if (!m_service.isEmpty()) QDBusConnection::sessionBus().asyncCall(call(m_service, m_path, kMenu, "Event", {id, QStringLiteral("closed"), QVariant::fromValue(QDBusVariant(0)), uint(QDateTime::currentSecsSinceEpoch())}));
    m_open.clear();
    m_insist.stop();
    m_tries = 0;
}

void GlobalMenu::aboutToShow(int id) {
    if (m_service.isEmpty() || m_open.contains(id)) return;
    m_open << id;
    m_insist.start();
    QDBusConnection bus = QDBusConnection::sessionBus();
    bus.asyncCall(call(m_service, m_path, kMenu, "Event", {id, QStringLiteral("opened"), QVariant::fromValue(QDBusVariant(0)), uint(QDateTime::currentSecsSinceEpoch())}));
    auto *w = new QDBusPendingCallWatcher(bus.asyncCall(call(m_service, m_path, kMenu, "AboutToShow", {id}), 1500), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<bool> r = *w;
        if (!r.isError() && r.value()) m_again.start();
    });
    // Los submenús vacíos de este menú se piden ya, para que estén llenos al pasar por ellos
    QList<int> subs;
    for (const QVariant &v : std::as_const(m_menus)) if (const QVariantMap m = v.toMap(); m.value("top").toInt() == id) emptySubs(m.value("items").toList(), subs);
    for (int s : subs.mid(0, 12)) aboutToShow(s);
}

// ---- Registrador (apps Qt) -------------------------------------------------------------------------------------------------

void GlobalMenu::RegisterWindow(uint window, const QDBusObjectPath &menu) {
    if (!calledFromDBus()) return;
    const QString service = message().service();
    m_entries.removeIf([&](const Entry &e) { return e.service == service && e.window == window; });
    auto *p = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(call("org.freedesktop.DBus", "/", "org.freedesktop.DBus", "GetConnectionUnixProcessID", {service}), 1500), this);
    connect(p, &QDBusPendingCallWatcher::finished, this, [this, service, window, menu](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        const QDBusPendingReply<uint> r = *w;
        if (r.isError()) return;
        m_entries.append({service, menu.path(), window, r.value()});
        if (auto *gone = findChild<QDBusServiceWatcher *>("gone")) gone->addWatchedService(service);
        emit WindowRegistered(window, service, menu);
        // La ventana ya podía estar delante cuando la app ha dicho dónde están sus menús
        if (m_window.value("pid").toUInt() == r.value() || (m_window.value("xid").toUInt() == window && window)) { m_service.clear(); look(); }
    });
}

void GlobalMenu::UnregisterWindow(uint window) {
    if (!calledFromDBus()) return;
    const QString service = message().service();
    const auto n = m_entries.removeIf([&](const Entry &e) { return e.service == service && e.window == window; });
    if (n > 0) emit WindowUnregistered(window);
}

QString GlobalMenu::GetMenuForWindow(uint window, QDBusObjectPath &menu) {
    for (const Entry &e : std::as_const(m_entries)) if (e.window == window) { menu = QDBusObjectPath(e.path); return e.service; }
    menu = QDBusObjectPath("/");
    return {};
}
