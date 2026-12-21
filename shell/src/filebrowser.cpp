#include "filebrowser.h"
#include <QThread>
#include <QStorageInfo>
#include <QPointer>
#include <QCoreApplication>
#include <QDateTime>
#include <cerrno>
#include <QProcess>
#include <QSaveFile>
#include <QUrl>
#include <QDir>
#include <QImageReader>
#include <QHash>
#include <functional>
#include <QMimeDatabase>
#include <QStandardPaths>
#include <QLocale>
#include <sys/xattr.h>

FileBrowser::FileBrowser(QObject *parent) : QAbstractListModel(parent) {
    m_settle.setSingleShot(true);
    m_settle.setInterval(120);   // agrupa ráfagas (copias, descargas) en una sola recarga
    connect(&m_settle, &QTimer::timeout, this, &FileBrowser::reload);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    open(QDir::homePath());
}

QHash<int, QByteArray> FileBrowser::roleNames() const {
    return {{NameRole, "name"}, {PathRole, "filePath"}, {KindRole, "kind"}, {IsDirRole, "isDir"},
            {SizeRole, "sizeText"}, {ModifiedRole, "modifiedText"}, {TagsRole, "tags"}, {MimeRole, "mime"}};
}

QVariant FileBrowser::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= m_items.size()) return {};
    const QFileInfo &fi = m_items.at(i.row());
    switch (role) {
    case NameRole: return fi.fileName();
    case PathRole: return fi.absoluteFilePath();
    case KindRole: return kindFor(fi);
    case IsDirRole: return fi.isDir();
    case SizeRole: return fi.isDir() ? QString("—") : QLocale(QLocale::Spanish).formattedDataSize(fi.size(), 1, QLocale::DataSizeSIFormat);
    case ModifiedRole: return QLocale(QLocale::Spanish).toString(fi.lastModified(), "d MMM yyyy, H:mm");
    case TagsRole: return tagsOf(fi.absoluteFilePath());
    case MimeRole: return QMimeDatabase().mimeTypeForFile(fi, QMimeDatabase::MatchExtension).comment();
    }
    return {};
}

QString FileBrowser::kindFor(const QFileInfo &fi) {
    if (fi.isDir()) return "carpeta";
    const QString mime = QMimeDatabase().mimeTypeForFile(fi, QMimeDatabase::MatchExtension).name();
    if (mime.startsWith("image/")) return "imagen";
    if (mime == "application/pdf") return "pdf";
    if (mime.startsWith("text/x-") || mime == "application/json" || mime == "text/markdown"
        || mime.contains("javascript") || mime.contains("xml") || mime.contains("shellscript")) return "codigo";
    if (mime.startsWith("text/")) return "texto";
    return "archivo";
}

bool FileBrowser::canUp() const { return !QDir(m_path).isRoot(); }

void FileBrowser::load(const QString &path) {
    const QString clean = QDir::cleanPath(path);
    QDir d(clean);
    const bool available = d.exists() && d.isReadable();
    const QFileInfoList fresh = available ? d.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot,
                                                            QDir::DirsFirst | QDir::IgnoreCase | QDir::Name)
                                          : QFileInfoList();
    // Recarga periódica (escritorio cada 4 s, papelera del Dock cada 5 s): si nada ha cambiado, no se toca el modelo.
    // Antes se rehacía siempre: se recreaban todos los iconos y se redibujaba la capa entera (tirones a mitad de una
    // animación).
    if (clean == m_path && available == m_available && m_appliedTag == m_tagFilter && fresh.size() == m_all.size()) {
        bool same = true;
        for (int i = 0; i < fresh.size() && same; ++i)
            same = fresh[i].fileName() == m_all[i].fileName() && fresh[i].lastModified() == m_all[i].lastModified()
                   && fresh[i].size() == m_all[i].size();
        if (same) return;
    }
    if (clean != m_path) {
        if (!m_watch.directories().isEmpty()) m_watch.removePaths(m_watch.directories());
        if (available) m_watch.addPath(clean);
    } else if (available && m_watch.directories().isEmpty()) {
        m_watch.addPath(clean);   // la carpeta no existía (p. ej. la papelera antes de usarla) y ya existe
    }
    m_path = clean;
    m_available = available;
    m_appliedTag = m_tagFilter;
    beginResetModel();
    m_all = fresh;
    m_items.clear();
    for (const auto &fi : std::as_const(m_all))
        if ((m_filter.isEmpty() || fi.fileName().contains(m_filter, Qt::CaseInsensitive))
            && (m_tagFilter.isEmpty() || tagsOf(fi.absoluteFilePath()).contains(m_tagFilter))) m_items << fi;
    endResetModel();
    emit pathChanged();
    emit countChanged();
}

void FileBrowser::refilter() {
    beginResetModel();
    m_items.clear();
    for (const auto &fi : std::as_const(m_all))
        if (m_filter.isEmpty() || fi.fileName().contains(m_filter, Qt::CaseInsensitive)) m_items << fi;
    endResetModel();
    emit countChanged();
}

void FileBrowser::setFilter(const QString &f) {
    if (f == m_filter) return;
    m_filter = f;
    refilter();
    emit filterChanged();
}

void FileBrowser::open(const QString &path) {
    const QString clean = QDir::cleanPath(path);
    if (m_hpos >= 0 && m_history.value(m_hpos) == clean) return;
    m_history = m_history.mid(0, m_hpos + 1);
    m_history << clean;
    m_hpos = m_history.size() - 1;
    if (!m_filter.isEmpty()) { m_filter.clear(); emit filterChanged(); }
    load(clean);
    emit historyChanged();
}

void FileBrowser::activate(int row) {
    if (row < 0 || row >= m_items.size()) return;
    const QFileInfo &fi = m_items.at(row);
    if (fi.isDir()) { open(fi.absoluteFilePath()); return; }
    if (inTrash()) return;
    const QString xdg = QStandardPaths::findExecutable("xdg-open");
    if (xdg.isEmpty() || !QProcess::startDetached(xdg, {fi.absoluteFilePath()}))
        emit operationFailed(tr("No hay ninguna aplicación para abrir «%1»").arg(fi.fileName()));
}

namespace {
QString dataHome() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
}
QString uniqueName(const QDir &dir, const QString &name) {
    if (!dir.exists(name)) return name;
    const QFileInfo fi(name);
    const QString base = fi.completeBaseName().isEmpty() ? name : fi.completeBaseName();
    const QString ext = fi.suffix().isEmpty() ? QString() : "." + fi.suffix();
    for (int i = 2; i < 10000; ++i) {
        const QString c = QString("%1 %2%3").arg(base).arg(i).arg(ext);
        if (!dir.exists(c)) return c;
    }
    return name + "." + QString::number(QDateTime::currentMSecsSinceEpoch());
}
bool moveAny(const QString &from, const QString &to) {
    if (QDir().rename(from, to)) return true;
    return QProcess::execute("mv", {"--", from, to}) == 0;  // entre sistemas de archivos distintos
}
}  // namespace

QString FileBrowser::trashPath() const { return dataHome() + "/Trash/files"; }
bool FileBrowser::inTrash() const { return m_path == QDir::cleanPath(trashPath()); }
void FileBrowser::openTrash() { QDir().mkpath(trashPath()); QDir().mkpath(dataHome() + "/Trash/info"); open(trashPath()); }
QString FileBrowser::nameAt(int row) const { return row >= 0 && row < m_items.size() ? m_items.at(row).fileName() : QString(); }

bool FileBrowser::newFolder(const QString &name) {
    const QString n = name.trimmed();
    if (n.isEmpty() || n.contains('/')) { emit operationFailed(tr("Nombre no válido")); return false; }
    if (!QDir(m_path).mkdir(uniqueName(QDir(m_path), n))) { emit operationFailed(tr("No se pudo crear la carpeta")); return false; }
    reload();
    return true;
}

bool FileBrowser::renameAt(int row, const QString &newName) {
    if (row < 0 || row >= m_items.size()) return false;
    const QString n = newName.trimmed();
    if (n.isEmpty() || n.contains('/')) { emit operationFailed(tr("Nombre no válido")); return false; }
    const QFileInfo fi = m_items.at(row);
    if (n == fi.fileName()) return true;
    if (QFileInfo::exists(fi.absolutePath() + "/" + n)) { emit operationFailed(tr("Ya existe un elemento con ese nombre")); return false; }
    if (!QDir().rename(fi.absoluteFilePath(), fi.absolutePath() + "/" + n)) { emit operationFailed(tr("No se pudo cambiar el nombre")); return false; }
    reload();
    return true;
}

bool FileBrowser::transfer(const QString &srcPath, const QString &dir, bool copy) {
    const QFileInfo fi(srcPath);
    if (!fi.exists() && !fi.isSymLink()) return false;
    const QDir d(dir);
    if (!d.exists()) return false;
    // Soltar en su propia carpeta o dentro de sí misma no hace nada (como en el Finder)
    const QString src = fi.absoluteFilePath(), dst = QFileInfo(dir).absoluteFilePath();
    if (!copy && QFileInfo(src).absolutePath() == dst) return false;
    if (fi.isDir() && (dst == src || dst.startsWith(src + "/"))) { emit operationFailed(tr("No se puede mover una carpeta dentro de sí misma")); return false; }
    QString name = fi.fileName();
    if (d.exists(name)) {
        if (copy && QFileInfo(src).absolutePath() == dst) {
            const QString base = fi.isDir() || fi.completeBaseName().isEmpty() ? name : fi.completeBaseName();
            const QString ext = fi.isDir() || fi.suffix().isEmpty() ? QString() : "." + fi.suffix();
            name = uniqueName(d, base + tr(" copia") + ext);
        } else name = uniqueName(d, name);
    }
    const QString to = d.filePath(name);
    bool ok;
    if (copy) ok = QProcess::execute("cp", {"-a", "--", src, to}) == 0;
    else ok = moveAny(src, to);
    if (!ok) { emit operationFailed(copy ? tr("No se pudo copiar") : tr("No se pudo mover")); return false; }
    reload();
    return true;
}

bool FileBrowser::trashAt(int row) {
    if (row < 0 || row >= m_items.size() || inTrash()) return false;
    return trashFile(m_items.at(row).absoluteFilePath());
}

bool FileBrowser::trashFile(const QString &src) {
    const QFileInfo fi(src);
    if ((!fi.exists() && !fi.isSymLink()) || fi.absoluteFilePath().startsWith(QDir::cleanPath(trashPath()) + "/")) return false;
    const QDir files(trashPath()), info(dataHome() + "/Trash/info");
    QDir().mkpath(files.path());
    QDir().mkpath(info.path());
    const QString name = uniqueName(files, fi.fileName());
    QSaveFile f(info.filePath(name + ".trashinfo"));
    if (!f.open(QIODevice::WriteOnly)) { emit operationFailed(tr("No se pudo usar la papelera")); return false; }
    f.write("[Trash Info]\nPath=" + QUrl::toPercentEncoding(fi.absoluteFilePath(), "/") + "\nDeletionDate="
            + QDateTime::currentDateTime().toString("yyyy-MM-ddThh:mm:ss").toUtf8() + "\n");
    if (!f.commit()) return false;
    if (!moveAny(fi.absoluteFilePath(), files.filePath(name))) {
        QFile::remove(info.filePath(name + ".trashinfo"));
        emit operationFailed(tr("No se pudo mover a la papelera"));
        return false;
    }
    reload();
    return true;
}

bool FileBrowser::restoreAt(int row) {
    if (row < 0 || row >= m_items.size() || !inTrash()) return false;
    const QString name = m_items.at(row).fileName();
    const QString infoPath = dataHome() + "/Trash/info/" + name + ".trashinfo";
    QFile f(infoPath);
    QString orig;
    if (f.open(QIODevice::ReadOnly)) {
        for (const QString &l : QString::fromUtf8(f.readAll()).split('\n'))
            if (l.startsWith("Path=")) orig = QUrl::fromPercentEncoding(l.mid(5).toUtf8());
    }
    if (orig.isEmpty()) orig = QDir::homePath() + "/" + name;
    const QFileInfo target(orig);
    QDir().mkpath(target.absolutePath());
    const QString dest = target.absolutePath() + "/" + uniqueName(QDir(target.absolutePath()), target.fileName());
    if (!moveAny(m_items.at(row).absoluteFilePath(), dest)) { emit operationFailed(tr("No se pudo restaurar")); return false; }
    QFile::remove(infoPath);
    reload();
    return true;
}

bool FileBrowser::deleteAt(int row) {
    if (row < 0 || row >= m_items.size() || !inTrash()) return false;
    const QFileInfo fi = m_items.at(row);
    const bool ok = fi.isDir() && !fi.isSymLink() ? QDir(fi.absoluteFilePath()).removeRecursively() : QFile::remove(fi.absoluteFilePath());
    if (!ok) { emit operationFailed(tr("No se pudo eliminar")); return false; }
    QFile::remove(dataHome() + "/Trash/info/" + fi.fileName() + ".trashinfo");
    reload();
    return true;
}

// Vaciar la papelera en otro hilo (antes bloqueaba la interfaz con papeleras grandes), con progreso por elemento
bool FileBrowser::emptyTrash() {
    if (m_working) return false;
    const QDir files(trashPath());
    const QString infoDir = dataHome() + "/Trash/info";
    const QFileInfoList entries = files.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    const auto clearInfo = [infoDir] { for (const QFileInfo &fi : QDir(infoDir).entryInfoList(QDir::Files)) QFile::remove(fi.absoluteFilePath()); };
    if (entries.isEmpty()) { clearInfo(); if (inTrash()) reload(); return true; }
    m_working = true; m_workProgress = 0; m_workLabel = tr("Vaciando la Papelera…"); emit workChanged();
    QPointer<FileBrowser> self(this);
    QThread *t = QThread::create([self, entries, clearInfo] {
        bool ok = true;
        const int n = entries.size();
        for (int i = 0; i < n; ++i) {
            const QFileInfo &fi = entries.at(i);
            ok &= fi.isDir() && !fi.isSymLink() ? QDir(fi.absoluteFilePath()).removeRecursively() : QFile::remove(fi.absoluteFilePath());
            const double p = double(i + 1) / n;
            QMetaObject::invokeMethod(qApp, [self, p] { if (self) { self->m_workProgress = p; emit self->workChanged(); } }, Qt::QueuedConnection);
        }
        clearInfo();
        QMetaObject::invokeMethod(qApp, [self, ok] {
            if (!self) return;
            self->m_working = false; self->m_workProgress = 1; emit self->workChanged();
            if (!ok) emit self->operationFailed(FileBrowser::tr("No se pudo vaciar la papelera"));
            if (self->inTrash()) self->reload();
        }, Qt::QueuedConnection);
    });
    connect(t, &QThread::finished, t, &QObject::deleteLater);
    t->start(QThread::LowPriority);
    return true;
}

void FileBrowser::back() {
    if (!canBack()) return;
    --m_hpos;
    load(m_history.at(m_hpos));
    emit historyChanged();
}

void FileBrowser::forward() {
    if (!canForward()) return;
    ++m_hpos;
    load(m_history.at(m_hpos));
    emit historyChanged();
}

void FileBrowser::up() {
    QDir d(m_path);
    if (d.cdUp()) open(d.absolutePath());
}

QString FileBrowser::placePath(const QString &n) const {
    using SL = QStandardPaths;
    if (n == "home") return QDir::homePath();
    SL::StandardLocation loc = n == "desktop" ? SL::DesktopLocation
        : n == "documents" ? SL::DocumentsLocation : n == "downloads" ? SL::DownloadLocation
        : n == "pictures" ? SL::PicturesLocation : n == "music" ? SL::MusicLocation : n == "videos" ? SL::MoviesLocation : SL::HomeLocation;
    return SL::writableLocation(loc);
}

void FileBrowser::place(const QString &n) { open(placePath(n)); }

QVariantList FileBrowser::crumbs() const {
    QVariantList out;
    const QString home = QDir::homePath();
    QStringList parts;
    QString acc;
    if (m_path == home || m_path.startsWith(home + "/")) {
        out.push_back(QVariantMap{{"name", QString()}, {"path", home}, {"home", true}});
        parts = m_path.mid(home.size()).split('/', Qt::SkipEmptyParts);
        acc = home;
    } else {
        out.push_back(QVariantMap{{"name", QStringLiteral("/")}, {"path", "/"}, {"home", false}});
        parts = m_path.split('/', Qt::SkipEmptyParts);
    }
    for (const auto &p : parts) {
        acc += "/" + p;
        out.push_back(QVariantMap{{"name", p}, {"path", acc}, {"home", false}});
    }
    return out;
}

QStringList FileBrowser::tagsOf(const QString &path) {
    char buf[512];
    const QByteArray p = QFile::encodeName(path);
    const ssize_t n = getxattr(p.constData(), "user.xdg.tags", buf, sizeof(buf) - 1);
    if (n <= 0) return {};
    return QString::fromUtf8(buf, int(n)).split(',', Qt::SkipEmptyParts);
}
bool FileBrowser::setTag(int row, const QString &color) {
    static const QStringList ok{"rojo", "naranja", "amarillo", "verde", "azul", "morado", "gris"};
    if (row < 0 || row >= m_items.size() || (!color.isEmpty() && !ok.contains(color))) return false;
    const QByteArray p = QFile::encodeName(m_items.at(row).absoluteFilePath());
    QStringList t = tagsOf(m_items.at(row).absoluteFilePath());
    if (color.isEmpty()) t.clear(); else if (t.contains(color)) t.removeAll(color); else t << color;
    int r = t.isEmpty() ? removexattr(p.constData(), "user.xdg.tags") : setxattr(p.constData(), "user.xdg.tags", t.join(',').toUtf8().constData(), t.join(',').toUtf8().size(), 0);
    if (r != 0 && !(t.isEmpty() && errno == ENODATA)) { emit operationFailed(tr("Este sistema de archivos no admite etiquetas")); return false; }
    emit dataChanged(index(row), index(row), {TagsRole});
    return true;
}
void FileBrowser::setTagFilter(const QString &color) { m_tagFilter = color; load(m_path); }
QString FileBrowser::textPreview(const QString &path, int maxBytes) const {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray b = f.read(qBound(256, maxBytes, 200000));
    if (b.contains('\0')) return {};
    return QString::fromUtf8(b);
}
// ---- EXIF (JPEG): solo las etiquetas que se muestran ------------------------------------------------------
QVariantMap FileBrowser::parseExif(const QByteArray &d) {
    QVariantMap out;
    if (d.size() < 4 || uchar(d[0]) != 0xFF || uchar(d[1]) != 0xD8) return out;
    int p = 2;
    QByteArray t;   // bloque TIFF
    while (p + 4 <= d.size() && uchar(d[p]) == 0xFF) {
        const uchar m = uchar(d[p + 1]);
        const int len = (uchar(d[p + 2]) << 8) | uchar(d[p + 3]);
        if (m == 0xDA || m == 0xD9 || len < 2) break;
        if (m == 0xE1 && d.mid(p + 4, 6) == QByteArray("Exif\0\0", 6)) { t = d.mid(p + 10, len - 8); break; }
        p += 2 + len;
    }
    if (t.size() < 8) return out;
    const bool le = t.startsWith("II");
    auto u16 = [&](int o) -> quint32 { if (o < 0 || o + 2 > t.size()) return 0; const uchar a = uchar(t[o]), b = uchar(t[o + 1]); return le ? (a | b << 8) : (a << 8 | b); };
    auto u32 = [&](int o) -> quint32 { return le ? (u16(o) | u16(o + 2) << 16) : (u16(o) << 16 | u16(o + 2)); };
    auto rational = [&](int o) -> double { const quint32 den = u32(o + 4); return den ? double(u32(o)) / den : 0; };
    QHash<int, QVariant> tags;
    std::function<void(int, int)> readIfd = [&](int off, int depth) {
        if (depth > 2 || off <= 0 || off + 2 > t.size()) return;
        const int n = int(u16(off));
        for (int i = 0; i < n && i < 200; ++i) {
            const int e = off + 2 + i * 12;
            if (e + 12 > t.size()) return;
            const int tag = int(u16(e)), type = int(u16(e + 2));
            const quint32 count = u32(e + 4);
            const int valOff = int(u32(e + 8));
            if (tag == 0x8769) { readIfd(valOff, depth + 1); continue; }   // IFD de EXIF
            if (type == 2) {                                               // texto
                const int o = count <= 4 ? e + 8 : valOff;
                tags.insert(tag, QString::fromUtf8(t.mid(o, int(count))).remove(QChar(0)).trimmed());
            } else if (type == 5 || type == 10) tags.insert(tag, rational(valOff));
            else if (type == 3) tags.insert(tag, u16(e + 8));
            else if (type == 4) tags.insert(tag, u32(e + 8));
        }
    };
    readIfd(int(u32(4)), 0);
    QString make = tags.value(0x010F).toString(), model = tags.value(0x0110).toString();
    if (!model.isEmpty()) out["camera"] = model.startsWith(make, Qt::CaseInsensitive) || make.isEmpty() ? model : make + " " + model;
    if (tags.contains(0xA434)) out["lens"] = tags.value(0xA434).toString();
    const QLocale es(QLocale::Spanish);
    QStringList exp;
    if (const double f = tags.value(0x829D).toDouble(); f > 0) exp << QString("ƒ/%1").arg(es.toString(f, 'g', 2));
    if (const double s = tags.value(0x829A).toDouble(); s > 0) exp << (s < 1 ? QString("1/%1 s").arg(qRound(1 / s)) : QString("%1 s").arg(es.toString(s, 'g', 3)));
    if (const int iso = tags.value(0x8827).toInt(); iso > 0) exp << QString("ISO %1").arg(iso);
    if (const double fl = tags.value(0x920A).toDouble(); fl > 0) exp << QString("%1 mm").arg(es.toString(fl, 'g', 3));
    if (!exp.isEmpty()) out["exposure"] = exp.join(" · ");
    const QDateTime dt = QDateTime::fromString(tags.value(0x9003, tags.value(0x0132)).toString(), "yyyy:MM:dd HH:mm:ss");
    if (dt.isValid()) out["taken"] = es.toString(dt, "d 'de' MMMM 'de' yyyy, H:mm");
    return out;
}

QVariantMap FileBrowser::imageInfo(const QString &path) {
    QImageReader r(path);
    r.setAutoTransform(true);
    if (!r.canRead()) return {};
    QSize s = r.size();
    if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
    QVariantMap out;
    QFile f(path);
    if (f.open(QIODevice::ReadOnly)) {
        const QByteArray head = f.read(256 * 1024);
        out = parseExif(head);
    }
    if (s.isValid()) out["dimensions"] = QString("%1 × %2").arg(s.width()).arg(s.height());
    out["format"] = QString::fromLatin1(r.format()).toUpper();
    return out;
}

QVariantMap FileBrowser::infoForPath(const QString &path) const {
    const QFileInfo fi(path);
    if (!fi.exists()) return {};
    const QLocale es(QLocale::Spanish);
    return {{"name", fi.fileName()}, {"path", fi.absoluteFilePath()}, {"kind", kindFor(fi)}, {"isDir", fi.isDir()},
            {"size", fi.isDir() ? QString("—") : es.formattedDataSize(fi.size(), 1, QLocale::DataSizeSIFormat)},
            {"modified", es.toString(fi.lastModified(), "d MMM yyyy, H:mm")},
            {"mime", QMimeDatabase().mimeTypeForFile(fi, QMimeDatabase::MatchExtension).comment()}};
}

QVariantMap FileBrowser::infoAt(int row) const {
    if (row < 0 || row >= m_items.size()) return {};
    const QFileInfo &fi = m_items.at(row);
    return {{"name", fi.fileName()}, {"path", fi.absoluteFilePath()}, {"kind", kindFor(fi)}, {"isDir", fi.isDir()},
            {"size", data(index(row), SizeRole)}, {"modified", data(index(row), ModifiedRole)}, {"mime", data(index(row), MimeRole)},
            {"bytes", double(fi.isDir() ? 0 : fi.size())}, {"mtime", double(fi.lastModified().toMSecsSinceEpoch())}};
}

QString FileBrowser::freeSpace() const {
    const QStorageInfo st(m_path);
    if (!st.isValid() || !st.isReady()) return {};
    return QLocale(QLocale::Spanish).formattedDataSize(st.bytesAvailable(), 1, QLocale::DataSizeSIFormat);
}
