#include "mpris.h"
#include "audiotags.h"
#include "desktopdata.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QStandardPaths>
#include <QUrl>

static const QString kPath = QStringLiteral("/org/mpris/MediaPlayer2");

void MprisPlayer::attach(MusicPlayer *p) {
    auto *once = new QObject(p);
    QObject::connect(p, &MusicPlayer::stateChanged, once, [p, once] {
        if (!p->playing()) return;
        once->deleteLater();
        QObject::disconnect(p, nullptr, once, nullptr);
        QDBusConnection bus = QDBusConnection::sessionBus();
        auto *host = new QObject(p);
        new MprisRoot(host);
        new MprisPlayer(p, host);
        const QString name = QStringLiteral("org.mpris.MediaPlayer2.bcmusica");
        if (!bus.registerObject(kPath, host) || !(bus.registerService(name) || bus.registerService(name + ".instance" + QString::number(QCoreApplication::applicationPid())))) host->deleteLater();
    });
}
MprisPlayer::MprisPlayer(MusicPlayer *p, QObject *host) : QDBusAbstractAdaptor(host), m(p) {
    connect(p, &MusicPlayer::stateChanged, this, &MprisPlayer::publish);
    connect(p, &MusicPlayer::progressChanged, this, [this] { if (m->duration() > 0 && !m_meta.contains("mpris:length")) publish(); });
    publish();
}
QString MprisPlayer::status() const { return m->current() < 0 ? "Stopped" : m->playing() ? "Playing" : "Paused"; }
qlonglong MprisPlayer::position() const { return qlonglong(m->position() * 1e6); }
bool MprisPlayer::canNext() const { return !m->queue().isEmpty(); }
QVariantMap MprisPlayer::metadata() const { return m_meta; }

// La carátula va como archivo: la que acompaña al disco o, si está dentro de la canción, una copia temporal
QString MprisPlayer::art(const QString &path) {
    const QDir dir = QFileInfo(path).dir();
    for (const QString &n : dir.entryList({"cover.*", "folder.*", "front.*", "album.*", "portada.*", "caratula.*"}, QDir::Files))
        if (QStringList{"jpg", "jpeg", "png", "webp"}.contains(QFileInfo(n).suffix().toLower()) && AudioTags::cover(path).isEmpty()) return QUrl::fromLocalFile(dir.filePath(n)).toString(QUrl::FullyEncoded);
    const QByteArray d = AudioTags::cover(path);
    if (!m_art.isEmpty()) QFile::remove(m_art);
    m_art.clear();
    if (d.isEmpty()) return {};
    const QString base = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    if (base.isEmpty()) return {};
    m_art = base + "/bc-caratula-" + QString::fromLatin1(QCryptographicHash::hash(d, QCryptographicHash::Sha1).toHex().left(12)) + ".jpg";
    QFile f(m_art);
    if (!f.open(QIODevice::WriteOnly) || f.write(d) != d.size()) { m_art.clear(); return {}; }
    return QUrl::fromLocalFile(m_art).toString(QUrl::FullyEncoded);
}
void MprisPlayer::publish() {
    const QVariantMap s = m->songs().value(m->current()).toMap();
    const QString path = s.value("path").toString();
    if (path != m_track) {
        m_track = path;
        m_meta = {{"mpris:trackid", QVariant::fromValue(QDBusObjectPath(QString("/org/bcos/musica/%1").arg(qMax(0, m->current()))))},
                  {"xesam:title", s.value("title")}, {"xesam:artist", QStringList{s.value("artist").toString()}}, {"xesam:album", s.value("album")},
                  {"xesam:url", QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded)}};
        if (const QString a = art(path); !a.isEmpty()) m_meta["mpris:artUrl"] = a;
    }
    if (m->duration() > 0) m_meta["mpris:length"] = qlonglong(m->duration() * 1e6); else m_meta.remove("mpris:length");
    const QVariantMap now{{"PlaybackStatus", status()}, {"Metadata", m_meta}, {"CanGoNext", canNext()}};
    if (now == m_last) return;
    m_last = now;
    QDBusMessage sig = QDBusMessage::createSignal(kPath, "org.freedesktop.DBus.Properties", "PropertiesChanged");
    sig << QStringLiteral("org.mpris.MediaPlayer2.Player") << now << QStringList();
    QDBusConnection::sessionBus().send(sig);
}
void MprisPlayer::Next() { m->next(); }
void MprisPlayer::Previous() { m->previous(); }
void MprisPlayer::Play() { if (!m->playing()) m->toggle(); }
void MprisPlayer::Pause() { if (m->playing()) m->toggle(); }
void MprisPlayer::PlayPause() { m->toggle(); }
void MprisPlayer::Stop() { Pause(); }
void MprisPlayer::Seek(qlonglong o) { SetPosition(QDBusObjectPath(), position() + o); }
void MprisPlayer::SetPosition(const QDBusObjectPath &, qlonglong p) { m->seek(p / 1e6); emit Seeked(p); }
