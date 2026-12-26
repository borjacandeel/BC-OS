#include "filework.h"
#include "filebrowser.h"
#include <QCoreApplication>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStorageInfo>
#include <QThread>
#include <cerrno>
#include <cstdio>
#include <csignal>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#ifndef RENAME_NOREPLACE
#define RENAME_NOREPLACE 1
#endif

FileWork *FileWork::self() { static auto *w = new FileWork; return w; }
FileWork::FileWork() : QObject(QCoreApplication::instance()) {
    // Al cerrar la sesión no se deja un hilo a medias: se para, recoge lo suyo y se sale
    connect(QCoreApplication::instance(), &QCoreApplication::aboutToQuit, this, [this] { m_line.clear(); if (m_stop) *m_stop = true; if (m_thread) m_thread->wait(8000); });
}

void FileWork::stop() { if (stoppable() && m_stop) *m_stop = true; }
void FileWork::add(const QString &label, std::function<void(Run &)> work, std::function<void()> done) {
    m_line << Job{label, std::move(work), std::move(done)};
    if (!m_busy) next();
}
void FileWork::next() {
    if (m_line.isEmpty()) { if (m_busy) { m_busy = false; m_steady = false; emit changed(); } return; }
    const Job j = m_line.takeFirst();
    m_busy = true; m_steady = false; m_progress = 0; m_label = j.label; m_detail.clear(); m_since.start();
    auto stop = std::make_shared<std::atomic<bool>>(false); m_stop = stop;
    m_thread = QThread::create([j, stop] { Run r; r.m_stop = stop; j.work(r); });
    connect(m_thread, &QThread::finished, this, [this, j, t = m_thread] {
        t->deleteLater(); m_thread = nullptr; m_stop.reset();
        if (m_line.isEmpty()) { m_progress = 1; m_busy = false; m_steady = false; emit changed(); }
        if (j.done) j.done();
        if (!m_thread) next();
    });
    m_thread->start(QThread::LowPriority);
    emit changed();
}
void FileWork::hear(qint64 done, qint64 total, bool steady, const QString &say) {
    if (!m_busy) return;
    m_steady = steady;
    if (total > 0) m_progress = std::clamp(double(done) / double(total), m_progress, 1.0);     // nunca hacia atrás
    QString d = say;
    if (d.isEmpty() && total > 0) {
        d = sizes(std::min(done, total), total);
        const qint64 ms = m_since.elapsed();
        if (ms > 3000 && done > 0 && done < total) { const qint64 s = qint64(double(total - done) * double(ms) / double(done) / 1000.0); if (s >= 3) d += QStringLiteral(" · ") + left(s); }
    }
    m_detail = d;
    emit changed();
}
QString FileWork::sizes(qint64 done, qint64 total) { return tr("%1 de %2").arg(FileBrowser::sizeText(done, false), FileBrowser::sizeText(total, false)); }
QString FileWork::left(qint64 s) {
    if (s < 55) return tr("quedan unos %1 segundos").arg(std::max<qint64>(5, (s + 4) / 5 * 5));
    if (s < 90) return tr("queda 1 minuto");
    if (s < 3300) return tr("quedan unos %1 minutos").arg((s + 30) / 60);
    return s < 5400 ? tr("queda 1 hora") : tr("quedan unas %1 horas").arg((s + 1800) / 3600);
}
QString FileWork::nameOf(const QString &dir) {
    const QString d = QDir::cleanPath(dir);
    return d == QDir::cleanPath(QDir::homePath()) ? tr("Inicio") : d == "/" ? tr("el disco del sistema") : QFileInfo(d).fileName();
}

void FileWork::Run::tell(bool steady, const QString &say) {
    if (!m_stop) return;
    const qint64 d = m_done, t = m_total;
    QMetaObject::invokeMethod(FileWork::self(), [d, t, steady, say] { FileWork::self()->hear(d, t, steady, say); }, Qt::QueuedConnection);
    m_last.start();
}
void FileWork::Run::at(qint64 done, const QString &say) { m_done = done; if (!m_last.isValid() || m_last.elapsed() > 90 || !say.isEmpty()) tell(false, say); }
void FileWork::Run::steady() { tell(true, {}); }
int FileWork::Run::exec(const QString &prog, const QStringList &args, QString *errors) {
    QProcess p;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment(); env.insert("LC_ALL", "C.UTF-8"); p.setProcessEnvironment(env);
    p.setStandardOutputFile(QProcess::nullDevice()); p.setStandardInputFile(QProcess::nullDevice());
    p.start(prog, args);
    if (!p.waitForStarted(5000)) return -1;
    const qint64 base = m_done;
    // El núcleo lleva la cuenta de lo que lee cada proceso: vale igual para un archivo que para una carpeta entera
    QFile io(QStringLiteral("/proc/%1/io").arg(p.processId()));
    while (p.state() != QProcess::NotRunning) {
        if (p.waitForFinished(80)) break;
        if (stopped()) { p.kill(); p.waitForFinished(5000); m_done = base; return -2; }
        if (io.open(QIODevice::ReadOnly)) { const QByteArray l = io.readLine(); io.close(); if (l.startsWith("rchar: ")) { const qint64 now = base + l.mid(7).trimmed().toLongLong(); at(m_total > 0 ? std::min(now, m_total) : now); } }
    }
    if (errors) *errors = QString::fromUtf8(p.readAllStandardError());
    return p.exitStatus() == QProcess::NormalExit ? p.exitCode() : -1;
}

qint64 FileWork::weigh(const QString &path, const std::function<bool()> &stop, qint64 *biggest, int *items) {
    const QFileInfo fi(path);
    if (fi.isSymLink() || !fi.isDir()) { const qint64 n = fi.isSymLink() ? 0 : fi.size(); if (biggest) *biggest = std::max(*biggest, n); if (items) ++*items; return n; }
    qint64 all = 0;
    QDirIterator it(path, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        if (stop && stop()) return all;
        it.next(); const QFileInfo f = it.fileInfo(); if (items) ++*items;
        if (f.isDir() || f.isSymLink()) continue;
        all += f.size(); if (biggest) *biggest = std::max(*biggest, f.size());
    }
    return all;
}
bool FileWork::drop(const QString &path) { const QFileInfo fi(path); return !fi.exists() && !fi.isSymLink() ? true : fi.isDir() && !fi.isSymLink() ? QDir(path).removeRecursively() : QFile::remove(path); }

// Cambiar de sitio sin copiar y sin pisar nada. (QFile::rename no vale: si es otro disco copia el archivo aquí mismo, y pierde fecha y etiquetas.)
int FileWork::slide(const QString &from, const QString &to) {
    const QByteArray a = QFile::encodeName(from), b = QFile::encodeName(to);
    if (::renameat2(AT_FDCWD, a.constData(), AT_FDCWD, b.constData(), RENAME_NOREPLACE) == 0) return 0;
    if (errno != EINVAL && errno != ENOSYS) return errno;
    struct stat st;                                         // hay formatos (exFAT) que no saben hacerlo de una vez
    if (::lstat(b.constData(), &st) == 0) return EEXIST;
    return ::rename(a.constData(), b.constData()) == 0 ? 0 : errno;
}
static QString why(int e, const QString &dir, const QString &name) {
    const QString d = FileWork::nameOf(dir);
    if (e == ENOSPC || e == EDQUOT) return FileWork::tr("No hay espacio suficiente en «%1»").arg(d);
    if (e == EROFS) return FileWork::tr("«%1» es de solo lectura").arg(d);
    if (e == EACCES || e == EPERM) return FileWork::tr("No tienes permiso para hacerlo con «%1»").arg(name);
    if (e == EFBIG) return FileWork::tr("«%1» es demasiado grande para el formato de «%2»").arg(name, d);
    return {};
}
static int errnoOf(const QString &text) {
    return text.contains("No space left") ? ENOSPC : text.contains("quota exceeded") ? EDQUOT : text.contains("Read-only file system") ? EROFS : text.contains("File too large") ? EFBIG
         : text.contains("Permission denied") || text.contains("not permitted") ? EACCES : EIO;
}
QString FileWork::carry(Hauls &l, Run &run) {
    QString trouble; const auto stop = [&run] { return run.stopped(); };
    run.at(0, tr("Calculando el tamaño…"));
    QList<qint64> size; qint64 all = 0, biggest = 0; QString big;
    for (const Haul &h : std::as_const(l)) { qint64 one = 0; size << (h.ok ? 0 : weigh(h.from, stop, &one)); all += size.last(); if (one > biggest) { biggest = one; big = QFileInfo(h.from).fileName(); } }
    if (l.isEmpty() || stop()) return {};
    // Mejor decir que no cabe antes de empezar que a la mitad
    const QStorageInfo disk(l.first().dir); const QByteArray type = disk.fileSystemType();
    const bool shares = type == "btrfs" || type == "xfs" || type == "bcachefs";              // dentro del mismo disco comparten lo escrito
    const auto first = std::find_if(l.cbegin(), l.cend(), [](const Haul &h) { return !h.ok; });
    if (first == l.cend()) return {};
    if (disk.isValid() && all > disk.bytesAvailable() && !(shares && QStorageInfo(QFileInfo(first->from).absolutePath()).device() == disk.device()))
        return tr("No cabe en «%1»: hacen falta %2 y quedan %3").arg(nameOf(l.first().dir), FileBrowser::sizeText(all, false), FileBrowser::sizeText(disk.bytesAvailable(), false));
    if ((type == "vfat" || type == "msdos") && biggest >= 0xFFFFFFFFLL) return why(EFBIG, l.first().dir, big);
    // Restos de una copia que no pudo ni recoger (un apagón): su programa ya no existe
    for (const QString &n : QDir(l.first().dir).entryList({".bc-copia-*"}, QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot))
        if (const pid_t who = n.section('-', 2, 2).toInt(); who > 0 && who != getpid() && ::kill(who, 0) != 0 && errno == ESRCH) drop(l.first().dir + '/' + n);
    run.of(all);
    static std::atomic<int> count{0};
    qint64 done = 0;
    for (int i = 0; i < l.size(); ++i) {
        Haul &h = l[i];
        if (h.ok) continue;
        if (stop()) break;
        const QString name = QFileInfo(h.from).fileName(), tmp = h.dir + QStringLiteral("/.bc-copia-%1-%2").arg(QCoreApplication::applicationPid()).arg(++count);
        QString err;
        const int code = run.exec(QStringLiteral("cp"), {"-a", "--", h.from, tmp}, &err);
        const int e = code == 0 ? 0 : errnoOf(err);
        // De una carpeta a la que le falta algo que no se deja copiar (un enlace en una memoria USB) se queda lo demás, y se avisa
        const bool most = code > 0 && e != ENOSPC && e != EDQUOT && e != EROFS && h.keep && QFileInfo(tmp).isDir() && !QDir(tmp).isEmpty();
        if (code != 0 && !most) { drop(tmp); if (code == -2) break; trouble = why(e, h.dir, name); if (trouble.isEmpty()) trouble = tr("No se pudo copiar «%1»").arg(name); continue; }
        done += size.at(i); run.at(done);
        const QString to = h.place(); const int r = to.isEmpty() ? EIO : slide(tmp, to);
        if (h.settled) h.settled(to, r == 0);
        if (r != 0) { drop(tmp); trouble = why(r, h.dir, name); if (trouble.isEmpty()) trouble = tr("No se pudo copiar «%1»").arg(name); continue; }
        h.to = to; h.ok = true;
        if (most) trouble = tr("No se ha podido copiar todo lo que hay en «%1»").arg(name);
        if (!h.keep) { run.steady(); if (!drop(h.from)) trouble = tr("«%1» se ha copiado, pero el original no se puede quitar").arg(name); }
    }
    // En un disco externo, «acabado» quiere decir escrito de verdad: se puede desenchufar
    if (disk.isValid() && !disk.isRoot() && (l.first().dir.startsWith("/run/media/") || l.first().dir.startsWith("/media/") || l.first().dir.startsWith("/mnt/"))) {
        if (run.m_stop) { run.m_done = run.m_total; run.tell(true, tr("Terminando de escribir en «%1»…").arg(nameOf(disk.rootPath()))); }
        if (const int fd = ::open(QFile::encodeName(l.first().dir).constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC); fd >= 0) { ::syncfs(fd); ::close(fd); }
    }
    return trouble;
}
static QString moveAtOnce(FileWork::Hauls &l, bool *left, int (*slide)(const QString &, const QString &)) {
    QString trouble;
    for (auto &h : l) {
        if (h.keep) { *left = true; continue; }
        const QString to = h.place(); const int e = to.isEmpty() ? EIO : slide(h.from, to);
        if (h.settled) h.settled(to, e == 0);
        if (e == 0) { h.to = to; h.ok = true; } else if (e == EXDEV) *left = true;
        else { trouble = why(e, h.dir, QFileInfo(h.from).fileName()); h.from.clear(); }       // no se vuelve a intentar copiándolo
    }
    return trouble;
}
void FileWork::haul(Hauls l, const QString &label, std::function<void(const Hauls &, const QString &)> done) {
    bool left = false; const QString now = moveAtOnce(l, &left, &FileWork::slide);
    if (!left) { done(l, now); return; }
    struct Shared { Hauls l; QString why; bool stopped = false; };
    auto s = std::make_shared<Shared>(); s->l = std::move(l); s->why = now;
    add(label, [s](Run &r) {
        Hauls work; QList<int> at; for (int i = 0; i < s->l.size(); ++i) if (!s->l[i].ok && !s->l[i].from.isEmpty()) { work << s->l[i]; at << i; }
        const QString w = carry(work, r); if (!w.isEmpty()) s->why = w;
        for (int i = 0; i < at.size(); ++i) s->l[at[i]] = work[i];
        s->stopped = r.stopped();
    }, [s, done] { done(s->l, s->stopped ? QStringLiteral("-") : s->why); });
}
bool FileWork::haulNow(Haul h) {
    Hauls l{h}; bool left = false; moveAtOnce(l, &left, &FileWork::slide);
    if (left) { Run r; carry(l, r); }
    return l.first().ok;
}
