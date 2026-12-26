#include "backup.h"
#include "filebrowser.h"
#include "bclocale.h"
#include "keychain.h"
#include "proc.h"
#include "volumes.h"
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStorageInfo>
#include <QSysInfo>
#include <QUrl>
#include <algorithm>
#include <signal.h>

static const QString kRoot = QStringLiteral("Copias de BC OS"), kInside = QStringLiteral("Carpeta personal");
static const QString kBlock = QStringLiteral("org.freedesktop.UDisks2.Block"), kFs = QStringLiteral("org.freedesktop.UDisks2.Filesystem"), kCrypt = QStringLiteral("org.freedesktop.UDisks2.Encrypted"),
                     kDrive = QStringLiteral("org.freedesktop.UDisks2.Drive"), kPart = QStringLiteral("org.freedesktop.UDisks2.Partition"),
                     kTable = QStringLiteral("org.freedesktop.UDisks2.PartitionTable");
static const QRegularExpression &idRe() { static const QRegularExpression re("^\\d{4}-\\d\\d-\\d\\d \\d\\d\\.\\d\\d\\.\\d\\d$"); return re; }
static QString config() { return qEnvironmentVariable("XDG_CONFIG_HOME", QDir::homePath() + "/.config") + "/bc"; }
static QString stateDir() { return qEnvironmentVariable("XDG_STATE_HOME", QDir::homePath() + "/.local/state") + "/bc"; }

Backup::Backup(Volumes *volumes, QObject *parent) : QObject(parent), m_volumes(volumes) {
    m_settle.setSingleShot(true); m_settle.setInterval(60);
    connect(&m_settle, &QTimer::timeout, this, [this] { readConf(); readState(); locate(); });
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { if (!m_settle.isActive()) m_settle.start(); });
    readConf(); readState(); locate();
    // Vigilar cuesta un descriptor; las carpetas se crean al elegir disco
    for (const QString &d : {config(), stateDir()}) if (QFileInfo(d).isDir()) m_watch.addPath(d);
    if (m_volumes && configured()) { connect(m_volumes, &Volumes::changed, this, &Backup::locate); m_volumes->list(); }
}
QString Backup::confPath() const { return config() + "/copias.conf"; }
QString Backup::statePath() const { return stateDir() + "/copias.json"; }

// ---- Ajustes y estado ------------------------------------------------------------------------------------------
void Backup::readConf() {
    QString uuid, name, crypt, machine, every = "hora"; bool bat = false; QStringList ex;
    QFile f(confPath());
    if (f.open(QIODevice::ReadOnly))
        for (const QByteArray &raw : f.readAll().split('\n')) {
            const QString l = QString::fromUtf8(raw); const int i = l.indexOf('='); if (i < 0) continue;
            const QString k = l.left(i), v = l.mid(i + 1);
            if (k == "DISCO") uuid = v; else if (k == "NOMBRE") name = v; else if (k == "CIFRADO") crypt = v; else if (k == "EQUIPO") machine = v; else if (k == "CADA") every = v;
            else if (k == "BATERIA") bat = v == "si"; else if (k == "EXCLUIR" && !v.isEmpty()) ex << v;
        }
    if (uuid == m_uuid && name == m_name && crypt == m_crypt && machine == m_machine && every == m_every && bat == m_battery && ex == m_excluded) return;
    m_uuid = uuid; m_name = name; m_crypt = crypt; m_machine = machine; m_every = every; m_battery = bat; m_excluded = ex;
    emit changed();
}
void Backup::writeConf() {
    QDir().mkpath(config()); QDir().mkpath(stateDir());
    if (m_uuid.isEmpty()) QFile::remove(confPath());
    else {
        QSaveFile f(confPath());
        if (f.open(QIODevice::WriteOnly)) {
            // Un salto de línea en un nombre no puede colar otra opción
            const auto line = [&](const char *k, QString v) { f.write(k); f.write("="); f.write(v.remove('\n').remove('\r').toUtf8()); f.write("\n"); };
            line("DISCO", m_uuid); line("NOMBRE", m_name); if (!m_crypt.isEmpty()) line("CIFRADO", m_crypt); line("EQUIPO", m_machine); line("CADA", m_every); line("BATERIA", m_battery ? "si" : "no");
            for (const QString &e : m_excluded) line("EXCLUIR", e);
            f.commit();
        }
    }
    for (const QString &d : {config(), stateDir()}) if (!m_watch.directories().contains(d)) m_watch.addPath(d);
    Proc::run(this, "systemctl", {"--user", configured() ? "start" : "stop", "bc-copias.timer"}, [](int, const QString &, const QString &) {});
    emit changed();
}
void Backup::setEvery(const QString &v) { if (v != m_every) { m_every = v; writeConf(); } }
void Backup::setOnBattery(bool on) { if (on != m_battery) { m_battery = on; writeConf(); } }
void Backup::exclude(const QString &path, bool on) {
    const QString p = QDir::cleanPath(path);
    if (p == QDir::homePath() || !p.startsWith(QDir::homePath() + '/')) return;
    if (on == m_excluded.contains(p)) return;
    if (on) m_excluded << p; else m_excluded.removeAll(p);
    m_excluded.sort(); writeConf();
}
void Backup::chooseExcluded(const QString &title) {
    Proc::run(this, QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(QJsonObject{{"mode", "open"}, {"title", title}, {"directory", true}, {"multiple", true}, {"folder", QDir::homePath()}}).toJson(QJsonDocument::Compact))},
              [this](int code, const QString &out, const QString &) { if (code == 0) for (const QString &l : out.split('\n', Qt::SkipEmptyParts)) if (l.startsWith("file://")) exclude(QUrl(l.trimmed()).toLocalFile(), true); }, 3600000, {}, false);
}
bool Backup::running() const {
    const QString e = m_state.value("estado").toString();
    if (e != "preparando" && e != "copiando" && e != "limpiando") return false;
    const int pid = m_state.value("pid").toInt();              // si se cortó de golpe, el archivo se quedó a medias
    return pid <= 0 || ::kill(pid, 0) == 0 || errno == EPERM;
}
void Backup::readState() {
    QFile f(statePath());
    const QVariantMap s = f.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(f.readAll()).object().toVariantMap() : QVariantMap();
    if (s == m_state) return;
    const bool was = running(); const QString last = m_state.value("ultima").toString();
    m_state = s; emit changed();
    if (was && !running() && m_state.value("ultima").toString() != last && !m_copies.isEmpty()) loadCopies();
    if (!m_serve || running()) return;
    // Un aviso por problema, no uno cada hora
    const QString err = m_state.value("estado") == "error" ? m_state.value("error").toString() : QString();
    if (err == m_toldError) { if (was && err.isEmpty() && last.isEmpty() && !m_state.value("ultima").toString().isEmpty()) emit notice(tr("Primera copia de seguridad lista"), tr("A partir de ahora solo se copia lo que cambie.")); return; }
    m_toldError = err;
    if (err == "sin-sitio") emit notice(tr("No cabe la copia de seguridad"), tr("«%1» está lleno. Usa un disco más grande o elige carpetas que no copiar.").arg(m_name));
    else if (err == "sin-permiso") emit notice(tr("No se puede escribir en el disco de copias"), tr("Prepáralo de nuevo en Ajustes ▸ General ▸ Copias de seguridad."));
    else if (!err.isEmpty()) emit notice(tr("La copia de seguridad no ha terminado"), err == "desconectado" ? tr("«%1» se ha desconectado. Seguirá por donde iba.").arg(m_name) : tr("Se volverá a intentar en la próxima copia."));
}
void Backup::locate() {
    QString m = qEnvironmentVariable("BC_COPIAS_DISCO");
    if (m.isEmpty() && configured()) {
        const QString dev = QFileInfo("/dev/disk/by-uuid/" + m_uuid).canonicalFilePath();
        if (!dev.isEmpty()) for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) if (QFileInfo(QString::fromUtf8(s.device())).canonicalFilePath() == dev) { m = s.rootPath(); break; }
    }
    if (!configured() || !QFileInfo(m).isDir()) m.clear();
    if (m == m_mount) return;
    const bool plugged = m_mount.isEmpty() && !m.isEmpty();
    m_mount = m; emit changed();
    if (plugged && m_serve) Proc::run(this, "systemctl", {"--user", "start", "--no-block", "bc-copias.service"}, [](int, const QString &, const QString &) {});   // solo copia si toca
}
void Backup::serve() {
    m_serve = true;
    m_toldError = m_state.value("estado") == "error" ? m_state.value("error").toString() : QString();
    // Como macOS: diez días sin copia y se avisa, una vez por sesión y día
    auto check = [this] {
        const QDateTime last = stamp(m_state.value("ultima").toString());
        if (configured() && m_every != "manual" && last.isValid() && last.daysTo(QDateTime::currentDateTime()) >= 10)
            emit notice(tr("Llevas %1 días sin copia de seguridad").arg(last.daysTo(QDateTime::currentDateTime())), tr("Conecta «%1» para que se haga sola.").arg(m_name));
    };
    connect(&m_overdue, &QTimer::timeout, this, check);
    m_overdue.setTimerType(Qt::VeryCoarseTimer); m_overdue.start(24 * 3600 * 1000);
    QTimer::singleShot(60000, this, check);
}
void Backup::start() {
    if (running() || !configured()) return;
    // «.ya» le dice al servicio que no espere a que toque
    const QString flag = qEnvironmentVariable("XDG_RUNTIME_DIR") + "/bc-copias.ya";
    { QFile f(flag); if (!f.open(QIODevice::WriteOnly)) return; }
    Proc::run(this, "systemctl", {"--user", "start", "--no-block", "bc-copias.service"}, [this, flag](int code, const QString &, const QString &) {
        if (code == 0) return;
        QFile::remove(flag); QProcess::startDetached("bc-copias", {"hacer", "--ya"});     // sin systemd de usuario
    });
}
void Backup::stop() { Proc::run(this, "bc-copias", {"parar"}, [](int, const QString &, const QString &) {}); }

QDateTime Backup::stamp(const QString &id) { return idRe().match(id).hasMatch() ? QDateTime::fromString(id, "yyyy-MM-dd HH.mm.ss") : QDateTime(); }
QString Backup::when(const QString &id, const QDateTime &now0) {
    const QDateTime t = stamp(id), now = now0.isValid() ? now0 : QDateTime::currentDateTime();
    if (!t.isValid()) return {};
    const QLocale l = bcLocale(); const QString h = bcHour(t.time()); const qint64 d = t.date().daysTo(now.date());
    if (d == 0) return tr("hoy, %1").arg(h);
    if (d == 1) return tr("ayer, %1").arg(h);
    return l.toString(t.date(), t.date().year() == now.date().year() ? tr("d 'de' MMMM") : tr("d 'de' MMMM 'de' yyyy")) + ", " + h;
}
QString Backup::summary() const {
    if (!configured()) return tr("Sin configurar");
    if (running()) {
        const QString e = m_state.value("estado").toString();
        if (e == "preparando") return tr("Preparando la copia…");
        if (e == "limpiando") return tr("Terminando…");
        const int left = m_state.value("resta").toInt(), pct = m_state.value("pct").toInt();
        return left < 1 ? tr("Copiando: %1 %").arg(pct) : left < 90 ? tr("Copiando: %1 %, menos de 2 minutos").arg(pct)
             : left < 5400 ? tr("Copiando: %1 %, unos %2 minutos").arg(pct).arg(qRound(left / 60.0)) : tr("Copiando: %1 %, unas %2 horas").arg(pct).arg(qRound(left / 3600.0));
    }
    if (m_state.value("estado") == "error") {
        const QString e = m_state.value("error").toString();
        return e == "sin-sitio" ? tr("No cabe en el disco") : e == "sin-permiso" ? tr("No se puede escribir en el disco") : tr("La última copia no terminó");
    }
    if (!lastText().isEmpty()) return tr("Última copia: %1").arg(lastText());
    return present() ? tr("Aún no hay copias") : tr("Conecta «%1»").arg(m_name);
}

// ---- Discos ----------------------------------------------------------------------------------------------------
ObjectMirror *Backup::mirror() {
    if (!m_mirror) { m_mirror = new ObjectMirror("org.freedesktop.UDisks2", "/org/freedesktop/UDisks2", this, true); connect(m_mirror, &ObjectMirror::changed, this, &Backup::scanDisks); }
    return m_mirror;
}
void Backup::setWatching(bool on) {
    if (on == m_watchDisks) return;
    m_watchDisks = on;
    // En la vuelta siguiente: quien lo pone (un Binding de Ajustes) depende también de lo que esto cambia
    QMetaObject::invokeMethod(this, [this] { emit changed(); if (m_watchDisks) { mirror(); scanDisks(); } }, Qt::QueuedConnection);
}
static QString driveName(const QVariantMap &d) {      // muchos discos repiten la marca en el modelo («Samsung» «Samsung T7»)
    const QString brand = d.value("Vendor").toString().trimmed(), model = d.value("Model").toString().trimmed();
    return model.startsWith(brand, Qt::CaseInsensitive) ? model : (brand + ' ' + model).trimmed();
}
QVariantList Backup::candidates(const DbusObjects &o) {
    QVariantList out;
    const QVariantList seen = Volumes::read(o, {});                       // las unidades externas con formato, con su nombre
    for (const QVariant &v : seen) {
        QVariantMap m = v.toMap();
        if (m.value("kind") == "cd" || m.value("size").toDouble() < 1e9) continue;
        const QString type = o.value(QDBusObjectPath(m.value("id").toString())).value(kBlock).value("IdType").toString();
        m["ready"] = QStringList{"ext4", "btrfs", "xfs", "f2fs"}.contains(type); m["type"] = type;
        out << m;
    }
    // Discos externos nuevos, sin nada dentro
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        const QVariantMap b = it->value(kBlock);
        if (b.isEmpty() || it->contains(kFs) || it->contains(kTable) || it->contains(kPart) || !b.value("IdUsage").toString().isEmpty() || b.value("HintIgnore").toBool() || b.value("ReadOnly").toBool()) continue;
        const QString drive = b.value("Drive").value<QDBusObjectPath>().path();
        const QVariantMap d = o.value(QDBusObjectPath(drive)).value(kDrive);
        if (d.isEmpty() || d.value("Optical").toBool() || b.value("Size").toULongLong() < 1000000000ULL) continue;
        if (!d.value("Removable").toBool() && d.value("ConnectionBus").toString() != "usb" && d.value("ConnectionBus").toString() != "ieee1394") continue;
        out << QVariantMap{{"id", it.key().path()}, {"name", driveName(d)}, {"size", double(b.value("Size").toULongLong())}, {"mounted", false}, {"ready", false}, {"type", ""}, {"uuid", ""}, {"drive", drive}, {"kind", "usb"}};
    }
    return out;
}
void Backup::scanDisks() {
    QVariantList l = candidates(m_mirror->objects());
    for (QVariant &v : l) {
        QVariantMap m = v.toMap();
        const QString size = bcLocale().formattedDataSize(qint64(m.value("size").toDouble()), 0, QLocale::DataSizeSIFormat);
        m["sizeText"] = size; const QString p = m.value("path").toString();
        if (m.value("ready").toBool() && !p.isEmpty() && !QFileInfo(p).isWritable() && !QFileInfo::exists(p + '/' + kRoot)) m["ready"] = false;
        const bool old = !p.isEmpty() && QFileInfo::exists(p + '/' + kRoot);
        if (m.value("locked").toBool()) m["note"] = tr("%1 · cifrado: ábrelo para usarlo").arg(size);
        else m["note"] = old ? tr("%1 · ya tiene copias de BC OS").arg(size) : m.value("ready").toBool() ? size : tr("%1 · hay que borrarlo para usarlo").arg(size);
        v = m;
    }
    // El que se está preparando se queda como estaba: por dentro pasa por vacío, cerrado y abierto, y su fila iba y venía
    if (!m_preparing.isEmpty()) for (int at = 0; at < m_disks.size(); ++at) {
        const QVariantMap keep = m_disks[at].toMap(); if (keep.value("id") != m_preparing) continue;
        const QString disk = keep.value("crypt").toString().isEmpty() ? m_preparing : keep.value("crypt").toString();
        l.removeIf([&](const QVariant &v) { const QVariantMap m = v.toMap(); return m.value("id") == m_preparing || m.value("id") == disk || m.value("crypt") == disk; });
        l.insert(qMin(at, int(l.size())), keep); break;
    }
    if (l != m_disks) { m_disks = l; emit disksChanged(); }
}
void Backup::setFs(const QString &uuid, const QString &name, const QString &crypt) {
    m_uuid = uuid; m_name = name; m_crypt = crypt;
    if (m_machine.isEmpty()) m_machine = QSysInfo::machineHostName().section('.', 0, 0);
    if (m_machine.isEmpty()) m_machine = "BC OS";
    m_machine.replace('/', '-');
    m_state.clear(); QFile::remove(statePath()); m_toldError.clear();
    writeConf();
    if (m_volumes) { connect(m_volumes, &Volumes::changed, this, &Backup::locate, Qt::UniqueConnection); m_volumes->list(); }
    locate();
}
void Backup::use(const QString &id) {
    for (const QVariant &v : std::as_const(m_disks)) {
        const QVariantMap m = v.toMap(); if (m.value("id") != id || !m.value("ready").toBool()) continue;
        m_error.clear(); emit disksChanged();
        const QString uuid = m.value("uuid").toString(), name = m.value("name").toString(), crypt = m.value("cryptUuid").toString();
        const auto go = [this, uuid, name, crypt] { setFs(uuid, name, crypt); QTimer::singleShot(600, this, [this] { locate(); start(); }); };
        if (m.value("mounted").toBool()) go();
        else mirror()->call(id, kFs, "Mount", {QVariantMap()}, [this, go](bool ok) { if (ok) go(); else { m_error = tr("No se ha podido abrir el disco."); emit disksChanged(); } }, 60000);
        return;
    }
}
void Backup::erase(const QString &id, const QString &pass) {
    QVariantMap m;
    for (const QVariant &v : std::as_const(m_disks)) if (v.toMap().value("id") == id) m = v.toMap();     // solo uno de los externos que se han enseñado
    if (m.isEmpty() || !m_preparing.isEmpty()) return;
    m_preparing = id; m_error.clear(); emit disksChanged();
    const QString crypt = m.value("crypt").toString(), disk = crypt.isEmpty() ? id : crypt;                  // abierto y cifrado: se borra el disco, no lo de dentro
    const auto fail = [this](const QString &e) { m_preparing.clear(); m_error = e; scanDisks(); emit disksChanged(); };
    const auto busy = [fail] { fail(tr("Algún programa está usando el disco. Cierra sus archivos y vuelve a intentarlo.")); };
    const auto format = [this, disk, pass, fail] {
        const QString label = QStringLiteral("Copias BC OS");       // ext4 admite 16 bytes
        QVariantMap opt{{"label", label}, {"take-ownership", true}, {"update-partition-type", true}};
        if (!pass.isEmpty()) { opt["encrypt.passphrase"] = pass; opt["encrypt.type"] = QStringLiteral("luks2"); }
        mirror()->call(disk, kBlock, "Format", {QStringLiteral("ext4"), opt}, [this, disk, pass, label, fail](bool ok) {
            if (!ok) { fail(tr("No se ha podido borrar el disco. Puede que otro programa lo esté usando.")); return; }
            m_mirror->fetch();
            auto *t = new QTimer(this); t->setInterval(400);
            // El volumen nuevo (el de dentro, si va cifrado) llega con el aviso de cambio; si ya lo ha montado el panel, da igual
            connect(t, &QTimer::timeout, this, [this, disk, pass, label, fail, t, n = 0, k = 0]() mutable {
                const DbusObjects &o = m_mirror->objects(); const DbusIfaces outer = o.value(QDBusObjectPath(disk));
                const QString in = pass.isEmpty() ? disk : outer.value(kCrypt).value("CleartextDevice").value<QDBusObjectPath>().path();
                const DbusIfaces i = o.value(QDBusObjectPath(in)); const QString uuid = i.value(kBlock).value("IdUUID").toString();
                if (i.value(kBlock).value("IdType").toString() == "ext4" && !uuid.isEmpty() && (pass.isEmpty() || in != disk)) {
                    // Montado antes de seguir; si udisks aún no sabe de quién es (recién abierto), se le vuelve a pedir, sin preguntar a nadie
                    const bool up = !Volumes::mountPoints(i.value(kFs).value("MountPoints")).isEmpty();
                    if (!up && k < 40) { if (k % 5 == 0) m_mirror->call(in, kFs, "Mount", {QVariantMap{{"auth.no_user_interaction", true}}}, {}, 60000); ++k; m_mirror->fetch(); return; }
                    t->deleteLater(); m_preparing.clear(); emit disksChanged();
                    const QString luks = pass.isEmpty() ? QString() : outer.value(kBlock).value("IdUUID").toString();
                    if (!luks.isEmpty()) Keychain::keep(tr("Disco cifrado «%1»").arg(label), Keychain::account(luks, "disco"), pass);
                    setFs(uuid, label, luks); QTimer::singleShot(600, this, [this] { scanDisks(); locate(); start(); });
                } else if (++n > 40) { t->deleteLater(); fail(tr("El disco se ha borrado, pero no se reconoce. Desconéctalo y vuelve a conectarlo.")); }
                else m_mirror->fetch();
            });
            t->start();
        }, 20 * 60000);
    };
    // Lo que esté abierto se cierra antes: se desmonta y, si iba cifrado, se le echa la llave
    const auto lock = [this, crypt, format, busy, open = !m.value("locked").toBool()] {
        if (crypt.isEmpty() || !open) format();
        else mirror()->call(crypt, kCrypt, "Lock", {QVariantMap()}, [format, busy](bool ok) { if (ok) format(); else busy(); }, 60000);
    };
    if (m.value("mounted").toBool()) mirror()->call(id, kFs, "Unmount", {QVariantMap()}, [lock, busy](bool ok) { if (ok) lock(); else busy(); }, 120000);
    else lock();
}
void Backup::forget() { stop(); m_uuid.clear(); m_name.clear(); m_crypt.clear(); m_mount.clear(); m_copies.clear(); m_state.clear(); QFile::remove(statePath()); writeConf(); emit copiesChanged(); }

// ---- Mirar las copias ------------------------------------------------------------------------------------------
void Backup::setSource(int i) { if (i != m_source && i >= 0 && i < m_sources.size()) { m_source = i; loadCopies(); } }
void Backup::loadCopies() {
    locate();
    QVariantList src, out;
    const QString user = qEnvironmentVariable("USER", QDir::home().dirName());      // «bc-copias» usa el de «id -un»: es el mismo
    if (present()) {
        const QDir root(m_mount + '/' + kRoot);
        for (const QString &pc : root.entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name))
            for (const QString &u : QDir(root.filePath(pc)).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
                const QVariantMap s{{"dir", root.filePath(pc) + '/' + u}, {"name", u == user ? pc : tr("%1, de %2").arg(pc, u)}, {"own", pc == m_machine && u == user}};
                if (s.value("own").toBool()) src.prepend(s); else src << s;
            }
        m_source = src.isEmpty() ? 0 : qBound(0, m_source, int(src.size()) - 1);
        if (!src.isEmpty()) for (const QString &id : QDir(src[m_source].toMap().value("dir").toString()).entryList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name)) {
            const QDateTime t = stamp(id); if (!t.isValid()) continue;
            const QLocale l = bcLocale(); QString text = when(id); text[0] = text[0].toUpper();
            out << QVariantMap{{"id", id}, {"text", text}, {"monthName", l.toString(t.date(), "MMMM")}};
        }
    }
    m_sources = src; m_copies = out; emit copiesChanged();
}
QString Backup::pathOf(const QString &id, const QString &rel) const {
    // Nada de «..»: siempre dentro de la carpeta personal o de la copia
    QStringList parts = rel.split('/', Qt::SkipEmptyParts); parts.removeAll(".."); parts.removeAll(".");
    const QString r = '/' + parts.join('/');
    if (id.isEmpty()) return QDir::cleanPath(QDir::homePath() + r);
    if (!idRe().match(id).hasMatch() || m_source >= m_sources.size()) return {};
    return QDir::cleanPath(m_sources[m_source].toMap().value("dir").toString() + '/' + id + '/' + kInside + r);
}
QVariantList Backup::list(const QString &dir) {
    QVariantList out; const QDate today = QDate::currentDate();
    QFileInfoList l = QDir(dir).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot, QDir::NoSort);
    std::sort(l.begin(), l.end(), [](const QFileInfo &a, const QFileInfo &b) { return a.fileName().localeAwareCompare(b.fileName()) < 0; });
    out.reserve(l.size());
    for (const QFileInfo &f : std::as_const(l))
        out << QVariantMap{{"name", f.fileName()}, {"path", f.absoluteFilePath()}, {"kind", FileBrowser::kindFor(f)}, {"dir", f.isDir()}, {"size", FileBrowser::sizeText(f.size(), f.isDir())}, {"when", FileBrowser::whenText(f.lastModified(), today, bcHours24)}};
    return out;
}
void Backup::ls(const QString &id, const QString &rel) {
    const QString dir = pathOf(id, rel); QPointer<Backup> self(this);
    QThreadPool::globalInstance()->start([self, id, rel, dir] {
        const bool ok = QFileInfo(dir).isDir(); const QVariantList l = ok ? list(dir) : QVariantList();
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, id, rel, ok, l] { if (self) emit self->listed(id, rel, ok, l); });
    });
}
// Lo que distingue una versión de una carpeta: nombres, tamaños y fechas (rsync las conserva)
QString Backup::signature(const QString &dir, const QStringList &names) {
    QStringList s;
    if (!QFileInfo(dir).isDir()) return QStringLiteral("-");
    const auto add = [&](const QFileInfo &f) { s << (f.exists() || f.isSymLink() ? f.fileName() + '|' + (f.isDir() ? "d" + (names.isEmpty() ? QString() : QString::number(f.lastModified().toSecsSinceEpoch())) : QString::number(f.size()) + '|' + QString::number(f.lastModified().toSecsSinceEpoch())) : f.fileName() + "|no"); };
    if (names.isEmpty()) { for (const QFileInfo &f : QDir(dir).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot, QDir::Name)) add(f); }
    else for (const QString &n : names) add(QFileInfo(dir + '/' + n));
    return s.join('\n');
}
void Backup::seek(const QString &from, const QString &rel, const QStringList &names, int dir) {
    // Orden: copias de la más antigua a la última y, al final, «ahora»
    QStringList ids, dirs; for (const QVariant &v : std::as_const(m_copies)) ids << v.toMap().value("id").toString();
    ids << QString(); for (const QString &i : std::as_const(ids)) dirs << pathOf(i, rel);
    const int at = ids.indexOf(from); QPointer<Backup> self(this);
    if (at < 0) return;
    QThreadPool::globalInstance()->start([self, ids, dirs, names, at, dir] {
        const QString now = signature(dirs[at], names); int hit = -1;
        for (int i = at + dir; i >= 0 && i < ids.size(); i += dir) { const QString s = signature(dirs[i], names); if (s != now && s != "-" && !(names.size() == 1 && s.endsWith("|no"))) { hit = i; break; } }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, hit, id = hit < 0 ? QString() : ids[hit]] { if (self) emit self->found(id, hit >= 0); });
    });
}

// ---- Recuperar -------------------------------------------------------------------------------------------------
QStringList Backup::conflicts(const QString &id, const QString &rel, const QStringList &names) const {
    QStringList out; const QString a = pathOf(id, rel), b = pathOf({}, rel);
    for (const QString &n : names) if (QFileInfo f(b + '/' + n); (f.exists() || f.isSymLink()) && signature(a, {n}) != signature(b, {n})) out << n;
    return out;
}
QString Backup::keepName(const QString &path, const QString &id) {
    const QFileInfo f(path); const QString d = bcLocale().toString(stamp(id).date(), tr("d MMM yyyy")).remove('.');
    const QString ext = !f.isDir() && !f.completeBaseName().isEmpty() && !f.suffix().isEmpty() ? '.' + f.suffix() : QString();
    const QString base = ext.isEmpty() ? f.fileName() : f.completeBaseName();
    QString to = f.absolutePath() + '/' + base + " (" + d + ")" + ext;
    for (int n = 2; QFileInfo::exists(to); ++n) to = f.absolutePath() + '/' + base + " (" + d + ") " + QString::number(n) + ext;
    return to;
}
void Backup::restore(const QString &id, const QString &rel, const QStringList &names, const QString &mode) {
    if (m_restoring || id.isEmpty() || names.isEmpty()) return;
    const QString from = pathOf(id, rel), to = pathOf({}, rel); if (from.isEmpty()) return;
    m_restoring = true; emit restoringChanged();
    QPointer<Backup> self(this);
    QThreadPool::globalInstance()->start([self, id, from, to, names, mode] {
        int ok = 0; QString error; QDir().mkpath(to);
        for (const QString &n : names) {
            if (n.contains('/') || n == ".." || n == ".") continue;
            const QString s = from + '/' + n; QString d = to + '/' + n;
            const QFileInfo now(d); const bool there = now.exists() || now.isSymLink();
            if (there && signature(from, {n}) == signature(to, {n}) && !now.isDir()) { ++ok; continue; }      // ya es esa misma versión
            if (there && mode == "omitir") continue;
            if (there && mode == "ambos") d = keepName(d, id);
            // Primero se copia entero al lado; lo que había va a la papelera solo cuando lo nuevo ya está
            const QString part = to + "/.recuperando-" + n;
            QProcess::execute("rm", {"-rf", "--", part});
            QProcess cp; cp.start("cp", {"-a", "--reflink=auto", "--", s, part});
            if (!cp.waitForStarted(5000) || !cp.waitForFinished(-1) || cp.exitCode() != 0) {
                error = QString::fromUtf8(cp.readAllStandardError()).contains("No space left") ? tr("No hay sitio en el equipo.") : tr("No se ha podido recuperar «%1».").arg(n);
                QProcess::execute("rm", {"-rf", "--", part}); break;
            }
            if (there && mode == "sustituir") { bool out = false; QMetaObject::invokeMethod(QCoreApplication::instance(), [d, &out] { FileBrowser b; out = b.trashFile(d); }, Qt::BlockingQueuedConnection); if (!out) { error = tr("No se ha podido mover «%1» a la papelera.").arg(n); QProcess::execute("rm", {"-rf", "--", part}); break; } }
            if (QFile::rename(part, d)) ++ok; else { error = tr("No se ha podido recuperar «%1».").arg(n); break; }
        }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [self, ok, error] { if (!self) return; self->m_restoring = false; emit self->restoringChanged(); emit self->restored(ok, error); });
    });
}
void Backup::restoreAll(const QString &id) {
    const QString from = pathOf(id, {}); if (m_restoring || id.isEmpty() || from.isEmpty()) return;
    m_restoring = true; emit restoringChanged();
    // No borra nada: lo que se sustituye queda aparte, en una carpeta con la fecha
    const QString aside = QDir::homePath() + '/' + tr("Antes de recuperar %1").arg(QDateTime::currentDateTime().toString("yyyy-MM-dd HH.mm"));
    Proc::run(this, "rsync", {"-aHAX", "--backup", "--backup-dir=" + aside, from + '/', QDir::homePath() + '/'}, [this](int code, const QString &, const QString &) {
        m_restoring = false; emit restoringChanged(); emit restored(code == 0 || code == 23 || code == 24 ? 1 : 0, code == 0 || code == 23 || code == 24 ? QString() : tr("No se ha podido recuperar todo."));
    }, 12 * 3600 * 1000);
}
