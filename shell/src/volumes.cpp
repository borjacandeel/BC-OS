#include "volumes.h"
#include "live.h"
#include "keychain.h"
#include <QDBusArgument>
#include <QFile>
#include <utility>
#include <QFileInfo>
#include <QLocale>
#include <QSocketNotifier>
#include <fcntl.h>
#include <unistd.h>

static const QString kSvc = QStringLiteral("org.freedesktop.UDisks2");
static const QString kBlock = QStringLiteral("org.freedesktop.UDisks2.Block");
static const QString kFs = QStringLiteral("org.freedesktop.UDisks2.Filesystem");
static const QString kDrive = QStringLiteral("org.freedesktop.UDisks2.Drive");
static const QString kPart = QStringLiteral("org.freedesktop.UDisks2.Partition");
static const QString kJob = QStringLiteral("org.freedesktop.UDisks2.Job");
static const QString kCrypt = QStringLiteral("org.freedesktop.UDisks2.Encrypted");

// MountPoints es «aay»: rutas acabadas en \0
QStringList Volumes::mountPoints(const QVariant &v) {
    QStringList r;
    const QByteArrayList l = v.canConvert<QDBusArgument>() ? qdbus_cast<QByteArrayList>(v) : v.value<QByteArrayList>();
    for (const QByteArray &b : l) if (const QString s = QString::fromUtf8(b.constData()); !s.isEmpty()) r << s;
    return r;
}
static bool ofSystem(const QString &p) {
    return p == "/" || p == "/boot" || p.startsWith("/boot/") || p == "/efi" || p == "/home" || p == "/usr" || p == "/var" || p.startsWith("/run/archiso");
}
static QString objPath(const QVariant &v) { return v.value<QDBusObjectPath>().path(); }
// Disco cifrado del que sale este volumen ya abierto («» si no está cifrado)
static QString backing(const QVariantMap &block) { const QString p = objPath(block.value("CryptoBackingDevice")); return p.size() > 1 ? p : QString(); }
static QString driveOf(const DbusObjects &o, const QVariantMap &block) {
    const QString b = backing(block);
    return objPath(b.isEmpty() ? block.value("Drive") : o.value(QDBusObjectPath(b)).value(kBlock).value("Drive"));
}

QVariantList Volumes::read(const DbusObjects &o, const QByteArray &mountinfo) {
    // Discos con el propio sistema (también BC OS instalado o arrancado desde un USB): no son unidades externas
    QSet<QString> sys;
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        if (!it->contains(kFs)) continue;
        for (const QString &p : Volumes::mountPoints(it->value(kFs).value("MountPoints"))) if (ofSystem(p)) sys << driveOf(o, it->value(kBlock));
    }
    QVariantList out;
    for (auto it = o.cbegin(); it != o.cend(); ++it) {
        if (!it->contains(kBlock)) continue;
        const QVariantMap b = it->value(kBlock);
        // Un disco cifrado y cerrado también sale: al abrirlo pide la contraseña. Abierto, sale lo que lleva dentro
        const bool locked = b.value("IdUsage").toString() == "crypto" && b.value("IdType").toString() == "crypto_LUKS" && objPath(it->value(kCrypt).value("CleartextDevice")).size() <= 1;
        if (!it->contains(kFs) && !locked) continue;
        const QString drive = driveOf(o, b);
        const QVariantMap d = o.value(QDBusObjectPath(drive)).value(kDrive);
        if (d.isEmpty() || sys.contains(drive) || b.value("HintIgnore").toBool() || (!locked && b.value("IdUsage").toString() != "filesystem")) continue;
        if (it->value(kPart).value("Type").toString().toLower() == "c12a7328-f81f-11d2-ba4b-00a0c93ec93b") continue;   // partición EFI
        const QString bus = d.value("ConnectionBus").toString();
        const bool optical = d.value("Optical").toBool();
        if (!optical && !d.value("Removable").toBool() && !d.value("MediaRemovable").toBool() && bus != "usb" && bus != "sdio" && bus != "ieee1394") continue;
        const QStringList mp = mountPoints(it->value(kFs).value("MountPoints"));
        const quint64 size = b.value("Size").toULongLong();
        QString name = b.value("IdLabel").toString().trimmed();
        if (name.isEmpty()) name = b.value("HintName").toString().trimmed();
        if (name.isEmpty() && locked) name = tr("Disco de %1").arg(QLocale().formattedDataSize(qint64(size), 0, QLocale::DataSizeSIFormat));
        if (name.isEmpty()) name = optical ? tr("Disco") : tr("Unidad de %1").arg(QLocale().formattedDataSize(qint64(size), 0, QLocale::DataSizeSIFormat));
        out << QVariantMap{{"id", it.key().path()}, {"name", name}, {"path", mp.value(0)}, {"mounted", !mp.isEmpty()}, {"size", double(size)},
                           {"kind", optical ? "cd" : bus == "sdio" || d.value("Media").toString().startsWith("flash") ? "tarjeta" : "usb"},
                           {"canEject", true}, {"drive", drive}, {"uuid", b.value("IdUUID")}, {"locked", locked},
                           {"crypt", locked ? it.key().path() : backing(b)}, {"cryptUuid", locked || backing(b).isEmpty() ? QVariant(QString()) : o.value(QDBusObjectPath(backing(b))).value(kBlock).value("IdUUID")}};
    }
    // Carpetas compartidas de la máquina virtual y de red: «… punto … - tipo origen …»
    for (const QByteArray &l : mountinfo.split('\n')) {
        const int cut = l.indexOf(" - ");
        if (cut < 0) continue;
        const QByteArray type = l.mid(cut + 3).split(' ').value(0);
        if (!QByteArrayList{"vboxsf", "virtiofs", "fuse.vmhgfs-fuse", "fuse.sshfs", "cifs", "smb3", "nfs", "nfs4"}.contains(type)) continue;
        QString p = QString::fromUtf8(l.left(cut).split(' ').value(4));
        p.replace("\\040", " ").replace("\\011", "\t").replace("\\134", "\\");
        if (p.isEmpty() || ofSystem(p)) continue;
        QString n = QFileInfo(p).fileName();
        if (type == "vboxsf" && n.startsWith("sf_")) n = n.mid(3);
        out << QVariantMap{{"id", "red:" + p}, {"name", n}, {"path", p}, {"mounted", true}, {"size", 0.0}, {"kind", "red"}, {"canEject", false}, {"drive", ""}, {"uuid", ""}};
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) { return a.toMap().value("name").toString().localeAwareCompare(b.toMap().value("name").toString()) < 0; });
    return out;
}

Volumes::Volumes(QObject *parent) : QObject(parent) {}
void Volumes::begin() {
    if (m_mirror) return;
    m_mirror = new ObjectMirror(kSvc, "/org/freedesktop/UDisks2", this, true);
    connect(m_mirror, &ObjectMirror::changed, this, &Volumes::refresh);
    // El núcleo avisa (POLLPRI) cada vez que se monta o desmonta algo
    m_mounts = ::open("/proc/self/mountinfo", O_RDONLY | O_CLOEXEC);
    if (m_mounts >= 0) {
        auto *n = new QSocketNotifier(m_mounts, QSocketNotifier::Exception, this);
        connect(n, &QSocketNotifier::activated, this, &Volumes::refresh);
        connect(this, &QObject::destroyed, [fd = m_mounts] { ::close(fd); });
    }
    refresh();
}
QVariantList Volumes::list() { begin(); return m_list; }
void Volumes::setAutomount(bool on) { m_auto = on && !sesionLive(); if (on) begin(); }   // en el USB de instalación no

void Volumes::refresh() {
    QByteArray mi;
    if (m_mounts >= 0) {
        ::lseek(m_mounts, 0, SEEK_SET);
        char buf[16384];
        for (ssize_t n; (n = ::read(m_mounts, buf, sizeof buf)) > 0;) mi.append(buf, int(n));
    }
    const QVariantList now = read(m_mirror->objects(), mi);
    QSet<QString> ids;
    for (const QVariant &v : now) ids << v.toMap().value("id").toString();
    if (m_auto && m_mirror->live())
        for (const QVariant &v : m_list) {      // se ha quitado sin expulsar
            const QVariantMap m = v.toMap();
            const QString id = m.value("id").toString();
            if (m.value("mounted").toBool() && m.value("kind") != "red" && !ids.contains(id) && !m_leaving.contains(id))
                emit notice(tr("Disco no expulsado correctamente"), tr("Expulsa «%1» antes de desconectarlo para no perder datos.").arg(m.value("name").toString()));
        }
    m_leaving.intersect(ids);
    if (now != m_list) { m_list = now; emit changed(); }
    if (!m_want.isEmpty() && m_mirror->live()) QMetaObject::invokeMethod(this, [this, id = std::exchange(m_want, {})] { open(id); }, Qt::QueuedConnection);
    if (!m_auto) return;
    QSet<QString> keys;
    for (const QVariant &v : now) {             // montar una sola vez por conexión: lo que se expulsa no se vuelve a montar
        const QVariantMap m = v.toMap();
        const QString id = m.value("id").toString(), key = id + m.value("uuid").toString();
        keys << key;
        // Abierto cuenta como ya visto: al cerrarlo (expulsar una tarjeta) no se vuelve a abrir solo
        if (const QString in = m.value("cryptUuid").toString(); !in.isEmpty()) { const QString k = m.value("crypt").toString() + in; keys << k; m_seen << k; }
        if (m_seen.contains(key) || m.value("kind") == "red") continue;
        // Con la pantalla bloqueada no se monta nada; al desbloquear, sí
        if (QFile::exists(qEnvironmentVariable("XDG_RUNTIME_DIR") + "/bc-bloqueado")) { QTimer::singleShot(3000, this, &Volumes::refresh); keys.remove(key); continue; }
        m_seen << key;
        if (m.value("locked").toBool()) {       // cifrada: se abre sola si su contraseña está en el llavero
            Keychain::ask(this, Keychain::account(m.value("uuid").toString(), "disco"), [this, id, name = m.value("name").toString()](const QString &pass) {
                if (pass.isEmpty()) tellLocked(id, name);
                else unlock(id, pass, false, false, false); });
            continue;
        }
        if (!m.value("mounted").toBool())
            mount(id, !m.value("crypt").toString().isEmpty(), [this, name = m.value("name").toString()](bool ok) {
                if (!ok) emit notice(tr("No se ha podido abrir «%1»").arg(name), tr("Puede estar dañada o tener un formato que no se reconoce.")); });
    }
    m_seen.intersect(keys);
}
// Montar sin que salga la ventana de administrador. Al abrir un disco cifrado, el volumen aparece un instante antes de que
// udisks apunte quién lo ha abierto, y hasta entonces lo toma por un disco del sistema: se vuelve a intentar, sin preguntar.
void Volumes::mount(const QString &id, bool crypt, std::function<void(bool)> done, int tries) {
    m_mirror->call(id, kFs, "Mount", {QVariantMap{{"auth.no_user_interaction", true}}}, [this, id, crypt, done, tries](bool ok) {
        if (ok || find(id).value("mounted").toBool()) { done(true); return; }
        if (!crypt || tries >= 5 || find(id).isEmpty()) { done(false); return; }
        QTimer::singleShot(400, this, [this, id, crypt, done, tries] { mount(id, crypt, done, tries + 1); });
    }, 60000);
}
// Avisar de un disco cifrado, si de verdad se queda cerrado: mientras se está preparando (Ajustes ▸ Copias u otra app)
// también se ve así un momento, y avisar entonces confunde
void Volumes::tellLocked(const QString &id, const QString &name) {
    QTimer::singleShot(1200, this, [this, id, name] {
        if (!find(id).value("locked").toBool()) return;
        const DbusObjects &o = m_mirror->objects();
        for (auto it = o.cbegin(); it != o.cend(); ++it) {
            const QVariant v = it->value(kJob).value("Objects");
            const auto on = v.canConvert<QDBusArgument>() ? qdbus_cast<QList<QDBusObjectPath>>(v) : v.value<QList<QDBusObjectPath>>();
            if (on.contains(QDBusObjectPath(id))) { tellLocked(id, name); return; }
        }
        emit notice(tr("«%1» está cifrado").arg(name), tr("Ábrelo en Archivos para escribir su contraseña."));
    });
}
QVariantMap Volumes::find(const QString &id) const {
    for (const QVariant &v : m_list) if (v.toMap().value("id").toString() == id) return v.toMap();
    return {};
}
QString Volumes::idOf(const QString &path) {
    for (const QVariant &v : list()) {
        const QString p = v.toMap().value("path").toString();
        if (!p.isEmpty() && (path == p || path.startsWith(p + '/'))) return v.toMap().value("id").toString();
    }
    return {};
}
void Volumes::open(const QString &id) {
    begin();
    const QVariantMap m = find(id);
    m_want = m.isEmpty() && !(m_mirror && m_mirror->live()) ? id : QString();     // ventana recién abierta: en cuanto llegue la lista
    if (m.isEmpty()) return;
    if (m.value("mounted").toBool()) { emit opened(id, m.value("path").toString()); return; }
    if (m.value("locked").toBool()) {
        Keychain::ask(this, Keychain::account(m.value("uuid").toString(), "disco"), [this, id, name = m.value("name").toString()](const QString &pass) {
            if (pass.isEmpty()) emit passwordNeeded(id, name, false); else unlock(id, pass, false, true); });
        return;
    }
    const auto done = [this, id, name = m.value("name").toString()](bool ok) {
        if (!ok) { emit notice(tr("No se ha podido abrir «%1»").arg(name), tr("Puede estar dañada o tener un formato que no se reconoce.")); return; }
        // La ruta llega con el aviso de cambio: se espera un momento
        QTimer::singleShot(400, this, [this, id] { if (const QString p = find(id).value("path").toString(); !p.isEmpty()) emit opened(id, p); });
    };
    // Lo pide la persona: si de verdad hace falta permiso de administrador, aquí sí se pregunta
    mount(id, !m.value("crypt").toString().isEmpty(), [this, id, done](bool ok) { if (ok) done(true); else m_mirror->call(id, kFs, "Mount", {QVariantMap()}, done, 60000); });
}
void Volumes::unlock(const QString &id, const QString &pass, bool remember, bool show, bool ask) {
    begin();
    const QVariantMap m = find(id);
    if (pass.isEmpty()) return;
    // Quien no ha pedido la lista (Ajustes ▸ Copias) llega antes que ella: se espera, no se calla
    if (m.isEmpty() && !m_mirror->live()) {
        connect(m_mirror, &ObjectMirror::changed, this, [this, id, pass, remember, show, ask] { if (m_mirror->live()) unlock(id, pass, remember, show, ask); else emit gone(id); }, Qt::SingleShotConnection);
        return;
    }
    if (m.isEmpty()) { emit gone(id); return; }
    if (!m.value("locked").toBool()) { emit unlocked(id); return; }              // ya está abierto
    // Al conectarlo se prueba en silencio; si lo pide la persona y el disco es del equipo, puede salir la ventana de administrador
    const QVariantMap how = ask ? QVariantMap() : QVariantMap{{"auth.no_user_interaction", true}};
    m_mirror->call(id, kCrypt, "Unlock", {pass, how}, [this, id, pass, remember, show, ask, uuid = m.value("uuid").toString(), name = m.value("name").toString()](bool ok) {
        if (!ok) {
            if (!ask) tellLocked(id, name);
            else if (m_mirror->error().contains("NotAuthorized")) emit denied(id);
            else emit passwordNeeded(id, name, true);
            return;
        }
        if (remember) Keychain::keep(tr("Disco cifrado «%1»").arg(name), Keychain::account(uuid, "disco"), pass);
        emit unlocked(id);
        // El volumen de dentro llega con el aviso de cambio; el panel lo monta, y si no hay panel, se monta aquí
        auto *t = new QTimer(this); t->setInterval(200);
        connect(t, &QTimer::timeout, this, [this, id, show, t, n = 0]() mutable {
            for (const QVariant &v : std::as_const(m_list)) if (const QVariantMap o = v.toMap(); o.value("crypt") == id && !o.value("locked").toBool()) {
                t->deleteLater(); if (show || !m_auto) open(o.value("id").toString()); return; }
            if (++n > 50) t->deleteLater(); else m_mirror->fetch();
        });
        t->start();
    }, 60000);
}
void Volumes::eject(const QString &id) {
    const QVariantMap m = find(id);
    if (!m.value("canEject").toBool()) return;
    // Se expulsa el disco entero: antes hay que desmontar todas sus particiones
    QStringList blocks, crypts;
    for (const QVariant &v : m_list) if (const QVariantMap o = v.toMap(); o.value("drive") == m.value("drive")) {
        if (o.value("mounted").toBool()) blocks << o.value("id").toString();
        if (!o.value("locked").toBool() && !o.value("crypt").toString().isEmpty()) crypts << o.value("crypt").toString();
    }
    for (const QVariant &v : m_list) if (v.toMap().value("drive") == m.value("drive")) m_leaving << v.toMap().value("id").toString();
    unmountNext(m.value("drive").toString(), blocks, crypts, m.value("name").toString());
}
void Volumes::unmountNext(const QString &drive, QStringList blocks, QStringList crypts, const QString &name) {
    if (!blocks.isEmpty()) {
        const QString b = blocks.takeFirst();
        m_mirror->call(b, kFs, "Unmount", {QVariantMap()}, [this, drive, blocks, crypts, name](bool ok) {
            if (ok) { unmountNext(drive, blocks, crypts, name); return; }
            m_leaving.clear();
            emit notice(tr("«%1» no se ha expulsado").arg(name), tr("Algún programa la está usando. Cierra sus archivos y vuelve a intentarlo."));
        }, 120000);                              // espera a que se escriba todo lo pendiente
        return;
    }
    if (!crypts.isEmpty()) {       // lo cifrado se cierra antes de apagar el disco
        const QString c = crypts.takeFirst();
        m_mirror->call(c, kCrypt, "Lock", {QVariantMap()}, [this, drive, crypts, name](bool) { unmountNext(drive, {}, crypts, name); }, 60000);
        return;
    }
    const QVariantMap d = m_mirror->objects().value(QDBusObjectPath(drive)).value(kDrive);
    // Los CD y las tarjetas se expulsan; las memorias USB se apagan, y así desaparecen como en macOS
    if (d.value("CanPowerOff").toBool() && !d.value("Optical").toBool()) m_mirror->call(drive, kDrive, "PowerOff", {QVariantMap()});
    else m_mirror->call(drive, kDrive, "Eject", {QVariantMap()});
}
