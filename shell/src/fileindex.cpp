#include "fileindex.h"
#include <QByteArrayMatcher>
#include <algorithm>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/vfs.h>

QByteArray FileIndex::fold(const QString &s) {
    bool ascii = true;
    for (QChar c : s) if (c.unicode() > 127) { ascii = false; break; }
    if (ascii) return s.toLatin1().toLower();
    QString out;
    for (QChar c : s.normalized(QString::NormalizationForm_D)) if (c.category() != QChar::Mark_NonSpacing) out += c.toLower();
    return out.toUtf8();
}

bool FileIndex::list(const QByteArray &path, Dir &d) {
    DIR *h = opendir(path.constData());
    if (!h) return false;
    while (const dirent *e = readdir(h)) {
        if (e->d_name[0] == '.' ) continue;                  // «.», «..» y ocultos
        bool dir = e->d_type == DT_DIR;
        if (e->d_type == DT_UNKNOWN) {                       // sistemas de archivos que no dicen el tipo
            struct stat st;
            dir = lstat((path + '/' + e->d_name).constData(), &st) == 0 && S_ISDIR(st.st_mode);
        }
        const QByteArray n(e->d_name);
        const QByteArray f = fold(QString::fromUtf8(n));
        d.names += dir ? 'd' : 'f'; d.names += n; d.names += '\0';
        d.folded += '\0'; d.folded += f;                     // el nulo va delante: así «empieza por» también se busca de un golpe
    }
    closedir(h);
    return true;
}

// Discos de red o montados por programas (sshfs…): pueden tardar o no contestar
static bool remote(const QByteArray &p) {
    struct statfs s;
    if (statfs(p.constData(), &s) != 0) return true;
    const quint32 t = quint32(s.f_type);
    return t == 0x65735546 || t == 0x6969 || t == 0xFF534D42 || t == 0xFE534D42 || t == 0x517B || t == 0x01021997;
}

bool FileIndex::refresh() {
    QHash<QByteArray, Dir> next;
    next.reserve(m_dirs.size() + 64);
    QList<QPair<QByteArray, int>> todo{{m_root, 0}};
    struct stat rootSt;
    if (stat(m_root.constData(), &rootSt) != 0) return false;
    bool changed = false;
    int files = 0;
    while (!todo.isEmpty() && !m_stop && files < m_maxFiles) {
        const auto [path, depth] = todo.takeLast();
        struct stat st;
        if (lstat(path.constData(), &st) != 0 || !S_ISDIR(st.st_mode)) { if (depth > 0) continue; }
        if (st.st_dev != rootSt.st_dev && remote(path)) continue;
        Dir d;
        const auto old = m_dirs.constFind(path);
        if (old != m_dirs.constEnd() && old->sec == st.st_mtim.tv_sec && old->nsec == st.st_mtim.tv_nsec) d = *old;
        else { d.sec = st.st_mtim.tv_sec; d.nsec = st.st_mtim.tv_nsec; d.depth = depth; list(path, d); changed = true; }
        files += d.names.count('\0');
        if (depth < m_maxDepth)
            for (qsizetype p = 0; p < d.names.size();) {
                const qsizetype e = d.names.indexOf('\0', p);
                if (d.names[p] == 'd') todo.append({path + '/' + d.names.mid(p + 1, e - p - 1), depth + 1});
                p = e + 1;
            }
        next.insert(path, d);
    }
    if (m_stop) return false;
    changed = changed || next.size() != m_dirs.size();
    m_dirs.swap(next);
    m_files = files;
    return changed;
}

QList<FileIndex::Hit> FileIndex::search(const QString &text, int max) const {
    const QByteArray q = fold(text.trimmed());
    if (q.isEmpty()) return {};
    struct Found { int score; const QByteArray *dir; qsizetype at; int len; };
    QList<Found> hits;
    const QByteArrayMatcher m(q);
    for (auto it = m_dirs.cbegin(); it != m_dirs.cend(); ++it) {
        const QByteArray &f = it->folded;
        qsizetype at = 0, entry = 0, name = 0;                // name: posición en «names» de la entrada número «entry»
        for (qsizetype p = m.indexIn(f, 0); p >= 0;) {
            const qsizetype start = f.lastIndexOf('\0', p);
            qsizetype end = f.indexOf('\0', p); if (end < 0) end = f.size();
            const qsizetype skip = f.mid(at, start - at).count('\0');
            for (qsizetype k = 0; k < skip; ++k) name = it->names.indexOf('\0', name) + 1;
            entry += skip; at = start;
            // Primero los que empiezan así; luego, donde empieza una palabra; al final, el resto. Mejor cuanto más arriba y más corto
            const char before = f[p - 1];
            const int rank = end - start - 1 == q.size() ? 0 : before == '\0' ? 1 : !isalnum(uchar(before)) && uchar(before) < 128 ? 2 : 3;
            hits.append({rank * 1000 + it->depth * 60 + int(qMin<qsizetype>(end - start, 59)), &it.key(), name, int(end - start)});
            p = end < f.size() ? m.indexIn(f, end) : -1;
        }
    }
    const auto less = [](const Found &a, const Found &b) { return a.score != b.score ? a.score < b.score : a.dir != b.dir ? *a.dir < *b.dir : a.at < b.at; };
    const qsizetype n = qMin<qsizetype>(max, hits.size());
    std::partial_sort(hits.begin(), hits.begin() + n, hits.end(), less);
    QList<Hit> out;
    for (qsizetype i = 0; i < n; ++i) {
        const Dir &d = m_dirs[*hits[i].dir];
        const qsizetype a = hits[i].at, e = d.names.indexOf('\0', a);
        out.append({QString::fromUtf8(*hits[i].dir + '/' + d.names.mid(a + 1, e - a - 1)), d.names[a] == 'd'});
    }
    return out;
}
