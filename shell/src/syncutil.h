#pragma once
// Lo que comparten la sincronización de calendarios y la de contactos
#include "agenda.h"
#include "davclient.h"
#include <QDir>
#include <QFileInfo>
#include <QSaveFile>

namespace SyncUtil {
inline int rowOf(const QVariantList &l, const QString &id) { for (int i = 0; i < l.size(); ++i) if (l[i].toMap().value("id").toString() == id) return i; return -1; }
inline bool dropRow(JsonStore *s, const QString &id) { return s->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; l.removeAt(i); return true; }); }
inline void patch(JsonStore *s, const QString &id, const std::function<void(QVariantMap &)> &f) { s->edit([&](QVariantList &l) { const int i = rowOf(l, id); if (i < 0) return false; QVariantMap m = l[i].toMap(); const QVariantMap was = m; f(m); l[i] = m; return m != was; }); }
inline QString same(const QString &u) { QString s = QUrl::fromPercentEncoding(u.toUtf8()); while (s.endsWith('/')) s.chop(1); return s; }
inline QString etagOf(const DavClient::Reply &r) { return QString::fromUtf8(r.headers.value("etag")); }
inline void saveRaw(const QString &f, const QByteArray &b) { QDir().mkpath(QFileInfo(f).absolutePath()); QSaveFile x(f); if (x.open(QIODevice::WriteOnly)) { x.setPermissions(QFile::ReadOwner | QFile::WriteOwner); x.write(b); x.commit(); } }
}
