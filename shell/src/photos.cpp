#include "photos.h"
#include "proc.h"
#include "pick.h"
#include "bclocale.h"
#include "imagelab.h"
#include <QUrl>
#include <QCoreApplication>
#include <QDataStream>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThreadPool>
#include <QUuid>

static const QStringList kPhoto{"jpg", "jpeg", "png", "webp", "heic", "heif", "avif", "gif", "bmp", "tif", "tiff", "jxl"};
static const QStringList kVideo{"mp4", "mov", "mkv", "webm", "m4v", "avi", "3gp"};
bool Photos::isVideo(const QString &p) { return kVideo.contains(QFileInfo(p).suffix().toLower()); }
bool Photos::isPhoto(const QString &p) { return kPhoto.contains(QFileInfo(p).suffix().toLower()); }

QString Photos::root(const char *kind) const {
    return QStandardPaths::writableLocation(*kind == 'v' ? QStandardPaths::MoviesLocation : QStandardPaths::PicturesLocation);
}
static QString dataDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/fotos"; }
static QString cacheFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/bc/fotos.idx"; }

QStringList Photos::walk(const QStringList &roots, int max) {
    QStringList out, todo;
    QSet<QString> seen;
    for (const QString &r : roots) if (!r.isEmpty() && r != QDir::homePath()) todo << r;     // sin carpeta propia, xdg da la personal: no se recorre
    while (!todo.isEmpty() && out.size() < max) {
        const QString dir = QFileInfo(todo.takeFirst()).canonicalFilePath();
        if (dir.isEmpty() || seen.contains(dir)) continue;
        seen.insert(dir);
        for (const QFileInfo &f : QDir(dir).entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Readable)) {
            if (f.isDir()) { if (!f.isSymLink()) todo << f.filePath(); }
            else if ((isPhoto(f.fileName()) || isVideo(f.fileName())) && f.size() > 0) out << f.filePath();
        }
    }
    return out;
}
Photo Photos::read(const QString &path) {
    const QFileInfo fi(path);
    Photo p; p.path = path; p.mtime = fi.lastModified().toSecsSinceEpoch(); p.size = fi.size(); p.video = isVideo(path); p.taken = p.mtime;
    if (p.video) {
        // Duración, tamaño y fecha de grabación
        QProcess q; q.start("ffprobe", {"-v", "error", "-protocol_whitelist", "file,pipe", "-select_streams", "v:0", "-show_entries", "stream=width,height:format=duration:format_tags=creation_time", "-of", "json", "file:" + path});
        if (q.waitForStarted(2000) && Proc::wait(q, 6000)) {
            const QJsonObject o = QJsonDocument::fromJson(q.readAllStandardOutput()).object(), f = o["format"].toObject(), s = o["streams"].toArray().at(0).toObject();
            p.secs = qRound(f["duration"].toString().toDouble()); p.w = s["width"].toInt(); p.h = s["height"].toInt();
            const QDateTime t = QDateTime::fromString(f["tags"].toObject()["creation_time"].toString(), Qt::ISODateWithMs);
            if (t.isValid() && t.date().year() > 1980) p.taken = t.toSecsSinceEpoch();
        } else q.kill();
        return p;
    }
    p.taken = ImageLab::takenAt(path).toSecsSinceEpoch();
    QImageReader r(path); QSize s = r.size();
    if (s.isValid()) { if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose(); p.w = s.width(); p.h = s.height(); }
    return p;
}

static QDataStream &operator<<(QDataStream &s, const Photo &p) { return s << p.path << p.mtime << p.size << p.taken << p.w << p.h << p.secs << p.video; }
static QDataStream &operator>>(QDataStream &s, Photo &p) { return s >> p.path >> p.mtime >> p.size >> p.taken >> p.w >> p.h >> p.secs >> p.video; }
static const quint32 kVersion = 0xBCF00001;
static QList<Photo> readCache() {
    QFile f(cacheFile()); quint32 v = 0, n = 0; QList<Photo> l;
    if (!f.open(QIODevice::ReadOnly)) return l;
    QDataStream s(&f); s.setVersion(QDataStream::Qt_6_4); s >> v >> n;
    if (v != kVersion || n > 200000) return l;
    l.reserve(n);
    for (quint32 i = 0; i < n && s.status() == QDataStream::Ok; ++i) { Photo p; s >> p; l << p; }
    return s.status() == QDataStream::Ok ? l : QList<Photo>();
}
static void writeCache(const QList<Photo> &l) {
    QDir().mkpath(QFileInfo(cacheFile()).path());
    QSaveFile f(cacheFile()); if (!f.open(QIODevice::WriteOnly)) return;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    QDataStream s(&f); s.setVersion(QDataStream::Qt_6_4); s << kVersion << quint32(l.size()); for (const Photo &p : l) s << p;
    f.commit();
}
static void sortByDate(QList<Photo> &l) { std::sort(l.begin(), l.end(), [](const Photo &a, const Photo &b) { return a.taken != b.taken ? a.taken < b.taken : a.path < b.path; }); }

Photos::Photos(QObject *parent) : QAbstractListModel(parent) {
    m_again.setSingleShot(true); m_again.setInterval(900);
    connect(&m_again, &QTimer::timeout, this, &Photos::scan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_again, qOverload<>(&QTimer::start));
    loadLibrary();
    setAll(readCache());
}
void Photos::forget(const QStringList &paths) {
    const QSet<QString> gone(paths.begin(), paths.end()); QList<Photo> l; for (const Photo &p : std::as_const(m_all)) if (!gone.contains(p.path)) l << p;
    if (l.size() != m_all.size()) { m_stale = m_loading; m_unsaved = true; setAll(l); }      // lo que esté leyéndose ahora aún las tiene
    scan();
}
void Photos::scan() {
    if (m_loading) { m_rescan = true; return; }
    m_loading = true; emit loadingChanged();
    QPointer<Photos> self(this);
    const QStringList roots{root("p"), root("v")};
    const QList<Photo> old = m_all; const bool save = m_unsaved; m_unsaved = false;
    QThreadPool::globalInstance()->start([self, roots, old, save] {
        QHash<QString, Photo> known; for (const Photo &p : old) known.insert(p.path, p);
        QList<Photo> l; QSet<QString> dirs(roots.begin(), roots.end()); bool changed = false; int fresh = 0;
        for (const QString &f : walk(roots)) {
            const QFileInfo fi(f); dirs.insert(fi.path());
            const auto k = known.constFind(f);
            if (k != known.constEnd() && k->mtime == fi.lastModified().toSecsSinceEpoch() && k->size == fi.size()) { l << *k; continue; }
            l << read(f); changed = true;
            // La primera vez hay mucho que leer: las fotos van saliendo por tandas
            if (++fresh % 400 == 0) { QList<Photo> part = l; sortByDate(part); QMetaObject::invokeMethod(qApp, [self, part] { if (self && !self->m_stale) self->setAll(part); }); }
        }
        changed |= l.size() != old.size();
        if (changed) sortByDate(l);
        if (changed || save) writeCache(l);
        QStringList d(dirs.begin(), dirs.end()); d = d.mid(0, 400);
        QMetaObject::invokeMethod(qApp, [self, l, d, changed] {
            if (!self) return;
            const QStringList w = self->m_watch.directories(); QStringList add; for (const QString &x : d) if (!w.contains(x) && QFileInfo::exists(x)) add << x;
            if (!add.isEmpty()) self->m_watch.addPaths(add);
            self->m_loading = false;
            if (changed && !self->m_stale) self->setAll(l);
            self->m_stale = false;
            emit self->loadingChanged();
            if (self->m_rescan) { self->m_rescan = false; self->m_again.start(); }
        });
    });
}
void Photos::setAll(QList<Photo> l) { rebuild(&l); }

// Con la misma sección y pocos cambios (una foto borrada, una nueva, un filtro) se cambia fila a fila, para que la cuadrícula
// lo anime; si no, entera
void Photos::rebuild(QList<Photo> *all) {
    const bool dev = m_section.startsWith("disp:");
    const QList<Photo> &l = all && !dev ? *all : source();
    QList<int> view;
    QSet<QString> in; bool album = false;
    if (m_section.startsWith("album:")) { album = true; for (const Album &a : m_albums) if ("album:" + a.id == m_section) in = QSet<QString>(a.paths.begin(), a.paths.end()); }
    const QStringList words = m_query.toLower().split(' ', Qt::SkipEmptyParts); const QLocale loc = bcLocale();
    for (int i = 0; i < l.size(); ++i) {
        const Photo &p = l[i];
        if (m_section == "favoritas" && !m_favs.contains(p.path)) continue;
        if (m_section == "videos" && !p.video) continue;
        if (m_section == "capturas" && !QFileInfo(p.path).fileName().startsWith("Captura") && !QFileInfo(p.path).fileName().startsWith("Screenshot")) continue;
        if (album && !in.contains(p.path)) continue;
        if (!words.isEmpty()) {
            const QString text = QFileInfo(p.path).fileName().toLower() + ' ' + loc.toString(QDateTime::fromSecsSinceEpoch(p.taken).date(), "d MMMM yyyy dddd").toLower() + ' ' + QFileInfo(p.path).dir().dirName().toLower();
            bool ok = true; for (const QString &w : words) ok &= text.contains(w);
            if (!ok) continue;
        }
        view << i;
    }
    QList<int> gone, made; bool rows = m_shown == m_section && !m_view.isEmpty() && !view.isEmpty() && !m_section.startsWith("disp:");
    if (rows) {
        const QList<Photo> &now = source();
        QSet<QString> had, has; for (int i : std::as_const(m_view)) had << now[i].path;
        for (int i : std::as_const(view)) has << l[i].path;
        QStringList a, b;                          // lo común ha de seguir en el mismo orden
        for (int r = 0; r < m_view.size(); ++r) { const QString &p = now[m_view[r]].path; if (has.contains(p)) a << p; else gone << r; }
        for (int r = 0; r < view.size(); ++r) { const QString &p = l[view[r]].path; if (had.contains(p)) b << p; else made << r; }
        rows = gone.size() + made.size() <= 60 && a == b;
    }
    if (rows) {
        for (int k = gone.size() - 1; k >= 0; --k) { beginRemoveRows({}, gone[k], gone[k]); m_view.removeAt(gone[k]); endRemoveRows(); }
        QList<int> keep; const QSet<int> fresh(made.begin(), made.end());
        for (int r = 0; r < view.size(); ++r) if (!fresh.contains(r)) keep << view[r];
        m_view = keep;
        if (all) m_all = std::move(*all);
        for (int r : std::as_const(made)) { beginInsertRows({}, r, r); m_view.insert(r, view[r]); endInsertRows(); }
        if (all && !m_view.isEmpty()) emit dataChanged(index(0), index(m_view.size() - 1));
    } else {
        beginResetModel();
        if (all) m_all = std::move(*all);
        m_view = view;
        endResetModel();
    }
    m_shown = m_section;
    emit listChanged();
}
void Photos::setSection(const QString &s) {
    if (s == m_section) return;
    m_section = s; m_device.clear();
    rebuild();
    if (!s.startsWith("disp:")) return;
    // Tarjeta o cámara: se lee en otro hilo (puede ser lenta)
    m_loading = true; emit loadingChanged();
    QPointer<Photos> self(this);
    QThreadPool::globalInstance()->start([self, s] {
        QList<Photo> l; for (const QString &f : walk({s.mid(5)}, 20000)) l << read(f);
        sortByDate(l);
        QMetaObject::invokeMethod(qApp, [self, s, l] { if (!self) return; self->m_loading = false; if (self->m_section == s) { self->m_device = l; self->rebuild(); } emit self->loadingChanged(); });
    });
}
void Photos::setQuery(const QString &q) { if (q == m_query) return; m_query = q; rebuild(); }

QVariant Photos::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= m_view.size()) return {};
    const Photo &p = source()[m_view[i.row()]];
    switch (role) {
    case PathRole: return p.path;
    case VideoRole: return p.video;
    case FavRole: return m_favs.contains(p.path);
    case TimeRole: return p.video && p.secs ? QStringLiteral("%1:%2").arg(p.secs / 60).arg(p.secs % 60, 2, 10, QChar('0')) : QString();
    case StampRole: return p.mtime;
    case RatioRole: return p.h > 0 ? double(p.w) / p.h : 1.0;
    }
    return {};
}
QHash<int, QByteArray> Photos::roleNames() const { return {{PathRole, "path"}, {VideoRole, "video"}, {FavRole, "fav"}, {TimeRole, "time"}, {RatioRole, "ratio"}, {StampRole, "stamp"}}; }
QVariantMap Photos::at(int row) const {
    if (row < 0 || row >= m_view.size()) return {};
    const Photo &p = source()[m_view[row]]; const QDateTime t = QDateTime::fromSecsSinceEpoch(p.taken); const QLocale loc = bcLocale();
    QString day = loc.toString(t, bcEnglish() ? "dddd, MMMM d, yyyy" : "dddd, d 'de' MMMM 'de' yyyy"); day[0] = day[0].toUpper();
    return {{"path", p.path}, {"name", QFileInfo(p.path).fileName()}, {"video", p.video}, {"fav", m_favs.contains(p.path)}, {"when", day}, {"hour", t.time().toString("HH:mm")},
            {"w", p.w}, {"h", p.h}, {"stamp", p.mtime}, {"size", loc.formattedDataSize(p.size, 1, QLocale::DataSizeSIFormat)}, {"folder", QFileInfo(p.path).dir().dirName()}};
}
int Photos::rowOf(const QString &path) const { const QList<Photo> &l = source(); for (int i = 0; i < m_view.size(); ++i) if (l[m_view[i]].path == path) return i; return -1; }
QString Photos::range(int a, int b) const {
    if (m_view.isEmpty() || a < 0) return {};
    const QList<Photo> &l = source(); const QLocale loc = bcLocale(); a = qBound(0, a, int(m_view.size()) - 1); b = qBound(a, b, int(m_view.size()) - 1);
    const QDate x = QDateTime::fromSecsSinceEpoch(l[m_view[a]].taken).date(), y = QDateTime::fromSecsSinceEpoch(l[m_view[b]].taken).date();
    auto mon = [&](const QDate &d) { return loc.standaloneMonthName(d.month(), QLocale::ShortFormat).remove('.'); };
    if (x == y) return bcEnglish() ? loc.toString(x, "MMM d, yyyy") : QString("%1 %2 %3").arg(x.day()).arg(mon(x)).arg(x.year());
    if (x.year() == y.year() && x.month() == y.month()) return bcEnglish() ? QString("%1 %2 – %3, %4").arg(mon(x)).arg(x.day()).arg(y.day()).arg(x.year()) : QString("%1 – %2 %3 %4").arg(x.day()).arg(y.day()).arg(mon(x)).arg(x.year());
    auto one = [&](const QDate &d, bool year) { return (bcEnglish() ? QString("%1 %2").arg(mon(d)).arg(d.day()) : QString("%1 %2").arg(d.day()).arg(mon(d))) + (year ? QString(bcEnglish() ? ", %1" : " %1").arg(d.year()) : QString()); };
    return one(x, x.year() != y.year()) + " – " + one(y, true);
}
QVariantList Photos::groups(const QString &by) const {
    const QList<Photo> &l = source(); const QLocale loc = bcLocale(); QVariantList out; int from = 0;
    auto key = [&](int i) { const QDate d = QDateTime::fromSecsSinceEpoch(l[m_view[i]].taken).date(); return by == "mes" ? QDate(d.year(), d.month(), 1) : QDate(d.year(), 1, 1); };
    for (int i = 1; i <= m_view.size(); ++i) {
        if (i < m_view.size() && key(i) == key(from)) continue;
        const QDate d = key(from);
        // Portada: una favorita del grupo; si no, una apaisada de en medio
        int cover = from + (i - from) / 2; bool fav = false;
        for (int k = from; k < i && !fav; ++k) if (m_favs.contains(l[m_view[k]].path) && !l[m_view[k]].video) { cover = k; fav = true; }
        for (int k = 0; !fav && k < (i - from); ++k) { const int j = from + ((i - from) / 2 + k) % (i - from); const Photo &p = l[m_view[j]]; if (!p.video && p.w > p.h) { cover = j; break; } }
        QString t = by == "mes" ? loc.standaloneMonthName(d.month()) : QString::number(d.year()); t[0] = t[0].toUpper();
        out << QVariantMap{{"title", t}, {"sub", by == "mes" ? QString::number(d.year()) : tr("%n elementos", nullptr, i - from)}, {"row", from}, {"count", i - from}, {"cover", l[m_view[cover]].path}, {"video", l[m_view[cover]].video}};
        from = i;
    }
    return out;
}
QString Photos::summary() const {
    int v = 0; const QList<Photo> &l = source(); for (int i : m_view) v += l[i].video;
    const int f = m_view.size() - v; QStringList s;
    if (f || !v) s << tr("%n fotos", nullptr, f);
    if (v) s << tr("%n vídeos", nullptr, v);
    return s.join(", ");
}

// ------------------------------------------------------------------------------------------ Favoritos y álbumes
void Photos::loadLibrary() {
    QFile f(dataDir() + "/biblioteca.json"); if (!f.open(QIODevice::ReadOnly)) return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    for (const QJsonValue &v : o["favoritas"].toArray()) m_favs.insert(v.toString());
    for (const QJsonValue &v : o["albumes"].toArray()) {
        const QJsonObject a = v.toObject(); Album x{a["id"].toString(), a["nombre"].toString(), {}};
        for (const QJsonValue &p : a["fotos"].toArray()) x.paths << p.toString();
        if (!x.id.isEmpty()) m_albums << x;
    }
}
void Photos::save() const {
    QDir().mkpath(dataDir());
    QStringList fav(m_favs.begin(), m_favs.end()); fav.sort();
    QJsonArray al; for (const Album &a : m_albums) al << QJsonObject{{"id", a.id}, {"nombre", a.name}, {"fotos", QJsonArray::fromStringList(a.paths)}};
    QSaveFile f(dataDir() + "/biblioteca.json"); if (!f.open(QIODevice::WriteOnly)) return;
    f.setPermissions(QFile::ReadOwner | QFile::WriteOwner);
    f.write(QJsonDocument(QJsonObject{{"favoritas", QJsonArray::fromStringList(fav)}, {"albumes", al}}).toJson()); f.commit();
}
QVariantList Photos::albums() const {
    QHash<QString, int> have; if (!m_albums.isEmpty()) { have.reserve(m_all.size()); for (int i = 0; i < m_all.size(); ++i) have.insert(m_all[i].path, i); }
    QVariantList out;
    for (const Album &a : m_albums) {
        int n = 0; QString cover; for (const QString &p : a.paths) if (have.contains(p)) { ++n; if (cover.isEmpty()) cover = p; }
        out << QVariantMap{{"id", a.id}, {"name", a.name}, {"count", n}, {"cover", cover}, {"video", isVideo(cover)}};
    }
    return out;
}
void Photos::setFavorite(const QStringList &paths, bool on) {
    for (const QString &p : paths) { if (on) m_favs.insert(p); else m_favs.remove(p); }
    save();
    if (m_section == "favoritas") rebuild();
    else { if (!m_view.isEmpty()) emit dataChanged(index(0), index(m_view.size() - 1), {FavRole}); emit listChanged(); }
}
QString Photos::newAlbum(const QString &name, const QStringList &paths) {
    const QString id = QUuid::createUuid().toString(QUuid::Id128).left(12);
    m_albums << Album{id, name.trimmed().isEmpty() ? tr("Álbum sin título") : name.trimmed(), paths};
    save(); emit listChanged(); return id;
}
void Photos::addTo(const QString &album, const QStringList &paths) {
    for (Album &a : m_albums) if (a.id == album) for (const QString &p : paths) if (!a.paths.contains(p)) a.paths << p;
    save(); if (m_section == "album:" + album) rebuild(); else emit listChanged();
}
void Photos::removeFrom(const QString &album, const QStringList &paths) {
    for (Album &a : m_albums) if (a.id == album) for (const QString &p : paths) a.paths.removeAll(p);
    save(); if (m_section == "album:" + album) rebuild(); else emit listChanged();
}
void Photos::renameAlbum(const QString &album, const QString &name) {
    if (name.trimmed().isEmpty()) return;
    for (Album &a : m_albums) if (a.id == album) a.name = name.trimmed();
    save(); emit listChanged();
}
void Photos::deleteAlbum(const QString &album) {
    for (int i = 0; i < m_albums.size(); ++i) if (m_albums[i].id == album) { m_albums.removeAt(i); break; }
    save(); if (m_section == "album:" + album) setSection("todas"); else emit listChanged();
}
void Photos::replaced(const QString &from, const QString &to) {
    if (from == to) return;
    if (m_favs.remove(from)) m_favs.insert(to);
    for (Album &a : m_albums) for (QString &p : a.paths) if (p == from) p = to;
    save();
}

// ------------------------------------------------------------------------------------------ Cámaras y tarjetas
void Photos::findDevices() {
    QVariantList l;
    for (const QStorageInfo &s : QStorageInfo::mountedVolumes()) {
        const QString m = s.rootPath();
        if (!s.isReady() || !(m.startsWith("/run/media/") || m.startsWith("/media/") || m.startsWith("/mnt/"))) continue;
        for (const QString &d : QDir(m).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) if (d.compare("DCIM", Qt::CaseInsensitive) == 0)
            l << QVariantMap{{"id", "disp:" + m + "/" + d}, {"name", s.name().isEmpty() ? QFileInfo(m).fileName() : s.name()}, {"path", m}};
    }
    if (l != m_devices) { m_devices = l; if (m_section.startsWith("disp:")) { bool still = false; for (const QVariant &v : l) still |= v.toMap()["id"] == m_section; if (!still) setSection("todas"); } emit devicesChanged(); }
}
void Photos::choose(const QString &title) {
    QJsonArray globs; for (const char *e : {"jpg", "jpeg", "png", "heic", "heif", "avif", "webp", "tif", "tiff", "gif", "mp4", "mov", "m4v", "mkv", "webm", "avi"}) globs << QStringLiteral("*.") + e << QStringLiteral("*.") + QString(e).toUpper();
    const QJsonObject req{{"mode", "open"}, {"title", title}, {"accept", tr("Importar")}, {"multiple", true}, {"folder", QStandardPaths::writableLocation(QStandardPaths::DownloadLocation)},
                          {"filters", QJsonArray{QJsonObject{{"name", tr("Fotos y vídeos")}, {"globs", globs}}}}};
    Pick::open(this, req, [this](const QStringList &l) { importFiles(l); });
}
void Photos::importFiles(const QStringList &paths) {
    if (m_importing || paths.isEmpty()) return;
    QStringList list; for (const QString &p : paths) { if (QFileInfo(p).isDir()) list << walk({p}); else if (isPhoto(p) || isVideo(p)) list << p; }
    m_importing = list.size(); emit importingChanged();
    QPointer<Photos> self(this); const QString base = root("p");
    QSet<QString> have; for (const Photo &p : m_all) have.insert(QFileInfo(p.path).fileName().toLower() + '|' + QString::number(p.size));
    QThreadPool::globalInstance()->start([self, list, base, have] {
        int ok = 0, skip = 0, left = list.size();
        for (const QString &f : list) {
            const QFileInfo fi(f);
            if (have.contains(fi.fileName().toLower() + '|' + QString::number(fi.size()))) ++skip;
            else {
                const QDate d = (isVideo(f) ? fi.lastModified() : ImageLab::takenAt(f)).date();
                const QString dir = base + '/' + d.toString("yyyy-MM"); QDir().mkpath(dir);
                QString to = dir + '/' + fi.fileName(); for (int n = 2; QFileInfo::exists(to); ++n) to = dir + '/' + fi.completeBaseName() + QString(" %1.").arg(n) + fi.suffix();
                const QString part = to + ".importando";          // si se desconecta a medias no queda una foto rota
                if (QFile::copy(f, part)) {
                    QFile t(part); if (t.open(QIODevice::ReadWrite)) { t.setFileTime(fi.lastModified(), QFileDevice::FileModificationTime); t.close(); }
                    t.setPermissions(QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther);
                    if (QFile::rename(part, to)) ++ok;
                } else QFile::remove(part);
            }
            --left; QMetaObject::invokeMethod(qApp, [self, left] { if (self && left > 0) { self->m_importing = left; emit self->importingChanged(); } });
        }
        QMetaObject::invokeMethod(qApp, [self, ok, skip] { if (!self) return; self->m_importing = 0; emit self->importingChanged(); emit self->imported(ok, skip); self->scan(); });
    });
}
