#include "filebrowser.h"
#include "filework.h"
#include "imagelab.h"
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
#include "bclocale.h"
#include <QLocale>
#include <QCollator>
#include <QRegularExpression>
#include <QSet>
#include <QSettings>
#include <algorithm>
#include <sys/xattr.h>

FileBrowser::FileBrowser(QObject *parent) : QAbstractListModel(parent) {
    m_settle.setSingleShot(true);
    m_settle.setInterval(120);   // agrupa ráfagas (copias, descargas) en una sola recarga
    connect(&m_settle, &QTimer::timeout, this, &FileBrowser::reload);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    connect(FileWork::self(), &FileWork::changed, this, &FileBrowser::workChanged);
    open(QDir::homePath());
}
bool FileBrowser::working() const { return FileWork::self()->busy(); }
double FileBrowser::workProgress() const { return FileWork::self()->progress(); }
QString FileBrowser::workLabel() const { return FileWork::self()->label(); }
QString FileBrowser::workDetail() const { return FileWork::self()->detail(); }
bool FileBrowser::workStoppable() const { return FileWork::self()->stoppable(); }
void FileBrowser::stopWork() { FileWork::self()->stop(); }

QHash<int, QByteArray> FileBrowser::roleNames() const {
    return {{NameRole, "name"}, {PathRole, "filePath"}, {KindRole, "kind"}, {IsDirRole, "isDir"},
            {SizeRole, "sizeText"}, {ModifiedRole, "modifiedText"}, {TagsRole, "tags"}, {MimeRole, "mime"}, {SectionRole, "section"}};
}

QVariant FileBrowser::data(const QModelIndex &i, int role) const {
    if (!i.isValid() || i.row() >= m_items.size()) return {};
    const QFileInfo &fi = m_items.at(i.row());
    switch (role) {
    case NameRole: return fi.fileName();
    case PathRole: return fi.absoluteFilePath();
    case KindRole: return kindFor(fi);
    case IsDirRole: return fi.isDir();
    case SizeRole: return sizeText(fi.size(), fi.isDir());
    case ModifiedRole: return whenText(fi.lastModified(), QDate::currentDate(), bcHours24);
    case TagsRole: return tagsOf(fi.absoluteFilePath());
    case MimeRole: return classText(fi);
    case SectionRole: return m_groups ? sectionOf(fi) : QString();
    }
    return {};
}

QString FileBrowser::classText(const QFileInfo &fi) {
    if (fi.isDir()) return tr("Carpeta");
    const QString c = QMimeDatabase().mimeTypeForFile(fi, QMimeDatabase::MatchExtension).comment();
    return c.isEmpty() ? tr("Documento") : c.left(1).toUpper() + c.mid(1);
}

QString FileBrowser::sizeText(qint64 b, bool dir) {
    if (dir) return QStringLiteral("--");
    if (b < 1000) return b == 1 ? tr("1 byte") : tr("%1 bytes").arg(b);
    const QLocale es = bcLocale();
    if (b < 999500) return es.toString(qRound64(b / 1e3)) + " KB";
    auto dec = [&es](double v, int n) {      // sin ceros de relleno: «12 MB», «928,8 MB», «1,25 GB»
        QString s = es.toString(v, 'f', n);
        while (s.contains(es.decimalPoint()) && (s.endsWith('0') || s.endsWith(es.decimalPoint()))) { const bool p = s.endsWith(es.decimalPoint()); s.chop(1); if (p) break; }
        return s;
    };
    if (b < 999950000) return dec(b / 1e6, 1) + " MB";
    if (b < 999995000000) return dec(b / 1e9, 2) + " GB";
    return dec(b / 1e12, 2) + " TB";
}

void FileBrowser::hoursChanged() { if (!m_items.isEmpty()) emit dataChanged(index(0), index(int(m_items.size()) - 1), {ModifiedRole}); }
QString FileBrowser::whenText(const QDateTime &t, const QDate &today, bool h24) {
    if (!t.isValid()) return QStringLiteral("--");
    const qint64 d = t.date().daysTo(today);
    const QString day = d == 0 ? tr("hoy") : d == 1 ? tr("ayer") : d == 2 ? tr("anteayer") : bcLocale().toString(t.date(), bcEnglish() ? "MMM d, yyyy" : "d MMM yyyy").remove('.');
    return day + ", " + bcHour(t.time(), h24);
}

QString FileBrowser::sectionOf(const QFileInfo &fi) const {
    if (m_sort == "clase") return classText(fi);
    if (m_sort == "etiquetas") { const QStringList t = tagsOf(fi.absoluteFilePath()); return t.isEmpty() ? tr("Sin etiquetas") : t.first().left(1).toUpper() + t.first().mid(1); }
    if (m_sort == "tamano") {
        if (fi.isDir()) return tr("Carpetas");
        const qint64 s = fi.size();
        return s >= 1000000000 ? tr("Más de 1 GB") : s >= 100000000 ? tr("De 100 MB a 1 GB") : s >= 1000000 ? tr("De 1 MB a 100 MB") : tr("Menos de 1 MB");
    }
    if (m_sort == "fecha") {
        const QDate d = fi.lastModified().date(), hoy = QDate::currentDate();
        const qint64 n = d.daysTo(hoy);
        if (n <= 0) return tr("Hoy");
        if (n == 1) return tr("Ayer");
        if (n <= 7) return tr("7 días anteriores");
        if (n <= 30) return tr("30 días anteriores");
        if (d.year() == hoy.year()) { const QString m = bcLocale().standaloneMonthName(d.month()); return m.left(1).toUpper() + m.mid(1); }
        return QString::number(d.year());
    }
    const QChar c = fi.fileName().normalized(QString::NormalizationForm_D).at(0).toUpper();
    return c.isLetter() ? QString(c) : QStringLiteral("#");
}

// Nombre: carpetas primero y orden natural («Tema 2» antes que «Tema 10»). El resto mezcla carpetas y archivos, como el Finder.
QFileInfoList FileBrowser::rebuild() {
    struct Row { QFileInfo fi; QString key; double n; };
    QList<Row> rows;
    for (const auto &fi : std::as_const(m_all)) {
        if (!m_filter.isEmpty() && !fi.fileName().contains(m_filter, Qt::CaseInsensitive)) continue;
        if (!m_tagFilter.isEmpty() && !tagsOf(fi.absoluteFilePath()).contains(m_tagFilter)) continue;
        Row r{fi, {}, 0};
        if (m_sort == "clase") r.key = classText(fi);
        else if (m_sort == "etiquetas") r.key = tagsOf(fi.absoluteFilePath()).join(',');
        else if (m_sort == "fecha") r.n = double(fi.lastModified().toMSecsSinceEpoch());
        else if (m_sort == "tamano") r.n = fi.isDir() ? -1 : double(fi.size());
        rows << r;
    }
    QCollator col(bcLocale());
    col.setNumericMode(true);
    col.setCaseSensitivity(Qt::CaseInsensitive);
    const bool byName = m_sort == "nombre", byNumber = m_sort == "fecha" || m_sort == "tamano", tags = m_sort == "etiquetas";
    std::stable_sort(rows.begin(), rows.end(), [&](const Row &a, const Row &b) {
        if (byName && a.fi.isDir() != b.fi.isDir() && !m_groups) return a.fi.isDir();
        if (byNumber && a.n != b.n) return m_desc ? a.n > b.n : a.n < b.n;
        if (tags && a.key.isEmpty() != b.key.isEmpty()) return b.key.isEmpty();          // sin etiqueta, al final
        if (!byName && !byNumber) if (const int c = col.compare(a.key, b.key)) return m_desc ? c > 0 : c < 0;
        const int c = col.compare(a.fi.fileName(), b.fi.fileName());
        return byName && m_desc ? c > 0 : c < 0;
    });
    QFileInfoList out;
    for (const Row &r : std::as_const(rows)) out << r.fi;
    return out;
}

// Pone la lista al día. La misma carpeta (algo creado, borrado, renombrado, otro orden o un filtro) cambia fila a fila, para
// que la vista lo anime: lo que se va se apaga, lo nuevo entra y lo demás se desliza. Otra carpeta, grupos o demasiados
// cambios a la vez: entera.
void FileBrowser::apply(bool whole) {
    const QFileInfoList now = rebuild();
    if (!whole && !m_groups && !m_items.isEmpty() && qMax(m_items.size(), now.size()) <= 400) {
        QSet<QString> had, has;
        for (const auto &f : std::as_const(m_items)) had << f.fileName();
        for (const auto &f : now) has << f.fileName();
        QList<int> gone, made;
        for (int i = 0; i < m_items.size(); ++i) if (!has.contains(m_items[i].fileName())) gone << i;
        for (int i = 0; i < now.size(); ++i) if (!had.contains(now[i].fileName())) made << i;
        if (gone.size() + made.size() <= 80) {
            // Un cambio de nombre no es quitar uno y poner otro: se queda en su sitio
            if (gone.size() == 1 && made.size() == 1 && m_items[gone[0]].size() == now[made[0]].size() && m_items[gone[0]].lastModified() == now[made[0]].lastModified()) {
                m_items[gone[0]] = now[made[0]];
                emit dataChanged(index(gone[0]), index(gone[0]));
                gone.clear();
            }
            for (int k = gone.size() - 1; k >= 0; --k) { beginRemoveRows({}, gone[k], gone[k]); m_items.removeAt(gone[k]); endRemoveRows(); }
            for (int i = 0; i < now.size(); ++i) {
                int j = i;
                while (j < m_items.size() && m_items[j].fileName() != now[i].fileName()) ++j;
                if (j >= m_items.size()) { beginInsertRows({}, i, i); m_items.insert(i, now[i]); endInsertRows(); continue; }
                if (j != i) { beginMoveRows({}, j, j, {}, i); m_items.move(j, i); endMoveRows(); }
                const bool other = m_items[i].lastModified() != now[i].lastModified() || m_items[i].size() != now[i].size();
                m_items[i] = now[i];
                if (other) emit dataChanged(index(i), index(i));
            }
            return;
        }
    }
    beginResetModel();
    m_items = now;
    endResetModel();
}

void FileBrowser::applySort(const QString &key, bool desc, bool groups) {
    static const QStringList ok{"nombre", "clase", "fecha", "tamano", "etiquetas"};
    m_sort = ok.contains(key) ? key : ok.first();
    m_desc = desc;
    const bool grouped = m_groups != groups;
    m_groups = groups;
    apply(grouped);
    if (m_keepSort) {
        QSettings s("BC-OS", "bc-shell");
        s.setValue("archivosOrden", m_sort); s.setValue("archivosDescendente", m_desc); s.setValue("archivosGrupos", m_groups);
    }
    emit sortChanged();
}
void FileBrowser::sortBy(const QString &key) {
    if (key == m_sort) applySort(key, !m_desc, m_groups);
    else applySort(key, key == "fecha" || key == "tamano", m_groups);     // lo más nuevo o lo más grande, primero
}
void FileBrowser::restoreSort() {
    QSettings s("BC-OS", "bc-shell");
    applySort(s.value("archivosOrden", "nombre").toString(), s.value("archivosDescendente", false).toBool(), s.value("archivosGrupos", false).toBool());
    m_keepSort = true;
    setShowHidden(s.value("archivosOcultos", false).toBool());
}
void FileBrowser::setShowHidden(bool h) {
    if (h == m_hidden) return;
    m_hidden = h;
    if (m_keepSort) QSettings("BC-OS", "bc-shell").setValue("archivosOcultos", h);
    emit hiddenChanged();
    if (!m_path.isEmpty()) reload();
}
int FileBrowser::rowOf(const QString &path) const {
    for (int i = 0; i < m_items.size(); ++i) if (m_items.at(i).absoluteFilePath() == path) return i;
    return -1;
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
    QFileInfoList fresh = available ? d.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | (m_hidden ? QDir::Hidden : QDir::Filter(0)),
                                                            QDir::DirsFirst | QDir::IgnoreCase | QDir::Name)
                                          : QFileInfoList();
    // La carpeta técnica de los discos de Linux no pinta nada a la vista (con «Mostrar ocultos», sí)
    if (!m_hidden) fresh.removeIf([](const QFileInfo &f) { return f.fileName() == "lost+found"; });
    fresh.removeIf([](const QFileInfo &f) { return f.fileName().startsWith(".bc-copia-"); });      // copias a medias (FileWork): aún no son de nadie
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
    const bool other = clean != m_path || available != m_available;
    m_path = clean;
    m_available = available;
    m_appliedTag = m_tagFilter;
    m_all = fresh;
    apply(other);
    emit pathChanged();
    emit countChanged();
}

void FileBrowser::refilter() {
    apply(false);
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
    if (isArchive(fi.fileName()) && extract(fi.absoluteFilePath())) return;      // doble clic: se descomprime al lado
    const QString xdg = QStandardPaths::findExecutable("xdg-open");
    if (xdg.isEmpty() || !QProcess::startDetached(xdg, {fi.absoluteFilePath()}))
        emit operationFailed(tr("No hay ninguna aplicación para abrir «%1»").arg(fi.fileName()));
}

namespace {
QString dataHome() {
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
}
QString uniqueName(const QDir &dir, const QString &name, const QString &info = {}) {      // info: carpeta de fichas de la papelera, que tampoco puede tenerlo
    const auto taken = [&](const QString &n) { return dir.exists(n) || QFileInfo(dir.filePath(n)).isSymLink() || (!info.isEmpty() && QFileInfo::exists(info + "/" + n + ".trashinfo")); };
    if (!taken(name)) return name;
    const QFileInfo fi(name);
    const QString base = fi.completeBaseName().isEmpty() ? name : fi.completeBaseName();
    const QString ext = fi.suffix().isEmpty() ? QString() : "." + fi.suffix();
    for (int i = 2; i < 10000; ++i) {
        const QString c = base + " " + QString::number(i) + ext;       // sin .arg: «docs%2Finforme» lleva un %2 en su nombre
        if (!taken(c)) return c;
    }
    return name + "." + QString::number(QDateTime::currentMSecsSinceEpoch());
}
// «archivo copia», «archivo copia 2»… como en el Finder
QString copyName(const QDir &dir, const QString &name, bool folder) {
    if (!dir.exists(name) && !QFileInfo(dir.filePath(name)).isSymLink()) return name;
    const QFileInfo fi(name);
    const QString ext = folder || fi.suffix().isEmpty() || fi.completeBaseName().isEmpty() ? QString() : "." + fi.suffix();
    const QString stem = ext.isEmpty() ? name : fi.completeBaseName();
    for (int n = 1;; ++n) {
        const QString c = stem + (n == 1 ? FileBrowser::tr(" copia") : FileBrowser::tr(" copia %1").arg(n)) + ext;
        if (!dir.exists(c) && !QFileInfo(dir.filePath(c)).isSymLink()) return c;
    }
}
// Cambia varios nombres a la vez pasando por nombres provisionales: así «1, 2, 3» → «2, 3, 4» no choca consigo mismo.
// O todos o ninguno.
bool renameAll(const QStringList &from, const QStringList &to) {
    QStringList mid;
    const QString mark = QStringLiteral("/.bc-renombrar-%1-").arg(QDateTime::currentMSecsSinceEpoch());
    bool ok = true;
    for (int i = 0; i < from.size() && ok; ++i) {
        const QString m = QFileInfo(from.at(i)).absolutePath() + mark + QString::number(i);
        ok = QDir().rename(from.at(i), m);
        if (ok) mid << m;
    }
    int done = 0;
    for (; ok && done < mid.size(); ++done) ok = !QFileInfo::exists(to.at(done)) && QDir().rename(mid.at(done), to.at(done));
    if (ok) return true;
    if (mid.size() == from.size()) --done;                  // el que ha fallado sigue en su nombre provisional
    for (int i = 0; i < done; ++i) QDir().rename(to.at(i), mid.at(i));
    for (int i = 0; i < mid.size(); ++i) QDir().rename(mid.at(i), from.at(i));
    return false;
}
// Lo hecho, para poder deshacerlo. Común a todas las vistas del programa (lista, columnas y carpetas desplegadas)
struct Step { QString from, to, extra; };                   // from vacío: «to» es nuevo · extra: ficha .trashinfo
struct Done { QString label; QList<Step> steps; };
QList<Done> s_done;
int s_group = 0;
bool s_open = false;                                        // el grupo ya tiene su entrada
void note(const QString &label, const Step &st) {
    if (s_group > 0 && s_open && !s_done.isEmpty()) { s_done.last().steps << st; return; }
    s_done << Done{label, {st}};
    s_open = s_group > 0;
    if (s_done.size() > 50) s_done.removeFirst();
}
void grouped(bool begin) { s_group = begin ? s_group + 1 : qMax(0, s_group - 1); if (begin && s_group == 1) s_open = false; }
}  // namespace
static FileWork::Haul toTrash(const QString &path);

QString FileBrowser::undoLabel() const { return s_done.isEmpty() ? QString() : s_done.last().label; }
void FileBrowser::group(bool begin) { grouped(begin); }
bool FileBrowser::undo() {
    if (s_done.isEmpty()) return false;
    const Done d = s_done.takeLast();
    FileWork::Hauls back;
    bool all = true;
    // Varios renombrados a la vez: se deshacen a la vez (pueden haberse intercambiado los nombres)
    if (d.steps.size() > 1 && std::all_of(d.steps.cbegin(), d.steps.cend(), [](const Step &st) {
            return !st.from.isEmpty() && st.extra.isEmpty() && QFileInfo(st.from).absolutePath() == QFileInfo(st.to).absolutePath(); })) {
        QStringList now, was;
        for (const Step &st : d.steps) { now << st.to; was << st.from; }
        all = renameAll(now, was);
    } else for (int i = d.steps.size() - 1; i >= 0; --i) {
        const Step &st = d.steps.at(i);
        const QFileInfo now(st.to);
        if (!now.exists() && !now.isSymLink()) { all = false; continue; }
        if (st.from.isEmpty()) { back << toTrash(st.to); continue; }   // creado o copiado: a la papelera, nunca se borra
        QDir().mkpath(QFileInfo(st.from).absolutePath());
        if (QFileInfo::exists(st.from) || QFileInfo(st.from).isSymLink()) { all = false; continue; }
        back << FileWork::Haul{st.to, QFileInfo(st.from).absolutePath(), false, [f = st.from] { return QFileInfo::exists(f) ? QString() : f; },
                               [x = st.extra](const QString &, bool ok) { if (ok && !x.isEmpty()) QFile::remove(x); }, {}, false};
    }
    const QPointer<FileBrowser> me(this);
    auto good = std::make_shared<bool>(all);
    const auto end = [me, good](const FileWork::Hauls &l, const QString &) {
        for (const auto &h : l) *good = *good && h.ok;
        if (!me) return;
        if (!*good) emit me->operationFailed(tr("No se pudo deshacer del todo: algo ha cambiado desde entonces"));
        me->reload();
    };
    if (back.isEmpty()) end({}, {}); else FileWork::self()->haul(back, tr("Deshaciendo «%1»…").arg(d.label), end);
    emit undoChanged();
    return *good;
}

QString FileBrowser::expand(const QString &text) const {
    QString t = text.trimmed();
    if (t.startsWith("file://")) t = QUrl(t).toLocalFile();
    if (t == "~" || t.startsWith("~/")) t = QDir::homePath() + t.mid(1);
    if (t.isEmpty()) return {};
    return t.startsWith('/') ? t : m_path + "/" + t;
}
bool FileBrowser::goTo(const QString &text) {
    const QString p = QDir::cleanPath(expand(text));
    const QFileInfo fi(p);
    if (text.trimmed().isEmpty() || !fi.exists()) return false;
    open(fi.isDir() ? p : fi.absolutePath());
    return true;
}
QStringList FileBrowser::complete(const QString &text) const {
    const QString p = expand(text);
    if (p.isEmpty()) return {};
    const int cut = p.lastIndexOf('/');
    const QString dir = p.left(cut + 1), head = p.mid(cut + 1);
    QStringList out;
    const auto flags = QDir::Dirs | QDir::NoDotAndDotDot | (head.startsWith('.') ? QDir::Hidden : QDir::Filter(0));
    for (const QString &n : QDir(dir).entryList(flags, QDir::IgnoreCase | QDir::LocaleAware | QDir::Name)) {
        if (!n.startsWith(head, Qt::CaseInsensitive)) continue;
        out << dir + n;
        if (out.size() >= 8) break;
    }
    return out;
}

QString FileBrowser::trashPath() const { return dataHome() + "/Trash/files"; }
bool FileBrowser::inTrash() const { return m_path == QDir::cleanPath(trashPath()); }
void FileBrowser::openTrash() { QDir().mkpath(trashPath()); QDir().mkpath(dataHome() + "/Trash/info"); open(trashPath()); }
QString FileBrowser::nameAt(int row) const { return row >= 0 && row < m_items.size() ? m_items.at(row).fileName() : QString(); }

QString FileBrowser::createFolder(const QString &name) {
    const QString n = name.trimmed();
    if (n.isEmpty() || n.contains('/')) { emit operationFailed(tr("Nombre no válido")); return {}; }
    const QString made = uniqueName(QDir(m_path), n);
    if (!QDir(m_path).mkdir(made)) { emit operationFailed(tr("No se pudo crear la carpeta")); return {}; }
    note(tr("Nueva carpeta"), {QString(), QDir(m_path).filePath(made), QString()}); emit undoChanged();
    reload();
    return QDir(m_path).filePath(made);
}
bool FileBrowser::newFolder(const QString &name) { return !createFolder(name).isEmpty(); }

bool FileBrowser::renameAt(int row, const QString &newName) {
    return row >= 0 && row < m_items.size() && renamePath(m_items.at(row).absoluteFilePath(), newName);
}
bool FileBrowser::renamePath(const QString &path, const QString &newName) {
    const QFileInfo fi(path);
    if (!fi.exists() && !fi.isSymLink()) return false;
    const QString n = newName.trimmed();
    if (n.isEmpty() || n.contains('/') || n == "." || n == "..") { emit operationFailed(tr("Nombre no válido")); return false; }
    if (n == fi.fileName()) return true;
    const QString to = fi.absolutePath() + "/" + n;
    // (en una memoria FAT, cambiar solo mayúsculas es el mismo archivo: se deja)
    if (QFileInfo::exists(to) && QFileInfo(to).canonicalFilePath() != fi.canonicalFilePath()) { emit operationFailed(tr("Ya existe un elemento con ese nombre")); return false; }
    if (!QDir().rename(fi.absoluteFilePath(), to)) { emit operationFailed(tr("No se pudo cambiar el nombre")); return false; }
    note(tr("Renombrar"), {fi.absoluteFilePath(), to, QString()}); emit undoChanged();
    reload();
    return true;
}
// Renombrar varios de una vez
bool FileBrowser::renameMany(const QStringList &paths, const QStringList &names) {
    if (paths.isEmpty() || paths.size() != names.size()) return false;
    QStringList to;
    for (int i = 0; i < paths.size(); ++i) {
        const QString n = names.at(i).trimmed(), t = QFileInfo(paths.at(i)).absolutePath() + "/" + n;
        if (n.isEmpty() || n.contains('/') || n == "." || n == "..") { emit operationFailed(tr("Nombre no válido")); return false; }
        if (to.contains(t) || (QFileInfo::exists(t) && !paths.contains(t))) { emit operationFailed(tr("Ya existe un elemento con ese nombre")); return false; }
        to << t;
    }
    QStringList a, b;
    for (int i = 0; i < paths.size(); ++i) if (paths.at(i) != to.at(i)) { a << paths.at(i); b << to.at(i); }
    const bool ok = renameAll(a, b);
    if (ok) {
        group(true);
        for (int i = 0; i < a.size(); ++i) note(tr("Renombrar"), {a.at(i), b.at(i), QString()});
        group(false);
    }
    if (!ok) emit operationFailed(tr("No se pudo cambiar el nombre"));
    reload();
    emit undoChanged();
    return ok;
}

// Unidad externa a la que pertenece una ruta (UDisks monta en /run/media/<usuario>/<nombre>)
static QString external(const QString &p) {
    if (!p.startsWith("/run/media/") && !p.startsWith("/media/") && !p.startsWith("/mnt/")) return {};
    return QStorageInfo(p).rootPath();
}
bool FileBrowser::transfer(const QString &src, const QString &dir, bool copy) { return bring({src}, dir, copy); }
static QString one(const QStringList &l, const QString &single, const QString &many) { return l.size() == 1 ? single.arg(QFileInfo(l.first()).fileName()) : many; }
bool FileBrowser::bring(const QStringList &paths, const QString &into, bool copy) {
    const QDir d(into);
    if (!d.exists()) return false;
    const QString dst = QFileInfo(into).absoluteFilePath();
    FileWork::Hauls l; QStringList names; bool copies = copy;
    for (const QString &p : paths) {
        const QFileInfo fi(p);
        if (!fi.exists() && !fi.isSymLink()) continue;
        // Entre unidades distintas arrastrar copia, como en macOS: el original se queda donde estaba
        const bool keep = copy || external(p) != external(into);
        // Soltar en su propia carpeta o dentro de sí misma no hace nada (como en el Finder)
        const QString src = fi.absoluteFilePath(), name = fi.fileName(); const bool folder = fi.isDir();
        if (!keep && fi.absolutePath() == dst) continue;
        if (folder && !fi.isSymLink() && (dst == src || dst.startsWith(src + "/"))) { emit operationFailed(keep ? tr("No se puede copiar una carpeta dentro de sí misma") : tr("No se puede mover una carpeta dentro de sí misma")); continue; }
        copies = copies || keep; names << src;
        l << FileWork::Haul{src, dst, keep, [d, name, folder, keep] { return d.filePath(keep ? copyName(d, name, folder) : uniqueName(d, name)); }, {}, {}, false};
    }
    if (l.isEmpty()) return false;
    const QString where = FileWork::nameOf(dst), what = copies ? one(names, tr("Copiando «%1»"), tr("Copiando %n ítems", nullptr, int(names.size()))) : one(names, tr("Moviendo «%1»"), tr("Moviendo %n ítems", nullptr, int(names.size())));
    const QPointer<FileBrowser> me(this);
    FileWork::self()->haul(l, tr("%1 a «%2»").arg(what, where), [me, dst, copies](const FileWork::Hauls &l, const QString &why) {
        QStringList made; bool all = true;
        const bool own = s_group == 0; if (own) grouped(true);
        for (const auto &h : l) { all = all && h.ok; if (h.ok) { made << h.to; note(h.keep ? tr("Copiar") : tr("Mover"), {h.keep ? QString() : h.from, h.to, QString()}); } }
        if (own) grouped(false);
        if (!me) return;
        if (why != "-" && (!all || !why.isEmpty())) emit me->operationFailed(!why.isEmpty() ? why : copies ? tr("No se pudo copiar") : tr("No se pudo mover"));
        emit me->undoChanged();
        me->reload();
        if (!made.isEmpty()) emit me->landed(dst, made);
    });
    reload();                                               // lo que voló hacia la carpeta sigue en su sitio hasta que acabe
    return true;
}

bool FileBrowser::trashAt(int row) {
    if (row < 0 || row >= m_items.size() || inTrash()) return false;
    return trashFile(m_items.at(row).absoluteFilePath());
}

// La ficha (.trashinfo) se escribe al elegir el nombre y se quita si al final no llega
static FileWork::Haul toTrash(const QString &path) {
    const QString files = dataHome() + "/Trash/files", info = dataHome() + "/Trash/info", src = QFileInfo(path).absoluteFilePath();
    QDir().mkpath(files); QDir().mkpath(info);
    return {src, files, false, [src, files, info]() -> QString {
        const QString name = uniqueName(QDir(files), QFileInfo(src).fileName(), info);
        QSaveFile f(info + "/" + name + ".trashinfo");
        if (!f.open(QIODevice::WriteOnly)) return {};
        f.write("[Trash Info]\nPath=" + QUrl::toPercentEncoding(src, "/") + "\nDeletionDate=" + QDateTime::currentDateTime().toString("yyyy-MM-ddThh:mm:ss").toUtf8() + "\n");
        return f.commit() ? files + "/" + name : QString();
    }, [info](const QString &to, bool ok) { if (!ok && !to.isEmpty()) QFile::remove(info + "/" + QFileInfo(to).fileName() + ".trashinfo"); }, {}, false};
}
static bool trashable(const QString &p, const QString &trash) { const QFileInfo fi(p); return (fi.exists() || fi.isSymLink()) && !fi.absoluteFilePath().startsWith(QDir::cleanPath(trash) + "/"); }
int FileBrowser::trash(const QStringList &paths) {
    FileWork::Hauls l; QStringList names;
    for (const QString &p : paths) if (trashable(p, trashPath())) { l << toTrash(p); names << p; }
    if (l.isEmpty()) return 0;
    const QPointer<FileBrowser> me(this);
    auto gone = std::make_shared<int>(int(l.size()));
    FileWork::self()->haul(l, tr("%1 a la papelera").arg(one(names, tr("Moviendo «%1»"), tr("Moviendo %n ítems", nullptr, int(names.size())))), [me, gone](const FileWork::Hauls &l, const QString &why) {
        const bool own = s_group == 0; if (own) grouped(true);
        for (const auto &h : l) if (h.ok) note(tr("Mover a la papelera"), {h.from, h.to, dataHome() + "/Trash/info/" + QFileInfo(h.to).fileName() + ".trashinfo"}); else --*gone;
        if (own) grouped(false);
        if (!me) return;
        if (why != "-" && *gone < l.size()) emit me->operationFailed(why.isEmpty() ? tr("No se pudo mover a la papelera") : why);
        emit me->undoChanged();
        me->reload();
    });
    return *gone;
}
bool FileBrowser::trashFile(const QString &src, bool wait) { return !wait ? trash({src}) > 0 : trashable(src, trashPath()) && FileWork::haulNow(toTrash(src)); }

bool FileBrowser::isArchive(const QString &name) {
    static const QRegularExpression re(R"(\.(zip|tar|tgz|tbz2|txz|tar\.(gz|bz2|xz|zst)|7z|rar)$)", QRegularExpression::CaseInsensitiveOption);
    return re.match(name).hasMatch();
}
bool FileBrowser::compress(const QStringList &paths) {
    const QString exe = QStandardPaths::findExecutable("bsdtar");
    if (paths.isEmpty() || exe.isEmpty()) { emit operationFailed(tr("No se pudo comprimir")); return false; }
    const QFileInfo first(paths.first());
    const QDir dir(first.absolutePath());
    const QString out = dir.filePath(uniqueName(dir, (paths.size() == 1 ? first.fileName() : tr("Archivo")) + ".zip"));
    QStringList a{"--format", "zip", "-cf", out, "-C", dir.path()};
    for (const QString &p : paths) {
        const QFileInfo fi(p);
        if (fi.absolutePath() != dir.path()) continue;
        a << (fi.fileName().startsWith('@') || fi.fileName().startsWith('-') ? "./" + fi.fileName() : fi.fileName());   // «@x» y «-x» tienen otro sentido para bsdtar
    }
    const QPointer<FileBrowser> me(this); auto code = std::make_shared<int>(0);
    FileWork::self()->add(one(paths, tr("Comprimiendo «%1»"), tr("Comprimiendo %n ítems", nullptr, int(paths.size()))), [exe, a, paths, out, code](FileWork::Run &r) {
        qint64 all = 0; for (const QString &p : paths) all += FileWork::weigh(p, [&r] { return r.stopped(); });
        r.of(all); *code = r.stopped() ? -2 : r.exec(exe, a);
        if (*code != 0) QFile::remove(out);
    }, [me, code] { if (!me) return; if (*code != 0 && *code != -2) emit me->operationFailed(tr("No se pudo comprimir")); me->reload(); });
    return true;
}
bool FileBrowser::extract(const QString &archive) {
    const QString exe = QStandardPaths::findExecutable("bsdtar");
    const QFileInfo fi(archive);
    if (exe.isEmpty() || !fi.isFile()) return false;
    const QDir dir(fi.absolutePath());
    const QString tmp = dir.filePath(uniqueName(dir, ".descomprimir-" + QString::number(QDateTime::currentMSecsSinceEpoch())));
    if (!QDir().mkpath(tmp)) { emit operationFailed(tr("No se puede escribir en esta carpeta")); return true; }
    const QPointer<FileBrowser> me(this); auto code = std::make_shared<int>(0);
    FileWork::self()->add(tr("Descomprimiendo «%1»").arg(fi.fileName()), [exe, fi, tmp, dir, code](FileWork::Run &r) {      // sin -P: bsdtar rechaza rutas absolutas y «..»
        r.of(fi.size()); *code = r.exec(exe, {"-xf", fi.absoluteFilePath(), "-C", tmp});
        const QDir t(tmp);
        const QStringList got = t.entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot);
        if (*code == 0 && got.isEmpty()) *code = 1;
        if (*code != 0) { QDir(tmp).removeRecursively(); return; }
        QString base = fi.fileName();
        base.remove(QRegularExpression(R"((\.tar)?\.[^.]+$)"));
        if (got.size() == 1) { QDir().rename(t.filePath(got.first()), dir.filePath(uniqueName(dir, got.first()))); QDir().rmdir(tmp); }
        else QDir().rename(tmp, dir.filePath(uniqueName(dir, base.isEmpty() ? tr("Carpeta") : base)));
    }, [me, code, fi] { if (!me) return; if (*code != 0 && *code != -2) emit me->operationFailed(tr("No se pudo descomprimir «%1»").arg(fi.fileName())); me->reload(); });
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
    const QDir home(target.absolutePath()); const QPointer<FileBrowser> me(this); auto good = std::make_shared<bool>(true);
    FileWork::self()->haul({{m_items.at(row).absoluteFilePath(), home.path(), false, [home, n = target.fileName()] { return home.filePath(uniqueName(home, n)); },
                             [infoPath](const QString &, bool ok) { if (ok) QFile::remove(infoPath); }, {}, false}}, tr("Devolviendo «%1» a su sitio").arg(target.fileName()),
                           [me, good](const FileWork::Hauls &l, const QString &why) {
        *good = l.first().ok; if (!me) return;
        if (!*good && why != "-") emit me->operationFailed(why.isEmpty() ? tr("No se pudo restaurar") : why);
        me->reload();
    });
    return *good;
}

bool FileBrowser::deleteAt(int row) {
    if (row < 0 || row >= m_items.size() || !inTrash()) return false;
    const QFileInfo fi = m_items.at(row);
    // Una carpeta con miles de archivos tarda: tampoco se hace en el hilo de la ventana
    const QPointer<FileBrowser> me(this); auto good = std::make_shared<bool>(false);
    const QString info = dataHome() + "/Trash/info/" + fi.fileName() + ".trashinfo";
    FileWork::self()->add(tr("Eliminando «%1»").arg(fi.fileName()), [fi, info, good](FileWork::Run &r) {
        r.steady(); *good = fi.isDir() && !fi.isSymLink() ? QDir(fi.absoluteFilePath()).removeRecursively() : QFile::remove(fi.absoluteFilePath());
        if (*good) QFile::remove(info);
    }, [me, good] { if (!me) return; if (!*good) emit me->operationFailed(tr("No se pudo eliminar")); me->reload(); });
    return true;
}

// Vaciar la papelera en otro hilo (antes bloqueaba la interfaz con papeleras grandes), con progreso por elemento
bool FileBrowser::emptyTrash() {
    if (working() && workLabel() == tr("Vaciando la Papelera…")) return false;
    const QDir files(trashPath());
    const QString infoDir = dataHome() + "/Trash/info";
    const QFileInfoList entries = files.entryInfoList(QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    const auto clearInfo = [infoDir] { for (const QFileInfo &fi : QDir(infoDir).entryInfoList(QDir::Files)) QFile::remove(fi.absoluteFilePath()); };
    if (entries.isEmpty()) { clearInfo(); if (inTrash()) reload(); return true; }
    const QPointer<FileBrowser> me(this); auto good = std::make_shared<bool>(true);
    FileWork::self()->add(tr("Vaciando la Papelera…"), [entries, infoDir, clearInfo, good](FileWork::Run &r) {
        r.of(entries.size());
        for (int i = 0; i < entries.size() && !r.stopped(); ++i) {
            const QFileInfo &fi = entries.at(i);
            const bool ok = fi.isDir() && !fi.isSymLink() ? QDir(fi.absoluteFilePath()).removeRecursively() : QFile::remove(fi.absoluteFilePath());
            if (ok) QFile::remove(infoDir + "/" + fi.fileName() + ".trashinfo");
            *good = *good && ok; r.at(i + 1, tr("%1 de %2").arg(QLocale().toString(i + 1), QLocale().toString(entries.size())));
        }
        if (*good && !r.stopped()) clearInfo();
    }, [me, good] {
        if (!me) return;
        if (!*good) emit me->operationFailed(tr("No se pudo vaciar la papelera"));
        if (me->inTrash()) me->reload();
    });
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
    } else if (const QString vol = external(m_path); vol.size() > 1) {      // unidad externa: la ruta empieza en ella
        out.push_back(QVariantMap{{"name", QFileInfo(vol).fileName()}, {"path", vol}, {"home", false}});
        parts = m_path.mid(vol.size()).split('/', Qt::SkipEmptyParts);
        acc = vol;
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
    if (row < 0 || row >= m_items.size() || !tagFile(m_items.at(row).absoluteFilePath(), color)) return false;
    emit dataChanged(index(row), index(row), {TagsRole});
    return true;
}
bool FileBrowser::tagFile(const QString &path, const QString &color) {
    static const QStringList ok{"rojo", "naranja", "amarillo", "verde", "azul", "morado", "gris"};
    if (!QFileInfo::exists(path) || (!color.isEmpty() && !ok.contains(color))) return false;
    const QByteArray p = QFile::encodeName(path);
    QStringList t = tagsOf(path);
    if (color.isEmpty()) t.clear(); else if (t.contains(color)) t.removeAll(color); else t << color;
    int r = t.isEmpty() ? removexattr(p.constData(), "user.xdg.tags") : setxattr(p.constData(), "user.xdg.tags", t.join(',').toUtf8().constData(), t.join(',').toUtf8().size(), 0);
    if (r != 0 && !(t.isEmpty() && errno == ENODATA)) { emit operationFailed(tr("Este sistema de archivos no admite etiquetas")); return false; }
    return true;
}
void FileBrowser::setTagFilter(const QString &color) { m_tagFilter = color; load(m_path); }
QString FileBrowser::textPreview(const QString &path, int maxBytes) const {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray b = f.read(qBound(256, maxBytes, 1000000));
    if (b.contains('\0')) return {};
    return QString::fromUtf8(b);
}
// ---- EXIF (JPEG): solo las etiquetas que se muestran ------------------------------------------------------
QVariantMap FileBrowser::parseExif(const QByteArray &d) {
    QVariantMap out;
    QByteArray t;   // bloque TIFF
    int p = 2;
    if (d.startsWith("MM") || d.startsWith("II")) t = d;                // ya suelto (HEIC)
    else if (d.size() < 4 || uchar(d[0]) != 0xFF || uchar(d[1]) != 0xD8) return out;
    while (t.isEmpty() && p + 4 <= d.size() && uchar(d[p]) == 0xFF) {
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
    const QLocale es = bcLocale();
    QStringList exp;
    if (const double f = tags.value(0x829D).toDouble(); f > 0) exp << QString("ƒ/%1").arg(es.toString(f, 'g', 2));
    if (const double s = tags.value(0x829A).toDouble(); s > 0) exp << (s < 1 ? QString("1/%1 s").arg(qRound(1 / s)) : QString("%1 s").arg(es.toString(s, 'g', 3)));
    if (const int iso = tags.value(0x8827).toInt(); iso > 0) exp << QString("ISO %1").arg(iso);
    if (const double fl = tags.value(0x920A).toDouble(); fl > 0) exp << QString("%1 mm").arg(es.toString(fl, 'g', 3));
    if (!exp.isEmpty()) out["exposure"] = exp.join(" · ");
    const QDateTime dt = QDateTime::fromString(tags.value(0x9003, tags.value(0x0132)).toString(), "yyyy:MM:dd HH:mm:ss");
    if (dt.isValid()) out["taken"] = es.toString(dt.date(), bcEnglish() ? "MMMM d, yyyy" : "d 'de' MMMM 'de' yyyy") + ", " + bcHour(dt.time());
    return out;
}

QVariantMap FileBrowser::imageInfo(const QString &path) {
    QImageReader r(path);
    r.setAutoTransform(true);
    if (!r.canRead()) return {};
    QSize s = r.size();
    if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
    QVariantMap out;
    const QString ext = QFileInfo(path).suffix().toLower();
    QFile f(path);
    if (ext == "heic" || ext == "heif" || ext == "avif") out = parseExif(ImageLab::exifOf(path));
    else if (f.open(QIODevice::ReadOnly)) out = parseExif(f.read(256 * 1024));
    if (s.isValid()) out["dimensions"] = QString("%1 × %2").arg(s.width()).arg(s.height());
    out["format"] = QString::fromLatin1(r.format()).toUpper();
    return out;
}

QVariantMap FileBrowser::infoForPath(const QString &path) const {
    const QFileInfo fi(path);
    if (!fi.exists()) return {};
    return {{"name", fi.fileName()}, {"path", fi.absoluteFilePath()}, {"kind", kindFor(fi)}, {"isDir", fi.isDir()},
            {"size", sizeText(fi.size(), fi.isDir())}, {"modified", whenText(fi.lastModified(), QDate::currentDate(), bcHours24)},
            {"mime", classText(fi)}};
}

QVariantList FileBrowser::rowsOf(const QString &kind) const {
    QVariantList l;
    for (int i = 0; i < m_items.size(); ++i) if (kindFor(m_items.at(i)) == kind) l << i;
    return l;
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
    return sizeText(st.bytesAvailable(), false);
}
