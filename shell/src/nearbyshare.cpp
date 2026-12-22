#include "nearbyshare.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QNetworkAccessManager>
#include <QNetworkInterface>
#include <QNetworkProxy>
#include <QNetworkReply>
#include <QProcess>
#include <QSaveFile>
#include <QSslCertificate>
#include <QSslKey>
#include <QSslSocket>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QSysInfo>
#include <QUdpSocket>
#include <QUrlQuery>
#include <QUuid>
#include <memory>

static const QHostAddress kGroup(QStringLiteral("224.0.0.167"));
static constexpr int kMaxHeader = 32 * 1024, kMaxJson = 4 * 1024 * 1024, kMaxFiles = 5000;
static QString uid() { return QUuid::createUuid().toString(QUuid::WithoutBraces); }
static QHostAddress plain(const QHostAddress &a) { bool ok; const quint32 v4 = a.toIPv4Address(&ok); return ok ? QHostAddress(v4) : a; }
static bool isLaptop() { return !QDir("/sys/class/power_supply").entryList({"BAT*"}, QDir::Dirs | QDir::System).isEmpty(); }

// ————— Servidor HTTP mínimo: una petición por conexión, cuerpo a memoria (JSON) o directo a disco (archivos) —————
class NearbyServer : public QTcpServer {
public:
    explicit NearbyServer(NearbyShare *n) : QTcpServer(n), m_n(n) { setMaxPendingConnections(32); }
    int open = 0;
protected:
    void incomingConnection(qintptr fd) override;
private:
    NearbyShare *m_n;
};

class NearbyHttp : public QObject {
public:
    NearbyHttp(NearbyShare *n, NearbyServer *srv, qintptr fd, const QSslConfiguration &ssl) : QObject(srv), m_n(n), m_srv(srv), m_s(new QSslSocket(this)) {
        ++srv->open;
        connect(m_s, &QSslSocket::disconnected, this, [this] { deleteLater(); });
        connect(m_s, &QSslSocket::readyRead, this, [this] { feed(); });
        connect(&m_t, &QTimer::timeout, this, [this] { m_s->abort(); deleteLater(); });
        m_t.setSingleShot(true); m_t.start(20000);
        if (!m_s->setSocketDescriptor(fd)) { deleteLater(); return; }
        m_ip = plain(m_s->peerAddress());
        m_s->setSslConfiguration(ssl); m_s->startServerEncryption();
    }
    ~NearbyHttp() override { --m_srv->open; if (m_out && m_inFile) drop(); }
private:
    void drop() { if (!m_out) return; m_out->cancelWriting(); m_out.reset(); if (m_n) m_n->fileDone(m_n->m_files.contains(m_fid) ? &m_n->m_files[m_fid] : nullptr, {}, false); m_inFile = false; }
    void reply(int code, const QJsonObject &o = {}) {
        if (m_replied) return;
        m_replied = true;
        const QByteArray b = code == 204 || o.isEmpty() ? QByteArray() : QJsonDocument(o).toJson(QJsonDocument::Compact);
        static const QHash<int, const char *> why{{200, "OK"}, {204, "No Content"}, {400, "Bad Request"}, {403, "Forbidden"}, {404, "Not Found"}, {409, "Conflict"}, {413, "Payload Too Large"}, {429, "Too Many Requests"}, {500, "Internal Server Error"}};
        m_s->write("HTTP/1.1 " + QByteArray::number(code) + " " + why.value(code, "Error") + "\r\nContent-Type: application/json\r\nContent-Length: " + QByteArray::number(b.size()) + "\r\nConnection: close\r\n\r\n" + b);
        m_s->disconnectFromHost(); m_t.start(10000);
    }
    void feed() {
        if (m_replied) { m_s->readAll(); return; }
        m_t.start(m_wait ? 130000 : 30000);
        if (m_wait) { m_s->readAll(); return; }
        if (!m_body) {
            m_buf += m_s->readAll();
            const int e = int(m_buf.indexOf("\r\n\r\n"));
            if (e < 0) { if (m_buf.size() > kMaxHeader) reply(413); return; }
            const QList<QByteArray> h = m_buf.left(e).split('\n'); m_buf.remove(0, e + 4);
            const QList<QByteArray> r = h.value(0).trimmed().split(' ');
            m_method = r.value(0); m_url = QUrl(QString::fromLatin1(r.value(1)));
            for (int i = 1; i < h.size(); ++i) { const int c = int(h[i].indexOf(':')); if (c > 0) m_head[h[i].left(c).trimmed().toLower()] = h[i].mid(c + 1).trimmed(); }
            m_chunked = m_head.value("transfer-encoding").toLower().contains("chunked");
            m_left = m_chunked ? -1 : m_head.value("content-length", "0").toLongLong();
            m_body = true;
            if (!begin()) return;
            if (m_head.value("expect").toLower() == "100-continue") m_s->write("HTTP/1.1 100 Continue\r\n\r\n");
        } else m_buf += m_s->readAll();
        if (!m_chunked) { const QByteArray d = m_left >= m_buf.size() ? m_buf : m_buf.left(m_left); m_buf.clear(); m_left -= d.size(); if (!data(d)) return; if (m_left <= 0) end(); return; }
        for (;;) {      // cuerpo por trozos
            if (m_chunk == 0) { const int e = int(m_buf.indexOf("\r\n")); if (e < 0) { if (m_buf.size() > 64) reply(400); return; }
                if (e == 0 && m_mid) { m_buf.remove(0, 2); m_mid = false; continue; }
                bool ok; m_chunk = m_buf.left(e).split(';').value(0).trimmed().toLongLong(&ok, 16); if (!ok || m_chunk < 0) { reply(400); return; }
                m_buf.remove(0, e + 2); if (m_chunk == 0) { end(); return; } }
            if (m_buf.isEmpty()) return;
            const QByteArray d = m_buf.left(m_chunk); m_buf.remove(0, d.size()); m_chunk -= d.size(); m_mid = true;
            if (!data(d)) return;
        }
    }
    // Antes del cuerpo: ¿adónde va?
    bool begin() {
        const QString p = m_url.path();
        if (p == "/api/localsend/v2/upload" && m_method == "POST") {
            const QUrlQuery q(m_url); m_fid = q.queryItemValue("fileId", QUrl::FullyDecoded);
            NearbyShare::InFile *f = m_n->fileFor(q.queryItemValue("sessionId", QUrl::FullyDecoded), m_fid, q.queryItemValue("token", QUrl::FullyDecoded), m_ip);
            if (!f) { reply(403); return false; }
            const QString to = NearbyShare::freePath(m_n->m_save + "/" + f->name);
            QDir().mkpath(QFileInfo(to).absolutePath());
            m_out = std::make_unique<QSaveFile>(to); m_to = to;
            if (!m_out->open(QIODevice::WriteOnly)) { m_out.reset(); m_n->fileDone(f, {}, false); reply(500); return false; }
            m_inFile = true; f->got = 0; return true;
        }
        if (!m_chunked && m_left > kMaxJson) { reply(413); return false; }
        return true;
    }
    bool data(const QByteArray &d) {
        if (!m_inFile) { m_json += d; if (m_json.size() > kMaxJson) { reply(413); return false; } return true; }
        if (!m_n->m_files.contains(m_fid)) { drop(); reply(403); return false; }          // cancelado a medias
        NearbyShare::InFile &f = m_n->m_files[m_fid];
        f.got += d.size();
        if (const bool extra = f.got > f.size; extra || m_out->write(d) != d.size()) { drop(); reply(extra ? 400 : 500); return false; }   // más de lo anunciado o disco lleno
        m_n->setIn("recibiendo"); return true;
    }
    void end() {
        const QString p = m_url.path();
        if (m_inFile) {
            NearbyShare::InFile *f = m_n->m_files.contains(m_fid) ? &m_n->m_files[m_fid] : nullptr;
            const bool ok = f && f->got == f->size && m_out->commit();
            if (!ok) { drop(); reply(500); return; }
            m_out.reset(); m_inFile = false; m_n->fileDone(f, m_to, true); reply(200); return;
        }
        const QJsonObject o = QJsonDocument::fromJson(m_json).object();
        if (p == "/api/localsend/v2/info" || p == "/api/localsend/v1/info") { reply(200, m_n->info(false, false)); return; }
        if (p == "/api/localsend/v2/register" && m_method == "POST") { m_n->addDevice(o, m_ip); reply(200, m_n->info(false, false)); return; }
        if (p == "/api/localsend/v2/prepare-upload" && m_method == "POST") {
            m_wait = true; QPointer<NearbyHttp> self(this);                  // la respuesta llega cuando el usuario decide
            m_t.start(130000);
            m_n->offerFrom(o, m_ip, [self](int c, const QJsonObject &r) { if (self) { self->m_wait = false; self->reply(c, r); } });
            return;
        }
        if (p == "/api/localsend/v2/cancel" && m_method == "POST") {
            if (m_ip == m_n->m_peer) { if (!m_n->m_offer.isEmpty()) m_n->answer(false); else if (QUrlQuery(m_url).queryItemValue("sessionId") == m_n->m_session) m_n->cancelReceive(); }
            reply(200); return;
        }
        reply(404);
    }
    QPointer<NearbyShare> m_n; NearbyServer *m_srv; QSslSocket *m_s; QTimer m_t; QHostAddress m_ip;
    QByteArray m_buf, m_json, m_method; QUrl m_url; QHash<QByteArray, QByteArray> m_head;
    qint64 m_left = 0, m_chunk = 0; bool m_body = false, m_chunked = false, m_mid = false, m_replied = false, m_wait = false, m_inFile = false;
    QString m_fid, m_to; std::unique_ptr<QSaveFile> m_out;
};
void NearbyServer::incomingConnection(qintptr fd) {
    if (open >= 32) { QTcpSocket s; s.setSocketDescriptor(fd); s.abort(); return; }
    new NearbyHttp(m_n, this, fd, m_n->m_ssl);
}

// ————— Servicio —————
NearbyShare::NearbyShare(QObject *parent, const QString &confDir, const QString &saveDir, quint16 port) : QObject(parent), m_conf(confDir), m_save(saveDir), m_port(port ? port : Port) {
    if (m_conf.isEmpty()) m_conf = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/envio";
    if (m_save.isEmpty()) m_save = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    m_alias = QSysInfo::machineHostName();
    m_beat.setInterval(4000);
    connect(&m_beat, &QTimer::timeout, this, [this] {
        announce(true); const qint64 now = QDateTime::currentMSecsSinceEpoch(); bool gone = false;
        for (auto it = m_dev.begin(); it != m_dev.end();) if (now - it->seen > 15000 && it->id != m_to.id) { it = m_dev.erase(it); gone = true; } else ++it;
        if (gone) emit devicesChanged(); });
    m_offerT.setSingleShot(true); m_offerT.setInterval(120000); connect(&m_offerT, &QTimer::timeout, this, [this] { answer(false); });
    m_inT.setSingleShot(true); m_inT.setInterval(60000); connect(&m_inT, &QTimer::timeout, this, [this] { if (m_in.value("state") == "recibiendo") { m_files.clear(); m_session.clear(); setIn("error"); } });
}
NearbyShare::~NearbyShare() { if (m_reply) { auto r = m_reply; m_reply = nullptr; r(403, {}); } }
quint16 NearbyShare::port() const { return m_tcp && m_tcp->isListening() ? m_tcp->serverPort() : m_port; }

bool NearbyShare::ensureCert() {
    if (!m_print.isEmpty()) return true;
    const QString key = m_conf + "/clave.pem", crt = m_conf + "/certificado.pem";
    QDir().mkpath(m_conf); QFile::setPermissions(m_conf, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    auto load = [&] {
        QFile k(key), c(crt); if (!k.open(QIODevice::ReadOnly) || !c.open(QIODevice::ReadOnly)) return false;
        const QSslKey sk(&k, QSsl::Rsa); const QSslCertificate sc(&c);
        if (sk.isNull() || sc.isNull() || sc.expiryDate() < QDateTime::currentDateTime().addDays(7)) return false;
        m_ssl = QSslConfiguration::defaultConfiguration(); m_ssl.setPrivateKey(sk); m_ssl.setLocalCertificate(sc); m_ssl.setPeerVerifyMode(QSslSocket::VerifyNone); m_ssl.setProtocol(QSsl::TlsV1_2OrLater);
        m_print = QString::fromLatin1(sc.digest(QCryptographicHash::Sha256).toHex()); return true;
    };
    if (load()) return true;
    QProcess p;      // certificado propio de 10 años; el nombre no dice nada del usuario
    p.start("openssl", {"req", "-x509", "-newkey", "rsa:2048", "-sha256", "-nodes", "-days", "3650", "-subj", "/CN=BC OS", "-keyout", key, "-out", crt});
    if (!p.waitForFinished(15000) || p.exitCode() != 0) { qWarning() << "[envío] no se pudo crear el certificado"; return false; }
    QFile::setPermissions(key, QFile::ReadOwner | QFile::WriteOwner);
    return load();
}

QJsonObject NearbyShare::info(bool ask, bool udp) const {
    QJsonObject o{{"alias", m_alias}, {"version", "2.0"}, {"deviceModel", "BC OS"}, {"deviceType", isLaptop() ? "laptop" : "desktop"}, {"fingerprint", m_print}, {"port", port()}, {"protocol", "https"}, {"download", false}};
    if (udp) o["announce"] = ask;
    return o;
}
void NearbyShare::setReceiving(bool on, const QString &alias) {
    const QString a = alias.trimmed().left(60);
    const bool same = on == m_receiving && (a.isEmpty() || a == m_alias);
    m_receiving = on; if (!a.isEmpty()) m_alias = a;
    if (same) return;
    refresh(); if (on) announce(true);
    emit devicesChanged();
}
void NearbyShare::startSearch() { m_searching = true; refresh(); announce(true); QTimer::singleShot(900, this, [this] { if (m_searching) announce(true); }); m_beat.start(); emit devicesChanged(); }
void NearbyShare::stopSearch() { m_searching = false; m_beat.stop(); if (m_queue.isEmpty()) { m_dev.clear(); m_to = {}; } refresh(); emit devicesChanged(); }

void NearbyShare::refresh() {
    const bool want = m_receiving || m_searching || !m_session.isEmpty();
    if (!want) { delete m_tcp; m_tcp = nullptr; delete m_udp; m_udp = nullptr; return; }
    if (m_tcp || !ensureCert()) return;
    listenTcp();
    m_udp = new QUdpSocket(this);
    if (!m_udp->bind(QHostAddress::AnyIPv4, m_port, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint)) qWarning() << "[envío] puerto UDP ocupado:" << m_udp->errorString();
    for (const QNetworkInterface &i : QNetworkInterface::allInterfaces())
        if (i.flags().testFlag(QNetworkInterface::IsUp) && i.flags().testFlag(QNetworkInterface::CanMulticast)) m_udp->joinMulticastGroup(kGroup, i);
    connect(m_udp, &QUdpSocket::readyRead, this, &NearbyShare::onDatagram);
}
void NearbyShare::listenTcp() {
    m_tcp = new NearbyServer(this);
    for (quint16 p = m_port; p < m_port + 4; ++p) if (m_tcp->listen(QHostAddress::Any, p)) return;      // otra app (LocalSend) puede tener el primero
    qWarning() << "[envío] no se pudo abrir el puerto:" << m_tcp->errorString();
}
void NearbyShare::announce(bool ask) {
    if (!m_udp) return;
    const QByteArray d = QJsonDocument(info(ask, true)).toJson(QJsonDocument::Compact);
    for (const QNetworkInterface &i : QNetworkInterface::allInterfaces()) {
        const auto f = i.flags();
        if (!f.testFlag(QNetworkInterface::IsUp) || !f.testFlag(QNetworkInterface::CanMulticast) || f.testFlag(QNetworkInterface::IsLoopBack)) continue;
        m_udp->setMulticastInterface(i); m_udp->writeDatagram(d, kGroup, m_port);
    }
}
void NearbyShare::onDatagram() {
    while (m_udp && m_udp->hasPendingDatagrams()) {
        QByteArray b(int(qMin<qint64>(m_udp->pendingDatagramSize(), 8192)), 0); QHostAddress ip;
        m_udp->readDatagram(b.data(), b.size(), &ip);
        const QJsonObject o = QJsonDocument::fromJson(b).object();
        if (o.isEmpty() || o["fingerprint"].toString() == m_print) continue;
        addDevice(o, plain(ip));
        if (o["announce"].toBool() && m_receiving) {                      // nos buscan: se contesta por HTTP y, si no llega, por la red
            const Device d{o["fingerprint"].toString(), {}, {}, o["protocol"].toString("https"), plain(ip), quint16(o["port"].toInt(Port)), 0};
            QNetworkReply *r = post(d, "register", QJsonDocument(info(false, false)).toJson(QJsonDocument::Compact));
            connect(r, &QNetworkReply::finished, this, [this, r] { if (r->error() != QNetworkReply::NoError) announce(false); r->deleteLater(); });
        }
    }
}
void NearbyShare::addDevice(const QJsonObject &o, const QHostAddress &ip) {
    const QString id = o["fingerprint"].toString().left(128), name = o["alias"].toString().simplified().left(60);
    const int port = o["port"].toInt(Port);
    if (!m_searching || id.isEmpty() || name.isEmpty() || id == m_print || port < 1 || port > 65535 || (m_dev.size() >= 40 && !m_dev.contains(id))) return;
    const bool isNew = !m_dev.contains(id) || m_dev[id].name != name;
    m_dev[id] = {id, name, o["deviceType"].toString("desktop"), o["protocol"].toString() == "http" ? "http" : "https", ip, quint16(port), QDateTime::currentMSecsSinceEpoch()};
    if (isNew) emit devicesChanged();
}
QVariantList NearbyShare::devices() const {
    QList<Device> l = m_dev.values(); std::sort(l.begin(), l.end(), [](const Device &a, const Device &b) { return a.name.localeAwareCompare(b.name) < 0; });
    QVariantList o; for (const Device &d : l) o << QVariantMap{{"id", d.id}, {"name", d.name}, {"type", d.type}, {"ip", d.ip.toString()}};
    return o;
}

// ————— Recibir —————
QString NearbyShare::safeName(const QString &name) {
    QStringList out;
    for (QString c : QString(name).replace('\\', '/').split('/', Qt::SkipEmptyParts)) {
        QString s; for (QChar ch : c) if (ch.isPrint() && ch != '/' && ch != ':') s += ch;
        s = s.trimmed(); while (s.startsWith('.')) s.remove(0, 1);          // nada de «..», «.bashrc» ni ocultos
        while (s.toUtf8().size() > 200) { const int d = int(s.lastIndexOf('.')); if (d > 0 && s.size() - d < 12) s.remove(d - 1, 1); else s.chop(1); }
        if (!s.isEmpty()) out << s;
    }
    if (out.size() > 8) out = out.mid(out.size() - 8);
    return out.isEmpty() ? QStringLiteral("archivo") : out.join('/');
}
QString NearbyShare::freePath(const QString &path) {
    if (!QFileInfo::exists(path)) return path;
    const QFileInfo f(path); const QString suf = f.suffix().isEmpty() ? QString() : "." + f.suffix();
    for (int i = 2; i < 10000; ++i) { const QString p = f.absolutePath() + "/" + f.completeBaseName() + " " + QString::number(i) + suf; if (!QFileInfo::exists(p)) return p; }
    return f.absolutePath() + "/" + uid() + suf;
}
void NearbyShare::offerFrom(const QJsonObject &body, const QHostAddress &ip, std::function<void(int, QJsonObject)> reply) {
    if (!m_receiving) { reply(403, {}); return; }
    if (m_reply || !m_session.isEmpty()) { reply(409, {{"message", "Blocked by another session"}}); return; }
    const QJsonObject from = body["info"].toObject(), files = body["files"].toObject();
    if (files.isEmpty() || files.size() > kMaxFiles) { reply(400, {}); return; }
    m_files.clear(); m_inSize = 0; m_saved.clear(); QStringList names; bool allImages = true;
    for (auto it = files.begin(); it != files.end(); ++it) {
        const QJsonObject f = it.value().toObject(); const qint64 size = qint64(f["size"].toDouble(-1));
        if (size < 0) { m_files.clear(); reply(400, {}); return; }
        InFile i; i.id = it.key(); i.token = uid(); i.name = safeName(f["fileName"].toString()); i.size = size;
        m_files[i.id] = i; m_inSize += size; names << i.name; if (!f["fileType"].toString().startsWith("image")) allImages = false;
    }
    if (m_inSize > QStorageInfo(m_save).bytesAvailable() - 64 * 1024 * 1024) { m_files.clear(); reply(500, {{"message", "No space left"}}); return; }
    m_peer = ip; m_reply = reply;
    m_offer = {{"name", from["alias"].toString().simplified().left(60)}, {"type", from["deviceType"].toString("desktop")}, {"count", names.size()}, {"size", m_inSize}, {"files", names.mid(0, 5)}, {"images", allImages}};
    m_offerT.start(); emit offerChanged();
}
void NearbyShare::answer(bool accept) {
    if (!m_reply) return;
    const auto reply = m_reply; m_reply = nullptr; m_offerT.stop();
    if (accept) {
        m_session = uid(); QJsonObject t; for (const InFile &f : std::as_const(m_files)) t[f.id] = f.token;
        m_in = {{"name", m_offer.value("name")}, {"count", m_offer.value("count")}};
        reply(200, {{"sessionId", m_session}, {"files", t}}); setIn("recibiendo"); m_inT.start();
    } else { m_files.clear(); reply(403, {{"message", "Rejected"}}); }
    m_offer.clear(); emit offerChanged();
}
NearbyShare::InFile *NearbyShare::fileFor(const QString &s, const QString &f, const QString &token, const QHostAddress &ip) {
    if (m_session.isEmpty() || s != m_session || ip != m_peer || !m_files.contains(f)) return nullptr;
    InFile *i = &m_files[f];
    return token == i->token && !i->done ? i : nullptr;
}
void NearbyShare::setIn(const QString &state) {
    qint64 got = 0; for (const InFile &f : std::as_const(m_files)) got += f.got;
    m_in["state"] = state; m_in["progress"] = state == "hecho" ? 1.0 : m_inSize > 0 ? double(got) / m_inSize : 0.0;
    if (state == "recibiendo") {
        m_inT.start();
        const qint64 now = QDateTime::currentMSecsSinceEpoch(); if (got > 0 && now - m_shown < 40) return;      // como mucho 25 avisos por segundo a la interfaz
        m_shown = now;
    }
    emit transferChanged();
}
void NearbyShare::fileDone(InFile *f, const QString &at, bool ok) {
    if (!f) return;
    if (!ok) { f->got = 0; return; }                                        // el otro equipo puede volver a intentarlo
    f->done = true; m_saved << at;
    for (const InFile &x : std::as_const(m_files)) if (!x.done) { setIn("recibiendo"); return; }
    m_inT.stop(); m_session.clear(); m_in["path"] = m_saved.value(0); setIn("hecho"); emit received(m_saved, m_in.value("name").toString()); m_files.clear(); refresh();
}
void NearbyShare::cancelReceive() { if (m_session.isEmpty()) return; m_session.clear(); m_files.clear(); m_inT.stop(); setIn("error"); refresh(); }
void NearbyShare::dismiss() { if (m_in.value("state") == "recibiendo") return; m_in.clear(); emit transferChanged(); }

// ————— Enviar —————
static void collect(const QStringList &paths, std::function<void(const QFileInfo &, const QString &)> f) {
    for (const QString &p : paths) {
        const QFileInfo i(p);
        if (i.isFile()) { f(i, i.fileName()); continue; }
        if (!i.isDir()) continue;
        QDirIterator it(i.absoluteFilePath(), QDir::Files | QDir::Readable, QDirIterator::Subdirectories); const QDir top(i.absoluteFilePath() + "/..");
        while (it.hasNext()) { it.next(); f(it.fileInfo(), QDir(QDir::cleanPath(top.absolutePath())).relativeFilePath(it.fileInfo().absoluteFilePath())); }
    }
}
QVariantMap NearbyShare::describe(const QStringList &paths) {
    int n = 0; qint64 s = 0; collect(paths, [&](const QFileInfo &i, const QString &) { ++n; s += i.size(); });
    return {{"count", n}, {"size", s}, {"title", paths.size() == 1 ? QFileInfo(paths[0]).fileName() : QString()}};
}
QNetworkReply *NearbyShare::post(const Device &d, const QString &path, const QByteArray &body, QIODevice *file, const QString &type) {
    if (!m_net) { m_net = new QNetworkAccessManager(this); m_net->setProxy(QNetworkProxy::NoProxy); }
    QUrl u; u.setScheme(d.protocol); u.setHost(d.ip.toString()); u.setPort(d.port);
    const int q = int(path.indexOf('?')); u.setPath("/api/localsend/v2/" + (q < 0 ? path : path.left(q))); if (q >= 0) u.setQuery(path.mid(q + 1));
    QNetworkRequest r(u); r.setHeader(QNetworkRequest::ContentTypeHeader, type); r.setRawHeader("User-Agent", "BC OS");
    r.setAttribute(QNetworkRequest::Http2AllowedAttribute, false); r.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    // Todos los certificados son propios: vale solo el de la huella que anunció ese equipo
    QSslConfiguration c = QSslConfiguration::defaultConfiguration(); c.setCaCertificates({}); r.setSslConfiguration(c);
    QNetworkReply *a = file ? m_net->post(r, file) : m_net->post(r, body);
    const QString want = d.id.toLower();
    auto good = [want](const QSslCertificate &x) { return !x.isNull() && QString::fromLatin1(x.digest(QCryptographicHash::Sha256).toHex()) == want; };
    connect(a, &QNetworkReply::sslErrors, a, [a, good](const QList<QSslError> &e) { if (good(a->sslConfiguration().peerCertificate())) a->ignoreSslErrors(e); });
    connect(a, &QNetworkReply::encrypted, a, [a, good] { if (!good(a->sslConfiguration().peerCertificate())) a->abort(); });
    return a;
}
void NearbyShare::setOut(const QString &s, double p, const QString &m) { m_out = {{"id", m_to.id}, {"name", m_to.name}, {"state", s}, {"progress", p}, {"message", m}}; emit transferChanged(); }
void NearbyShare::send(const QString &id, const QStringList &paths) {
    if (!m_dev.contains(id) || !m_queue.isEmpty()) return;
    m_to = m_dev[id]; m_outSize = m_outDone = 0; m_tokens.clear(); m_outSession.clear();
    QMimeDatabase mime; QJsonObject files;
    collect(paths, [&](const QFileInfo &i, const QString &name) {
        if (m_queue.size() >= kMaxFiles) return;
        const OutFile f{uid(), i.absoluteFilePath(), name, mime.mimeTypeForFile(i).name(), i.size()};
        m_queue << f; m_outSize += f.size; files[f.id] = QJsonObject{{"id", f.id}, {"fileName", f.name}, {"size", double(f.size)}, {"fileType", f.type}};
    });
    if (m_queue.isEmpty()) { setOut("error", 0, tr("No hay nada que enviar")); return; }
    setOut("esperando");
    QNetworkReply *r = post(m_to, "prepare-upload", QJsonDocument(QJsonObject{{"info", info(false, false)}, {"files", files}}).toJson(QJsonDocument::Compact));
    m_reply1 = r;
    connect(r, &QNetworkReply::finished, this, [this, r] {
        r->deleteLater(); if (m_reply1 != r) return;
        const int code = r->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(); const QJsonObject o = QJsonDocument::fromJson(r->readAll()).object();
        if (code == 200) {
            m_outSession = o["sessionId"].toString(); const QJsonObject t = o["files"].toObject();
            for (auto it = t.begin(); it != t.end(); ++it) m_tokens[it.key()] = it.value().toString();
            for (int i = int(m_queue.size()) - 1; i >= 0; --i) if (!m_tokens.contains(m_queue[i].id)) { m_outSize -= m_queue[i].size; m_queue.removeAt(i); }   // el otro puede aceptar solo una parte
            uploadNext(); return;
        }
        m_queue.clear();
        if (code == 204) setOut("hecho", 1);
        else if (code == 403) setOut("rechazado", 0, tr("Rechazado"));
        else if (code == 401) setOut("error", 0, tr("Ese equipo pide un PIN: quítalo en sus ajustes"));
        else if (code == 409) setOut("error", 0, tr("Está ocupado con otro envío"));
        else setOut("error", 0, tr("No se pudo conectar"));
    });
}
void NearbyShare::uploadNext() {
    if (m_queue.isEmpty()) { m_outSession.clear(); setOut("hecho", 1); return; }
    const OutFile f = m_queue.first();
    auto *file = new QFile(f.path);
    if (!file->open(QIODevice::ReadOnly)) { delete file; m_queue.clear(); setOut("error", 0, tr("No se puede leer «%1»").arg(f.name)); return; }
    QUrlQuery q; q.addQueryItem("sessionId", m_outSession); q.addQueryItem("fileId", f.id); q.addQueryItem("token", m_tokens.value(f.id));
    QNetworkReply *r = post(m_to, "upload?" + q.toString(QUrl::FullyEncoded), {}, file, f.type);
    file->setParent(r); m_reply1 = r; setOut("enviando", m_outSize ? double(m_outDone) / m_outSize : 0);
    connect(r, &QNetworkReply::uploadProgress, this, [this, r](qint64 a, qint64 t) { if (m_reply1 == r && t > 0) setOut("enviando", m_outSize ? qMin(1.0, double(m_outDone + a) / m_outSize) : 0); });
    connect(r, &QNetworkReply::finished, this, [this, r, f] {
        r->deleteLater(); if (m_reply1 != r) return;
        if (r->error() != QNetworkReply::NoError) { m_queue.clear(); setOut("error", 0, tr("El envío se ha cortado")); return; }
        m_outDone += f.size; m_queue.removeFirst(); uploadNext();
    });
}
void NearbyShare::cancelSend() {
    if (m_queue.isEmpty()) return;
    QPointer<QNetworkReply> r = m_reply1; m_reply1 = nullptr; m_queue.clear(); if (r) r->abort();
    QNetworkReply *c = post(m_to, m_outSession.isEmpty() ? QStringLiteral("cancel") : "cancel?sessionId=" + m_outSession, {}); connect(c, &QNetworkReply::finished, c, &QObject::deleteLater);
    m_out.clear(); emit transferChanged();
}
void NearbyShare::clearSend() { if (!m_queue.isEmpty()) return; m_out.clear(); emit transferChanged(); }
