#include "db.h"
#include <QDebug>
#include <QFile>
#include <dlfcn.h>

namespace {
constexpr int kRow = 100, kDone = 101; using Free = void (*)(void *);
struct Api {
    void *h = nullptr; int (*open)(const char *, void **, int, const char *); int (*close)(void *); int (*prepare)(void *, const char *, int, void **, const char **); int (*step)(void *); int (*reset)(void *); int (*fin)(void *); int (*exec)(void *, const char *, void *, void *, char **);
    int (*bn)(void *, int, long long); int (*bt)(void *, int, const char *, int, Free); int (*bb)(void *, int, const void *, int, Free); int (*bz)(void *, int); int (*clear)(void *); int (*bd)(void *, int, double);
    long long (*cn)(void *, int); const unsigned char *(*ct)(void *, int); const void *(*cb)(void *, int); int (*cs)(void *, int); int (*type)(void *, int); long long (*last)(void *); int (*changes)(void *); const char *(*err)(void *); int (*busy)(void *, int);
    Api() {
        for (const char *n : {"libsqlite3.so.0", "libsqlite3.so"}) if ((h = dlopen(n, RTLD_NOW | RTLD_LOCAL))) break; if (!h) return;
        const auto get = [&](auto &f, const char *n) { f = reinterpret_cast<std::remove_reference_t<decltype(f)>>(dlsym(h, n)); if (!f) { qWarning() << "[db] falta" << n; h = nullptr; } };
        get(open, "sqlite3_open_v2"); if (h) get(close, "sqlite3_close_v2"); if (h) get(prepare, "sqlite3_prepare_v2"); if (h) get(step, "sqlite3_step"); if (h) get(reset, "sqlite3_reset"); if (h) get(fin, "sqlite3_finalize"); if (h) get(exec, "sqlite3_exec"); if (h) get(bn, "sqlite3_bind_int64"); if (h) get(bt, "sqlite3_bind_text"); if (h) get(bb, "sqlite3_bind_blob"); if (h) get(bz, "sqlite3_bind_null"); if (h) get(bd, "sqlite3_bind_double"); if (h) get(clear, "sqlite3_clear_bindings");
        if (h) get(cn, "sqlite3_column_int64"); if (h) get(ct, "sqlite3_column_text"); if (h) get(cb, "sqlite3_column_blob"); if (h) get(cs, "sqlite3_column_bytes"); if (h) get(type, "sqlite3_column_type"); if (h) get(last, "sqlite3_last_insert_rowid"); if (h) get(changes, "sqlite3_changes"); if (h) get(err, "sqlite3_errmsg"); if (h) get(busy, "sqlite3_busy_timeout");
    }
};
const Api &api() { static const Api a; return a; }
const Free kCopy = reinterpret_cast<Free>(-1);
}
qint64 Db::Row::n(int i) const { return api().cn(st, i); }
QString Db::Row::s(int i) const { const auto *t = reinterpret_cast<const char *>(api().ct(st, i)); return t ? QString::fromUtf8(t, api().cs(st, i)) : QString(); }
QByteArray Db::Row::b(int i) const { const void *t = api().cb(st, i); return t ? QByteArray(static_cast<const char *>(t), api().cs(st, i)) : QByteArray(); }
bool Db::Row::null(int i) const { return api().type(st, i) == 5; }

Db::Db(const QString &file, bool ro) {
    if (!api().h) return;
    if (api().open(QFile::encodeName(file).constData(), &m_db, ro ? 1 : 2 | 4, nullptr) != 0) { if (m_db) api().close(m_db); m_db = nullptr; return; }
    api().busy(m_db, 8000); script("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA foreign_keys=ON; PRAGMA temp_store=MEMORY; PRAGMA cache_size=-4000;");
}
Db::~Db() { for (void *s : std::as_const(m_ready)) api().fin(s); if (m_db) api().close(m_db); }
bool Db::script(const char *sql) { if (!m_db) return false; char *e = nullptr; const int r = api().exec(m_db, sql, nullptr, nullptr, &e); if (r) qWarning() << "[db]" << error(); return r == 0; }
QString Db::error() const { return m_db ? QString::fromUtf8(api().err(m_db)) : QStringLiteral("sin sqlite"); }
qint64 Db::last() const { return m_db ? api().last(m_db) : 0; }
int Db::changes() const { return m_db ? api().changes(m_db) : 0; }
void *Db::prepare(const QByteArray &sql, const QVariantList &args) {
    if (!m_db) return nullptr;
    void *s = m_ready.take(sql); if (!s && api().prepare(m_db, sql.constData(), int(sql.size()), &s, nullptr) != 0) { qWarning().noquote() << "[db]" << error() << "·" << sql.left(160); return nullptr; }
    for (int i = 0; i < args.size(); ++i) {
        const QVariant &v = args[i]; const int k = i + 1;
        if (!v.isValid() || v.isNull()) { if (v.typeId() == QMetaType::QString) api().bt(s, k, "", 0, kCopy); else if (v.typeId() == QMetaType::QByteArray) api().bb(s, k, "", 0, kCopy); else api().bz(s, k); }
        else if (v.typeId() == QMetaType::QByteArray) { const QByteArray b = v.toByteArray(); api().bb(s, k, b.constData(), int(b.size()), kCopy); }
        else if (v.typeId() == QMetaType::QString) { const QByteArray b = v.toString().toUtf8(); api().bt(s, k, b.constData(), int(b.size()), kCopy); }
        else if (v.typeId() == QMetaType::Double) api().bd(s, k, v.toDouble()); else api().bn(s, k, v.toLongLong());
    }
    return s;
}
bool Db::each(const QByteArray &sql, const QVariantList &args, const std::function<void(const Row &)> &on) {
    void *s = prepare(sql, args); if (!s) return false; Row r; r.st = s; int c;
    while ((c = api().step(s)) == kRow) if (on) on(r);
    if (c != kDone) qWarning().noquote() << "[db]" << error() << "·" << sql.left(160);
    api().reset(s); api().clear(s); if (m_ready.size() > 80 || m_ready.contains(sql)) api().fin(s); else m_ready.insert(sql, s);          // la misma orden, dentro de sí misma, usa otra
    return c == kDone;
}
bool Db::run(const char *sql, const QVariantList &args) { return each(sql, args, {}); }
qint64 Db::number(const char *sql, const QVariantList &args, qint64 none) { qint64 v = none; each(sql, args, [&](const Row &r) { if (!r.null(0)) v = r.n(0); }); return v; }
QString Db::text(const char *sql, const QVariantList &args) { QString v; each(sql, args, [&](const Row &r) { v = r.s(0); }); return v; }
bool Db::whole(const std::function<bool()> &f) {
    if (m_deep) return f();
    if (!run("BEGIN IMMEDIATE")) return false; ++m_deep; const bool ok = f(); --m_deep; return run(ok ? "COMMIT" : "ROLLBACK") && ok;
}
