#include "vpn.h"
#include "proc.h"
#include "sysbus.h"
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QUrl>
#include <memory>

Vpn::Vpn(QObject *parent) : QObject(parent) {}
// NetworkManager avisa a cada rato (la señal del Wi-Fi cambia): solo se pregunta a «nmcli» si ha cambiado algo de las VPN
Vpn::Mark Vpn::mark(const DbusObjects &objects) {
    Mark m;
    for (auto o = objects.cbegin(); o != objects.cend(); ++o) {
        if (o->contains("org.freedesktop.NetworkManager.Settings.Connection")) ++m.saved;
        const QVariantMap a = o->value("org.freedesktop.NetworkManager.Connection.Active");
        if ((a.value("Vpn").toBool() || a.value("Type").toString() == "wireguard") && a.value("State").toUInt() == 2) m.active << a.value("Uuid").toString();
    }
    m.active.sort();
    return m;
}
void Vpn::watch() {
    if (m_begun) return;
    m_begun = true;
    auto look = [this] { const Mark m = mark(NetLive::instance()->objects()); if (m == m_mark) return; m_mark = m; emit changed(); refresh(); };
    connect(NetLive::instance(), &NetLive::changed, this, look);
    look();
}

// «nmcli -t» separa con «:» y protege con «\» los que haya dentro
static QStringList fields(const QString &line) {
    QStringList out; QString cur;
    for (int i = 0; i < line.size(); ++i) {
        if (line[i] == '\\' && i + 1 < line.size()) cur += line[++i];
        else if (line[i] == ':') { out << cur; cur.clear(); }
        else cur += line[i];
    }
    return out << cur;
}
QVariantList Vpn::parse(const QString &o) {
    QVariantList l;
    for (const QString &line : o.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = fields(line);                       // UUID, TYPE, STATE, AUTOCONNECT, NAME
        if (f.size() < 5 || (f[1] != "vpn" && f[1] != "wireguard")) continue;
        l << QVariantMap{{"uuid", f[0]}, {"name", f[4]}, {"kind", f[1] == "vpn" ? "OpenVPN" : "WireGuard"}, {"active", f[2] == "activated"}, {"busy", f[2] == "activating"}, {"auto", f[3] == "yes"}};
    }
    return l;
}
void Vpn::refresh() {
    watch();
    Proc::run(this, "nmcli", {"-t", "-f", "UUID,TYPE,STATE,AUTOCONNECT,NAME", "connection", "show"}, [this](int code, const QString &out, const QString &) {
        if (code != 0) return;
        QVariantList l = parse(out);
        for (QVariant &v : l) { QVariantMap m = v.toMap(); if (m_busyIds.contains(m.value("uuid").toString())) { m["busy"] = true; v = m; } }
        if (l != m_list) { m_list = l; emit changed(); }
    });
}
void Vpn::setBusy(const QString &uuid, bool on) {
    if (on) m_busyIds << uuid; else m_busyIds.removeAll(uuid);
    for (QVariant &v : m_list) { QVariantMap m = v.toMap(); if (m.value("uuid") == uuid) { m["busy"] = on; v = m; } }
    emit changed();
}
void Vpn::chooseFile(const QString &title) {
    const QJsonObject req{{"mode", "open"}, {"title", title}, {"folder", QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)},
                          {"filters", QJsonArray{QJsonObject{{"name", "WireGuard, OpenVPN"}, {"globs", QJsonArray{"*.conf", "*.ovpn"}}}}}};
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p](int code, QProcess::ExitStatus) {
        const QString l = QString::fromUtf8(p->readAllStandardOutput()).section('\n', 0, 0).trimmed(); p->deleteLater();
        if (code == 0 && l.startsWith("file://")) importFile(QUrl(l).toLocalFile());
    });
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}
// WireGuard toma el nombre de la interfaz del nombre del archivo: 15 letras como mucho y sin espacios
QString Vpn::interfaceName(const QString &file) {
    QString n = QFileInfo(file).completeBaseName().toLower();
    n.replace(QRegularExpression("[^a-z0-9_-]+"), "-"); n.remove(QRegularExpression("^-+|-+$")); n = n.left(12);
    n.remove(QRegularExpression("-+$"));
    return n.isEmpty() ? QStringLiteral("vpn0") : n;
}
void Vpn::importFile(const QString &path) {
    m_error.clear();
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly) || f.size() > 1000000) { fail(tr("No se pudo leer el archivo")); return; }
    const QByteArray text = f.readAll();
    const bool wg = text.contains("[Interface]"), ovpn = !wg && QRegularExpression("^\\s*(remote|client|dev)\\s", QRegularExpression::MultilineOption).match(QString::fromUtf8(text)).hasMatch();
    if (!wg && !ovpn) { fail(tr("El archivo no es de WireGuard ni de OpenVPN")); return; }
    auto dir = std::make_shared<QTemporaryDir>();
    QString src = path;                                            // OpenVPN puede llevar certificados al lado: se importa en su sitio
    if (wg) {
        src = dir->filePath(interfaceName(path) + ".conf");
        QFile o(src); if (!o.open(QIODevice::WriteOnly)) { fail(tr("No se pudo leer el archivo")); return; }
        o.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); o.write(text);
    }
    const QString name = QFileInfo(path).completeBaseName();
    Proc::run(this, "nmcli", {"connection", "import", "type", wg ? "wireguard" : "openvpn", "file", src}, [this, dir, name, wg, text](int code, const QString &out, const QString &err) {
        static const QRegularExpression id("\\(([0-9a-f-]{36})\\)");
        const QString uuid = id.match(out).captured(1);
        if (code != 0 || uuid.isEmpty()) { fail(explain(err)); return; }
        // Como en macOS: se conecta cuando se quiere, no sola
        Proc::run(this, "nmcli", {"connection", "modify", uuid, "connection.id", name, "connection.autoconnect", "no"}, [this, uuid, name, wg, text](int, const QString &, const QString &) {
            if (wg) Proc::run(this, "nmcli", {"connection", "down", uuid}, [this](int, const QString &, const QString &) { refresh(); });   // NetworkManager la conecta al importarla
            else if (QRegularExpression("^\\s*auth-user-pass\\s*$", QRegularExpression::MultilineOption).match(QString::fromUtf8(text)).hasMatch()) emit needCredentials(uuid, name, {});
            refresh();
        });
    }, 60000);
}
QString Vpn::explain(const QString &e) {
    if (e.contains("plugin", Qt::CaseInsensitive) && e.contains("openvpn", Qt::CaseInsensitive)) return tr("Falta el complemento de OpenVPN (networkmanager-openvpn)");
    if (e.contains("Not authorized", Qt::CaseInsensitive) || e.contains("insufficient privileges", Qt::CaseInsensitive)) return tr("Hace falta un administrador");
    if (e.contains("secrets were required", Qt::CaseInsensitive) || e.contains("no valid secrets", Qt::CaseInsensitive) || e.contains("login failed", Qt::CaseInsensitive)) return tr("Usuario o contraseña incorrectos");
    if (e.contains("timed out", Qt::CaseInsensitive) || e.contains("timeout", Qt::CaseInsensitive)) return tr("El servidor no responde");
    if (e.contains("failed to import", Qt::CaseInsensitive)) return tr("El archivo tiene algún dato que no es válido");
    return tr("No se pudo conectar");
}
void Vpn::toggle(const QString &uuid, bool on) {
    m_error.clear(); setBusy(uuid, true);
    Proc::run(this, "nmcli", {"-w", "45", "connection", on ? "up" : "down", uuid}, [this, uuid, on](int code, const QString &, const QString &err) {
        setBusy(uuid, false);
        if (code != 0 && on) {
            const QString why = explain(err); fail(why);
            if (why == tr("Usuario o contraseña incorrectos"))
                Proc::run(this, "nmcli", {"-g", "connection.id,vpn.user-name", "connection", "show", uuid}, [this, uuid](int, const QString &o, const QString &) {
                    emit needCredentials(uuid, o.section('\n', 0, 0).replace("\\:", ":"), o.section('\n', 1, 1)); });
        }
        refresh();
    }, 60000);
}
void Vpn::setAuto(const QString &uuid, bool on) { Proc::run(this, "nmcli", {"connection", "modify", uuid, "connection.autoconnect", on ? "yes" : "no"}, [this](int, const QString &, const QString &) { refresh(); }, 60000); }
void Vpn::remove(const QString &uuid) { m_error.clear(); Proc::run(this, "nmcli", {"connection", "delete", uuid}, [this](int, const QString &, const QString &) { refresh(); }, 60000); }
void Vpn::setCredentials(const QString &uuid, const QString &user, const QString &password) {
    // Por la entrada estándar: en los argumentos la contraseña se vería en la lista de procesos. La guarda NetworkManager,
    // en un archivo que solo lee root
    const auto clean = [](QString s) { return s.remove('\n').remove('\r'); };
    const QByteArray in = ("set vpn.user-name " + clean(user) + "\nset vpn.secrets password=" + clean(password).replace("\\", "\\\\").replace(",", "\\,") + "\nsave persistent\nquit\n").toUtf8();
    Proc::run(this, "nmcli", {"connection", "modify", uuid, "+vpn.data", "password-flags=0"}, [this, uuid, in](int, const QString &, const QString &) {
        Proc::run(this, "nmcli", {"connection", "edit", uuid}, [this, uuid](int code, const QString &, const QString &) {
            if (code != 0) fail(tr("No se pudo guardar la contraseña")); else toggle(uuid, true);
        }, 60000, in);
    }, 60000);
}
