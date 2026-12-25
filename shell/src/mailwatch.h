#pragma once
// Lo que el panel sabe del correo sin abrir la base: cuántos mensajes hay sin leer (globo del Dock) y los que acaban de
// llegar (avisos). Lo escribe «bc-cuentas correo» en estado.json; de cada mensaje se avisa una sola vez.
#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QObject>
#include <QSaveFile>
#include <QTimer>
#include <QVariantMap>
#include "mailstore.h"

class MailWatch : public QObject {
    Q_OBJECT
    Q_PROPERTY(int unread READ unread NOTIFY unreadChanged)
public:
    using QObject::QObject;
    int unread() const { return m_unread; }
    Q_INVOKABLE void start() {
        if (m_watch) return; m_watch = new QFileSystemWatcher(this); m_soon.setSingleShot(true); m_soon.setInterval(120); connect(&m_soon, &QTimer::timeout, this, [this] { read(); });
        connect(m_watch, &QFileSystemWatcher::fileChanged, &m_soon, qOverload<>(&QTimer::start)); connect(m_watch, &QFileSystemWatcher::directoryChanged, &m_soon, qOverload<>(&QTimer::start));
        QFile f(seenFile()); if (f.open(QIODevice::ReadOnly)) m_last = f.readAll().trimmed().toLongLong(); else m_last = -1;       // la primera vez no se avisa de lo que ya había
        read();
    }
signals:
    void unreadChanged();
    void arrived(const QVariantMap &message, int more);       // more: cuántos más han llegado con él
private:
    static QString seenFile() { return MailStore::dir() + "/avisado"; }
    void read() {
        const QString dir = MailStore::dir(), file = dir + "/estado.json"; const QString up = QFileInfo(dir).absolutePath();
        for (const QString &p : {QFile::exists(dir) ? dir : up, file}) if (QFile::exists(p) && !m_watch->files().contains(p) && !m_watch->directories().contains(p)) m_watch->addPath(p);
        if (QFile::exists(dir) && m_watch->directories().contains(up)) m_watch->removePath(up);
        QFile f(file); if (!f.open(QIODevice::ReadOnly)) { if (m_unread) { m_unread = 0; emit unreadChanged(); } return; }
        const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); if (o.isEmpty()) return;
        if (const int n = o.value("unread").toInt(); n != m_unread) { m_unread = n; emit unreadChanged(); }
        QVariantList fresh; qint64 top = m_last; for (const QVariant &v : o.value("new").toArray().toVariantList()) if (const qint64 id = v.toMap().value("id").toLongLong(); id > m_last) { fresh << v; top = qMax(top, id); }
        const bool quiet = m_last < 0; if (quiet) top = qMax<qint64>(top, 0); if (top == m_last) return; m_last = top;
        QSaveFile s(seenFile()); if (s.open(QIODevice::WriteOnly)) { s.write(QByteArray::number(m_last)); s.commit(); }
        if (quiet || fresh.isEmpty()) return;
        if (fresh.size() > 3) emit arrived(fresh.last().toMap(), int(fresh.size()) - 1); else for (const QVariant &v : std::as_const(fresh)) emit arrived(v.toMap(), 0);
    }
    QFileSystemWatcher *m_watch = nullptr; QTimer m_soon; int m_unread = 0; qint64 m_last = -1;
};
