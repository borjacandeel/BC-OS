#include "firefoxdata.h"
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QStandardPaths>
#include <QUrl>
#include <algorithm>
#include <dlfcn.h>

QStringList FirefoxData::profiles(const QString &file) {
    QList<QPair<QDateTime, QString>> l;
    for (const char *base : {"/.mozilla/firefox", "/.config/mozilla/firefox", "/.var/app/org.mozilla.firefox/.mozilla/firefox"})
        for (const QFileInfo &d : QDir(QDir::homePath() + base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot))
            if (const QFileInfo f(d.filePath() + "/" + file); f.exists() && f.size() > 0) l.append({f.lastModified(), d.filePath()});
    std::sort(l.begin(), l.end(), [](const auto &a, const auto &b) { return a.first > b.first; });
    QStringList r; for (const auto &p : l) r << p.second;
    return r;
}

namespace {
struct Lib {
    void *h = nullptr;
    explicit Lib(std::initializer_list<const char *> names) { for (const char *n : names) if ((h = dlopen(n, RTLD_NOW | RTLD_LOCAL))) break; }
    ~Lib() { if (h) dlclose(h); }
    template <class F> F fn(const char *name) const { return h ? reinterpret_cast<F>(dlsym(h, name)) : nullptr; }
};
struct SecItem { int type; unsigned char *data; unsigned int len; };
}

QList<FirefoxData::Login> FirefoxData::logins(const QString &profile, const QString &master, QString *error) {
    const auto fail = [error](const char *e) { if (error) *error = QString::fromLatin1(e); return QList<Login>(); };
    QFile f(profile + "/logins.json"); if (!f.open(QIODevice::ReadOnly)) return fail("ilegible");
    const QJsonArray all = QJsonDocument::fromJson(f.readAll()).object().value("logins").toArray(); if (all.isEmpty()) return {};
    const Lib nss({"libnss3.so", "/usr/lib/firefox/libnss3.so"});
    const auto init = nss.fn<int (*)(const char *)>("NSS_Init"); const auto down = nss.fn<int (*)()>("NSS_Shutdown");
    const auto slotOf = nss.fn<void *(*)()>("PK11_GetInternalKeySlot"); const auto slotFree = nss.fn<void (*)(void *)>("PK11_FreeSlot");
    const auto check = nss.fn<int (*)(void *, const char *)>("PK11_CheckUserPassword"); const auto decrypt = nss.fn<int (*)(SecItem *, SecItem *, void *)>("PK11SDR_Decrypt");
    const auto wipe = nss.fn<void (*)(SecItem *, int)>("SECITEM_ZfreeItem");
    if (!init || !down || !slotOf || !slotFree || !check || !decrypt || !wipe) return fail("sin-nss");
    if (init(QFile::encodeName("sql:" + profile).constData()) != 0) return fail("ilegible");
    QList<Login> out; void *slot = slotOf(); const bool open = slot && check(slot, master.toUtf8().constData()) == 0;
    const auto plain = [&](const QJsonValue &v) {
        QByteArray d = QByteArray::fromBase64(v.toString().toLatin1()); SecItem in{0, reinterpret_cast<unsigned char *>(d.data()), unsigned(d.size())}, res{0, nullptr, 0}; QString t;
        if (!d.isEmpty() && decrypt(&in, &res, nullptr) == 0) { t = QString::fromUtf8(reinterpret_cast<const char *>(res.data), int(res.len)); wipe(&res, 0); }
        return t;
    };
    if (open) for (const QJsonValue &v : all) {
        const QJsonObject o = v.toObject(); const QString url = o.value("hostname").toString();
        if (url.isEmpty() || url.startsWith(QLatin1String("chrome://"))) continue;      // las internas de Firefox (su cuenta de sincronización)
        Login l{url, plain(o.value("encryptedUsername")), plain(o.value("encryptedPassword")), qint64(o.value("timeCreated").toDouble()), qint64(o.value("timePasswordChanged").toDouble())};
        if (!l.password.isEmpty()) out << l;
    }
    if (slot) slotFree(slot);
    down();
    if (!open) return fail("maestra");
    if (out.isEmpty()) return fail("ilegible");
    return out;
}

QHash<QString, QByteArray> FirefoxData::icons(const QStringList &hosts) {
    QHash<QString, QByteArray> r; const QStringList dirs = profiles("favicons.sqlite"); if (hosts.isEmpty() || dirs.isEmpty()) return r;
    const Lib sql({"libsqlite3.so.0", "libsqlite3.so"});
    const auto openDb = sql.fn<int (*)(const char *, void **, int, const char *)>("sqlite3_open_v2"); const auto closeDb = sql.fn<int (*)(void *)>("sqlite3_close_v2");
    const auto prepare = sql.fn<int (*)(void *, const char *, int, void **, const char **)>("sqlite3_prepare_v2"); const auto bind = sql.fn<int (*)(void *, int, const char *, int, void (*)(void *))>("sqlite3_bind_text");
    const auto step = sql.fn<int (*)(void *)>("sqlite3_step"); const auto reset = sql.fn<int (*)(void *)>("sqlite3_reset"); const auto fin = sql.fn<int (*)(void *)>("sqlite3_finalize");
    const auto blob = sql.fn<const void *(*)(void *, int)>("sqlite3_column_blob"); const auto bytes = sql.fn<int (*)(void *, int)>("sqlite3_column_bytes");
    if (!openDb || !closeDb || !prepare || !bind || !step || !reset || !fin || !blob || !bytes) return r;
    // «immutable»: Firefox puede tenerla abierta; se lee lo último que haya consolidado, sin tocar nada
    void *db = nullptr; const QByteArray uri = "file:" + QUrl::toPercentEncoding(dirs.first() + "/favicons.sqlite", "/") + "?immutable=1";
    if (openDb(uri.constData(), &db, 0x1 | 0x40, nullptr) == 0) {
        void *q = nullptr;
        if (prepare(db, "SELECT data FROM moz_icons WHERE length(data) > 0 AND (icon_url LIKE ?1 OR id IN (SELECT icon_id FROM moz_icons_to_pages WHERE page_id IN "
                        "(SELECT id FROM moz_pages_w_icons WHERE page_url LIKE ?1 OR page_url LIKE ?2 LIMIT 40))) ORDER BY min(width, 256) DESC LIMIT 1", -1, &q, nullptr) == 0)
            for (const QString &h : hosts) {
                QByteArray esc = h.toUtf8(); esc.replace('%', "");
                const QByteArray a = "https://" + esc + "/%", b = "https://www." + esc + "/%";
                bind(q, 1, a.constData(), int(a.size()), reinterpret_cast<void (*)(void *)>(-1)); bind(q, 2, b.constData(), int(b.size()), reinterpret_cast<void (*)(void *)>(-1));
                if (step(q) == 100) r.insert(h, QByteArray(static_cast<const char *>(blob(q, 0)), bytes(q, 0)));
                reset(q);
            }
        if (q) fin(q);
    }
    if (db) closeDb(db);
    return r;
}
