#include <QFile>
#include <QDir>
#include <QFileInfo>
#include "packagestore.h"
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QTimer>

PackageStore::PackageStore(QObject *parent) : QAbstractListModel(parent) {}

QVariant PackageStore::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= m_rows.size()) return {};
    const Pkg &p = m_rows[i.row()];
    switch (role) {
    case NameRole: return p.name;
    case RepoRole: return p.repo;
    case VersionRole: return p.version;
    case DescRole: return p.desc;
    case InstalledRole: return p.installed;
    case IdRole: return p.id.isEmpty() ? p.name : p.id;
    }
    return {};
}

// Si solo cambian unas pocas filas (se ha instalado o quitado algo), se quitan y se meten esas: la lista no salta ni vuelve arriba
void PackageStore::setRows(const QList<Pkg> &rows) {
    const auto key = [](const Pkg &p) { return p.repo + '/' + (p.id.isEmpty() ? p.name : p.id); };
    QSet<QString> a, b;
    for (const Pkg &p : m_rows) a.insert(key(p));
    for (const Pkg &p : rows) b.insert(key(p));
    QStringList keptA, keptB;
    for (const Pkg &p : m_rows) if (b.contains(key(p))) keptA << key(p);
    for (const Pkg &p : rows) if (a.contains(key(p))) keptB << key(p);
    const int changes = m_rows.size() + rows.size() - keptA.size() - keptB.size();
    if (a.size() != m_rows.size() || b.size() != rows.size() || keptA != keptB || keptA.isEmpty() || changes > 40) {
        beginResetModel(); m_rows = rows; endResetModel(); emit countChanged();
        return;
    }
    for (int i = m_rows.size() - 1; i >= 0; --i)
        if (!b.contains(key(m_rows[i]))) { beginRemoveRows({}, i, i); m_rows.removeAt(i); endRemoveRows(); }
    for (int i = 0; i < rows.size(); ++i) {
        if (i >= m_rows.size() || key(m_rows[i]) != key(rows[i])) { beginInsertRows({}, i, i); m_rows.insert(i, rows[i]); endInsertRows(); }
        else { m_rows[i] = rows[i]; emit dataChanged(index(i), index(i)); }
    }
    if (changes) emit countChanged();
}

QHash<int, QByteArray> PackageStore::roleNames() const {
    return {{NameRole, "name"}, {RepoRole, "repo"}, {VersionRole, "version"}, {DescRole, "desc"}, {InstalledRole, "installed"}, {IdRole, "id"}};
}

QList<PackageStore::Pkg> PackageStore::parseSearch(const QString &out) {
    // repo/nombre versión [grupos] [installed[: x]]  + línea indentada con la descripción
    static const QRegularExpression head(R"(^([^/\s]+)/(\S+)\s+(\S+)(.*)$)");
    QList<Pkg> list;
    for (const QString &line : out.split('\n')) {
        if (line.isEmpty()) continue;
        if (line.startsWith(' ') || line.startsWith('\t')) {
            if (!list.isEmpty()) list.last().desc = line.trimmed();
            continue;
        }
        const auto m = head.match(line);
        if (!m.hasMatch()) continue;
        Pkg p;
        p.repo = m.captured(1); p.name = m.captured(2); p.version = m.captured(3);
        p.installed = m.captured(4).contains("[installed");
        list.append(p);
    }
    return list;
}

QList<PackageStore::Pkg> PackageStore::parseInstalled(const QString &out) {
    QList<Pkg> list;
    for (const QString &line : out.split('\n', Qt::SkipEmptyParts)) {
        const QStringList f = line.split(' ', Qt::SkipEmptyParts);
        if (f.size() < 2) continue;
        Pkg p; p.name = f[0]; p.version = f[1]; p.installed = true;
        list.append(p);
    }
    return list;
}

QVariantMap PackageStore::parseInfo(const QString &out) {
    QVariantMap m;
    for (const QString &line : out.split('\n')) {
        const int c = line.indexOf(" : ");
        if (c < 0) continue;
        const QString k = line.left(c).trimmed(), v = line.mid(c + 3).trimmed();
        if (k == "Name") m["name"] = v;
        else if (k == "Version") m["version"] = v;
        else if (k == "Description") m["desc"] = v;
        else if (k == "URL") m["url"] = v;
        else if (k == "Installed Size" || k == "Download Size") m[k == "Installed Size" ? "size" : "download"] = v;
        else if (k == "Depends On") m["depends"] = v;
        else if (k == "Repository") m["repo"] = v;
    }
    return m;
}

QList<PackageStore::Pkg> PackageStore::parseFlatpak(const QString &out, bool installed) {
    QList<Pkg> list;
    for (const QString &line : out.split('\n')) {
        const QStringList f = line.split('\t');
        if (f.size() < 2 || f[0].trimmed().isEmpty() || !f[0].contains('.')) continue;  // «Sin coincidencias» u otras líneas
        Pkg p;
        p.id = f[0].trimmed(); p.name = f[1].trimmed();
        p.version = f.value(2).trimmed(); p.desc = f.value(3).trimmed();
        p.repo = "flathub"; p.installed = installed;
        list.append(p);
    }
    return list;
}

bool PackageStore::flatpakAvailable() const { return !QStandardPaths::findExecutable("flatpak").isEmpty(); }

void PackageStore::setFlathub(bool on) {
    if (on == m_flathub) return;
    m_flathub = on && flatpakAvailable();
    beginResetModel(); m_rows.clear(); endResetModel(); emit countChanged();
    emit flathubChanged();
    if (!m_flathub) return;
    // El repositorio Flathub se añade al usuario la primera vez (sin privilegios); asíncrono para no bloquear la interfaz.
    auto *add = new QProcess(this);
    connect(add, &QProcess::finished, add, &QObject::deleteLater);
    connect(add, &QProcess::errorOccurred, add, [add](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) add->deleteLater(); });
    QTimer::singleShot(20000, add, [add] { if (add->state() != QProcess::NotRunning) add->kill(); });
    add->start(QStandardPaths::findExecutable("flatpak"), {"remote-add", "--user", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo"});
}

bool PackageStore::validFlatpakId(const QString &id) {
    static const QRegularExpression re("^[A-Za-z0-9][A-Za-z0-9._-]*$");
    return re.match(id).hasMatch();
}

void PackageStore::runFlatpakRead(const QStringList &args, std::function<void(const QString &)> done) {
    const QString exe = QStandardPaths::findExecutable("flatpak");
    if (exe.isEmpty()) { done({}); return; }
    auto *p = new QProcess(this);
    const quint64 gen = ++m_gen;
    setBusy(true);
    connect(p, &QProcess::finished, this, [this, p, done, gen] {
        if (gen == m_gen) { setBusy(false); done(QString::fromUtf8(p->readAllStandardOutput())); }
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, done, gen](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        if (gen == m_gen) { setBusy(false); done({}); }
        p->deleteLater();
    });
    p->start(exe, args);
}

void PackageStore::runFlatpakWrite(const QStringList &args, const QString &action) {
    if (m_busy) return;
    const QString exe = QStandardPaths::findExecutable("flatpak");
    if (exe.isEmpty()) { m_log = tr("Flatpak no está instalado"); emit logChanged(); emit finished(false, action); return; }
    m_log.clear(); emit logChanged();
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    setBusy(true);
    connect(p, &QProcess::readyRead, this, [this, p] {
        m_log += QString::fromUtf8(p->readAll());
        if (m_log.size() > 20000) m_log = m_log.right(15000);
        emit logChanged();
    });
    connect(p, &QProcess::finished, this, [this, p, action](int code) {
        setBusy(false); emit logChanged(); emit finished(code == 0, action); p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, action](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        setBusy(false); emit finished(false, action); p->deleteLater();
    });
    p->start(exe, args);
}

QStringList PackageStore::sudoArgs(const QStringList &pacmanArgs) {
    return QStringList{"-S", "-p", "", "--", "pacman"} + pacmanArgs;
}

void PackageStore::setBusy(bool b) {
    if (b == m_busy) return;
    m_busy = b; emit busyChanged();
    if (!b) { ++m_stamp; emit stampChanged(); }
    // Marca para el panel: barra de progreso sobre el icono de la Tienda en el Dock, como macOS
    const QString flag = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/bc-tienda-ocupada";
    if (b) { QFile f(flag); if (f.open(QIODevice::WriteOnly)) f.close(); } else QFile::remove(flag);
}
bool PackageStore::isInstalled(const QString &name) const {
    static const QRegularExpression ok("^[a-z0-9@_+][a-z0-9@._+-]{0,127}$");
    if (!ok.match(name).hasMatch()) return false;
    return QFileInfo::exists(QStringLiteral("/var/lib/pacman/local")) && !QDir(QStringLiteral("/var/lib/pacman/local")).entryList({name + "-*"}, QDir::Dirs).filter(QRegularExpression("^" + QRegularExpression::escape(name) + "-[^-]+-[^-]+$")).isEmpty();
}

void PackageStore::runRead(const QStringList &args, std::function<void(const QString &)> done) {
    const QString exe = QStandardPaths::findExecutable("pacman");
    if (exe.isEmpty()) { done({}); return; }
    auto *p = new QProcess(this);
    const quint64 gen = ++m_gen;
    setBusy(true);
    connect(p, &QProcess::finished, this, [this, p, done, gen] {
        if (gen == m_gen) { setBusy(false); done(QString::fromUtf8(p->readAllStandardOutput())); }
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, done, gen](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        if (gen == m_gen) { setBusy(false); done({}); }
        p->deleteLater();
    });
    p->start(exe, args);
}

void PackageStore::search(const QString &query) {
    if (query.trimmed().isEmpty()) { beginResetModel(); m_rows.clear(); endResetModel(); emit countChanged(); return; }
    if (m_flathub) {
        runFlatpakRead({"search", "--columns=application,name,version,description", "--", query.trimmed()}, [this](const QString &out) {
            setRows(parseFlatpak(out, false));
        });
        return;
    }
    runRead({"-Ss", "--", query.trimmed()}, [this](const QString &out) {
        setRows(parseSearch(out));
    });
}

void PackageStore::listInstalled() {
    if (m_flathub) {
        runFlatpakRead({"list", "--app", "--columns=application,name,version,description"}, [this](const QString &out) {
            setRows(parseFlatpak(out, true));
        });
        return;
    }
    runRead({"-Qe"}, [this](const QString &out) {
        setRows(parseInstalled(out));
    });
}

void PackageStore::showDetails(const QString &name) {
    if (m_flathub) return;
    runRead({"-Si", "--", name}, [this, name](const QString &out) {
        m_details = parseInfo(out);
        if (m_details.isEmpty()) {
            // instalado pero fuera de los repositorios: info local
            runRead({"-Qi", "--", name}, [this](const QString &o2) { m_details = parseInfo(o2); emit detailsChanged(); });
            return;
        }
        emit detailsChanged();
    });
}

void PackageStore::runPrivileged(const QStringList &pacmanArgs, const QString &password, const QString &action) {
    if (m_busy) return;
    const QString sudo = QStandardPaths::findExecutable("sudo");
    if (sudo.isEmpty()) { m_log = tr("sudo no está instalado"); emit logChanged(); emit finished(false, action); return; }
    m_log.clear(); emit logChanged();
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    setBusy(true);
    connect(p, &QProcess::readyRead, this, [this, p] {
        m_log += QString::fromUtf8(p->readAll());
        if (m_log.size() > 20000) m_log = m_log.right(15000);
        emit logChanged();
    });
    connect(p, &QProcess::finished, this, [this, p, action](int code) {
        const bool ok = code == 0;
        if (!ok && !m_log.contains("pacman") && m_log.contains("sudo")) m_log += "\n" + tr("Contraseña incorrecta");
        setBusy(false);
        emit logChanged();
        emit finished(ok, action);
        p->deleteLater();
    });
    connect(p, &QProcess::errorOccurred, this, [this, p, action](QProcess::ProcessError e) {
        if (e != QProcess::FailedToStart) return;
        setBusy(false); emit finished(false, action); p->deleteLater();
    });
    // «@bc-actualizar»: actualización completa desde el repositorio propio [bc] (adopta los archivos de BC de la imagen)
    p->start(sudo, pacmanArgs.value(0) == "@bc-actualizar" ? QStringList{"-S", "-p", "", "--", "/usr/bin/bc-actualizar"} : sudoArgs(pacmanArgs));
    p->write(password.toUtf8() + "\n");
    p->closeWriteChannel();   // sin esto, con contraseña errónea sudo se queda esperando más datos
}

// Con polkit (pkexec + ayudante bc-paquetes) no hace falta contraseña para administradores con sesión activa
static bool usePkexec() { return QFileInfo::exists("/usr/lib/bc/bc-paquetes") && !QStandardPaths::findExecutable("pkexec").isEmpty(); }
bool PackageStore::passwordless() { return usePkexec(); }
void PackageStore::install(const QString &name, const QString &password) {
    if (m_flathub) { if (!validFlatpakId(name)) return; runFlatpakWrite({"install", "--user", "-y", "--noninteractive", "flathub", "--", name}, "install"); return; }
    if (usePkexec()) { runPolkit({"instalar", name}, "install"); return; }
    runPrivileged({"-Sy", "--noconfirm", "--needed", "--", name}, password, "install");
}
void PackageStore::remove(const QString &name, const QString &password) {
    if (m_flathub) { if (!validFlatpakId(name)) return; runFlatpakWrite({"uninstall", "--user", "-y", "--noninteractive", "--", name}, "remove"); return; }
    if (usePkexec()) { runPolkit({"quitar", name}, "remove"); return; }
    runPrivileged({"-Rns", "--noconfirm", "--", name}, password, "remove");
}
void PackageStore::updateAll(const QString &password) {
    if (m_flathub) { runFlatpakWrite({"update", "--user", "-y", "--noninteractive"}, "update"); return; }
    if (usePkexec()) { runPolkit({"actualizar"}, "update"); return; }
    if (QFileInfo::exists("/usr/bin/bc-actualizar")) runPrivileged({"@bc-actualizar"}, password, "update");
    else runPrivileged({"-Syu", "--noconfirm"}, password, "update");
}

void PackageStore::runPolkit(const QStringList &args, const QString &action) {
    if (m_busy) return;
    m_log.clear(); emit logChanged();
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::MergedChannels);
    setBusy(true);
    connect(p, &QProcess::readyRead, this, [this, p] {
        m_log += QString::fromUtf8(p->readAll());
        if (m_log.size() > 20000) m_log = m_log.right(15000);
        emit logChanged();
    });
    connect(p, &QProcess::finished, this, [this, p, action](int code) {
        if (code == 126 || code == 127) m_log += "\n" + tr("Permiso denegado");
        setBusy(false); emit logChanged(); emit finished(code == 0, action); p->deleteLater();
    });
    p->start(QStandardPaths::findExecutable("pkexec"), QStringList{"/usr/lib/bc/bc-paquetes"} + args);
}
