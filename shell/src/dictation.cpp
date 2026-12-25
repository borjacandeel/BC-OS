#include "dictation.h"
#include "bclocale.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThreadPool>
#include <dlfcn.h>
#include <signal.h>

namespace {
// Modelos «small» de Vosk (alphacephei.com/vosk/models) y su huella SHA-256
struct Model { const char *id, *file, *sha; int bytes; };
const Model kModels[] = {
    {"es", "vosk-model-small-es-0.42.zip", "09b239888f633ef2f0b4e09736e3d9936acfd810bc65d53fad45261762c6511f", 39817833},
    {"en", "vosk-model-small-en-us-0.15.zip", "30f26242c4eb449f948e42cb302dd7a686cb29a3423a8367f99ff41780942498", 41205931},
    {"ca", "vosk-model-small-ca-0.4.zip", "99f90bfff5c2b187c705ddbc20aaa2600eddc359466f404404f1db6029fba5d4", 43405881},
    {"fr", "vosk-model-small-fr-0.22.zip", "cabf6180e177eb9b3a9a9d43a437bd5e549f3a7d09525e5d69a3fed787be12ad", 42233323},
    {"it", "vosk-model-small-it-0.22.zip", "9ec65e75861d1c6c2e457cccd932705340dcdf233f5b239f00733b4de0bf3267", 49665141},
    {"pt", "vosk-model-small-pt-0.3.zip", "6e1ce909032e1afa7a88e68a3d628ecafff302bdf195befab308826c395e93b7", 32453112},
    {"de", "vosk-model-small-de-0.15.zip", "b7e53c90b1f0a38456f4cd62b366ecd58803cd97cd42b06438e2c131713d5e43", 46499967},
};
const Model *model(const QString &id) { for (const Model &m : kModels) if (id == m.id) return &m; return nullptr; }
QString configFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/dictado.json"; }
QString root() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/bc/dictado"; }
}

Dictation::Dictation(QObject *parent) : QObject(parent) {
    m_lang = bcEnglish() ? "en" : "es"; load();
    // Si nadie habla, se apaga solo (como macOS, a los 30 segundos)
    m_quiet.setSingleShot(true); m_quiet.setInterval(30000); connect(&m_quiet, &QTimer::timeout, this, &Dictation::finish);
    m_mute.setSingleShot(true); m_mute.setInterval(4000); connect(&m_mute, &QTimer::timeout, this, [this] { if (!m_heard && m_state == "oyendo") { m_error = "mudo"; emit stateChanged(); } });
}
Dictation::~Dictation() { if (m_ear) { m_ear->disconnect(this); m_ear->closeWriteChannel(); if (!m_ear->waitForFinished(300)) m_ear->kill(); m_ear->waitForFinished(300); } }

bool Dictation::supported() const {
    static const bool ok = [] { const QByteArray own = qgetenv("BC_VOSK"); return (!own.isEmpty() && QFile::exists(QString::fromLocal8Bit(own))) || QFile::exists("/usr/lib/libvosk.so") || QFile::exists("/usr/local/lib/libvosk.so"); }(); return ok;
}
void Dictation::load() {
    QFile f(configFile()); if (!f.open(QIODevice::ReadOnly)) return; const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object(); if (o.isEmpty()) return;
    m_on = o.value("activado").toBool(); if (model(o.value("idioma").toString())) m_lang = o.value("idioma").toString(); m_punct = o.value("puntuacion").toBool(true); m_double = o.value("control").toBool(true); m_mic = o.value("microfono").toString();
}
void Dictation::save() {
    QDir().mkpath(QFileInfo(configFile()).path()); QSaveFile f(configFile()); if (!f.open(QIODevice::WriteOnly)) return;
    f.write(QJsonDocument(QJsonObject{{"activado", m_on}, {"idioma", m_lang}, {"puntuacion", m_punct}, {"control", m_double}, {"microfono", m_mic}}).toJson()); f.commit(); emit changed();
}
void Dictation::setOn(bool v) { if (v == m_on) return; m_on = v; if (!v) cancel(); save(); if (v && !installed(m_lang)) install(m_lang); }
void Dictation::setLang(const QString &v) { if (v == m_lang || !model(v)) return; m_lang = v; save(); if (m_on && !installed(v)) install(v); }
void Dictation::setPunctuation(bool v) { if (v != m_punct) { m_punct = v; save(); } }
void Dictation::setDoubleControl(bool v) { if (v != m_double) { m_double = v; save(); } }
void Dictation::setMic(const QString &v) { if (v != m_mic) { m_mic = v; save(); } }
void Dictation::watch() {
    if (m_watch) return; const QString dir = QFileInfo(configFile()).path(); QDir().mkpath(dir); m_watch = new QFileSystemWatcher({dir}, this); auto *soon = new QTimer(this); soon->setSingleShot(true); soon->setInterval(80);
    connect(soon, &QTimer::timeout, this, [this] { const auto was = std::make_tuple(m_on, m_lang, m_punct, m_double, m_mic); load(); if (was != std::make_tuple(m_on, m_lang, m_punct, m_double, m_mic)) { if (!m_on) cancel(); emit changed(); } });
    connect(m_watch, &QFileSystemWatcher::directoryChanged, soon, qOverload<>(&QTimer::start));
}

QString Dictation::modelDir(const QString &lang) {
    for (const QString &d : {root() + "/" + lang, "/usr/share/bc/dictado/" + lang}) if (QFile::exists(d + "/am/final.mdl") || QFile::exists(d + "/final.mdl")) return d; return {};
}
bool Dictation::installed(const QString &lang) { return !modelDir(lang).isEmpty(); }
QVariantList Dictation::langs() const {
    const QHash<QString, QString> name{{"es", tr("Español")}, {"en", tr("Inglés")}, {"ca", tr("Catalán")}, {"fr", tr("Francés")}, {"it", tr("Italiano")}, {"pt", tr("Portugués")}, {"de", tr("Alemán")}};
    QVariantList l; for (const Model &m : kModels) l << QVariantMap{{"id", m.id}, {"name", name.value(m.id)}, {"installed", installed(m.id)}, {"mb", qRound(m.bytes / 1e6)}}; return l;
}

// ---- Descarga de un idioma ------------------------------------------------------------------------------------
void Dictation::install(const QString &lang) {
    const Model *m = model(lang); if (!m || !m_loading.isEmpty()) return; m_problem.clear();
    QDir().mkpath(root()); if (QStorageInfo(root()).bytesAvailable() < qint64(m->bytes) * 4) { failInstall("sitio"); return; }
    m_file = new QFile(root() + "/" + lang + ".zip", this); if (!m_file->open(QIODevice::WriteOnly)) { failInstall("sitio"); return; }
    m_loading = lang; m_progress = 0; emit progressChanged(); if (!m_net) m_net = new QNetworkAccessManager(this);
    const QByteArray base = qgetenv("BC_DICTADO_WEB"); QNetworkRequest q(QUrl(QString::fromLocal8Bit(base.isEmpty() ? "https://alphacephei.com/vosk/models/" : base) + m->file));
    q.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::NoLessSafeRedirectPolicy); q.setTransferTimeout(30000); m_reply = m_net->get(q); QNetworkReply *r = m_reply; const int total = m->bytes;
    connect(r, &QNetworkReply::readyRead, this, [this, r, total] {
        if (r != m_reply || !m_file) return; m_file->write(r->readAll()); if (m_file->pos() > qint64(total) + 1000) { r->abort(); return; }
        if (const double p = double(m_file->pos()) / total; p - m_progress > 0.004) { m_progress = qMin(1.0, p); emit progressChanged(); } });
    connect(r, &QNetworkReply::finished, this, [this, r] {
        r->deleteLater(); if (r != m_reply || !m_file) return; m_reply = nullptr;
        if (r->error() != QNetworkReply::NoError) { failInstall("red"); return; }
        m_file->write(r->readAll()); m_file->close(); if (m_file->error() != QFile::NoError) { failInstall("sitio"); return; } unpack(); });
}
void Dictation::unpack() {
    const QString lang = m_loading, zip = m_file->fileName(); delete m_file; m_file = nullptr; m_progress = -1; emit progressChanged(); const QByteArray sha = model(lang)->sha;
    QThreadPool::globalInstance()->start([self = QPointer<Dictation>(this), lang, zip, sha] {
        QString why; QFile f(zip); QCryptographicHash h(QCryptographicHash::Sha256); const QString tmp = root() + "/." + lang + ".nuevo", dst = root() + "/" + lang;
        if (!f.open(QIODevice::ReadOnly) || !h.addData(&f) || h.result().toHex() != sha) why = "archivo"; f.close();
        if (why.isEmpty()) {                                // bsdtar viene con pacman y abre los .zip
            QDir(tmp).removeRecursively(); QDir().mkpath(tmp); QProcess p; const QString tar = QStandardPaths::findExecutable("bsdtar");
            if (tar.isEmpty()) p.start("unzip", {"-q", zip, "-d", tmp}); else p.start(tar, {"-xf", zip, "-C", tmp});
            if (!p.waitForFinished(60000) || p.exitCode() != 0) why = "archivo";
            const QStringList in = QDir(tmp).entryList(QDir::Dirs | QDir::NoDotAndDotDot); if (why.isEmpty() && in.size() != 1) why = "archivo";
            if (why.isEmpty()) { QDir(dst).removeRecursively(); if (!QDir().rename(tmp + "/" + in.first(), dst)) why = "sitio"; }
        }
        QDir(tmp).removeRecursively(); QFile::remove(zip);
        QMetaObject::invokeMethod(qApp, [self, why] { if (!self) return; if (!why.isEmpty()) { self->failInstall(why); return; } self->m_loading.clear(); self->m_progress = 0; emit self->progressChanged(); self->save(); });
    });
}
void Dictation::failInstall(const QString &why) { if (m_file) { m_file->remove(); delete m_file; m_file = nullptr; } m_loading.clear(); m_progress = 0; m_problem = why; emit progressChanged(); if (!installed(m_lang) && m_on) { m_on = false; save(); } }
void Dictation::stopInstall() { if (!m_reply) return; QNetworkReply *r = m_reply; m_reply = nullptr; r->abort(); failInstall({}); }
void Dictation::remove(const QString &lang) { if (!model(lang)) return; cancel(); QDir(root() + "/" + lang).removeRecursively(); if (lang == m_lang) m_on = false; save(); }

QVariantList Dictation::microphones() {
    QVariantList l{QVariantMap{{"id", ""}, {"name", tr("Automático")}}}; const QString exe = QStandardPaths::findExecutable("pactl"); if (exe.isEmpty()) return l;
    QProcess p; QProcessEnvironment e = QProcessEnvironment::systemEnvironment(); e.insert("LC_ALL", "C.UTF-8"); p.setProcessEnvironment(e); p.start(exe, {"-f", "json", "list", "sources"}); if (!p.waitForFinished(1500)) { p.kill(); p.waitForFinished(300); return l; }
    for (const QJsonValue &v : QJsonDocument::fromJson(p.readAllStandardOutput()).array()) { const QJsonObject o = v.toObject(); const QString id = o.value("name").toString(); if (id.isEmpty() || id.endsWith(".monitor")) continue; l << QVariantMap{{"id", id}, {"name", o.value("description").toString(id)}}; }
    return l;
}

// ---- Escuchar -------------------------------------------------------------------------------------------------
void Dictation::setState(const QString &s, const QString &error) { if (s == m_state && error == m_error) return; m_state = s; m_error = error; emit stateChanged(); }
void Dictation::controlTap() { const qint64 now = QDateTime::currentMSecsSinceEpoch(); if (!m_on || !m_double) return; if (now - m_tap < 420) { m_tap = 0; toggle(); } else m_tap = now; }
void Dictation::toggle() { m_state.isEmpty() ? begin() : finish(); }
// Deja de escuchar en seco, sin esperar a que el ayudante acabe
void Dictation::drop() { QProcess *p = m_ear; m_ear = nullptr; if (!p) return; p->disconnect(this); connect(p, &QProcess::finished, p, &QObject::deleteLater); p->kill(); if (p->state() == QProcess::NotRunning) p->deleteLater(); }
void Dictation::begin() {
    if (!m_state.isEmpty()) return; drop();
    if (!supported()) { setState("abriendo"); ended("motor"); return; } const QString dir = modelDir(m_lang); if (dir.isEmpty()) { setState("abriendo"); ended("modelo"); return; }
    m_speech = SpeechText(m_lang, m_punct); m_buf.clear(); m_text.clear(); m_level = 0; m_heard = false; emit textChanged(); emit levelChanged(); setState("abriendo");
    const QString own = QCoreApplication::applicationDirPath() + "/bc-dictado"; m_ear = new QProcess(this); m_ear->setStandardErrorFile(QProcess::nullDevice()); QProcess *p = m_ear;
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p] { if (p != m_ear) return; m_buf += p->readAllStandardOutput(); int i; while ((i = m_buf.indexOf('\n')) >= 0) { const QByteArray l = m_buf.left(i); m_buf.remove(0, i + 1); line(l); } });
    connect(p, &QProcess::finished, this, [this, p] { p->deleteLater(); if (p == m_ear) { m_ear = nullptr; ended(m_error == "mudo" ? QString() : m_error); } });
    connect(p, &QProcess::errorOccurred, this, [this, p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart && p == m_ear) { m_ear = nullptr; p->deleteLater(); ended("motor"); } });
    p->start(!qEnvironmentVariableIsEmpty("BC_DICTADO") ? qEnvironmentVariable("BC_DICTADO") : QFile::exists(own) ? own : QStringLiteral("/usr/lib/bc/bc-dictado"), m_mic.isEmpty() ? QStringList{dir} : QStringList{dir, m_mic}); m_quiet.start(); m_mute.start();
}
void Dictation::finish() {
    if (m_state.isEmpty() || m_state == "acabando") return; m_quiet.stop(); m_mute.stop(); setState("acabando"); if (m_level > 0) { m_level = 0; emit levelChanged(); }
    if (!m_ear) { ended({}); return; } m_ear->write("fin\n"); QTimer::singleShot(4000, m_ear, [p = m_ear] { p->kill(); });
}
void Dictation::cancel() { if (m_state.isEmpty()) return; drop(); m_queue.clear(); m_speech = SpeechText(m_lang, m_punct); ended({}); }
void Dictation::ended(const QString &error) {
    m_quiet.stop(); m_mute.stop(); if (error.isEmpty() || error == "mic") write(m_speech.finish()); if (!m_text.isEmpty()) { m_text.clear(); emit textChanged(); } if (m_level > 0) { m_level = 0; emit levelChanged(); }
    setState({}, error);
}
void Dictation::line(const QByteArray &l) {
    const char k = l.isEmpty() ? 0 : l[0]; const QByteArray v = l.mid(2);
    if (k == 'N') { if (m_state != "oyendo" && m_state != "abriendo") return; const double x = v.toDouble(); if (x > 0) { m_heard = true; if (m_error == "mudo") setState(m_state); } if (qAbs(x - m_level) > 0.01) { m_level = x; emit levelChanged(); } }
    else if (k == 'L') { if (m_state == "abriendo") setState("oyendo"); }
    else if (k == 'P') { const QString t = m_speech.preview(QString::fromUtf8(v)); if (!t.isEmpty()) m_quiet.start(); if (t != m_text) { m_text = t; emit textChanged(); } }
    else if (k == 'T') {
        QList<SpeechWord> w; for (const QJsonValue &x : QJsonDocument::fromJson(v).object().value("result").toArray()) { const QJsonObject o = x.toObject(); w << SpeechWord{o.value("word").toString(), o.value("start").toDouble(), o.value("end").toDouble()}; }
        if (!w.isEmpty()) { m_quiet.start(); write(m_speech.commit(w)); } if (!m_text.isEmpty()) { m_text.clear(); emit textChanged(); } }
    else if (k == 'E') { const QString e = QString::fromUtf8(v); if (m_state == "abriendo") { drop(); ended(e); } else m_error = e; }    // si se desconecta a medias, se escribe lo entendido
}

// ---- Escribir -------------------------------------------------------------------------------------------------
QStringList Dictation::typeCommand(const QString &text) {
    if (!qEnvironmentVariableIsEmpty("WAYLAND_DISPLAY")) return {"wtype", "--", text};
    return {"xdotool", "type", "--clearmodifiers", "--delay", "4", "--", text};
}
void Dictation::write(const QString &s) { if (s.isEmpty()) return; emit wrote(s); m_queue << s; nextWrite(); }
void Dictation::nextWrite() {                               // de uno en uno: si no, se mezclarían las letras
    if (m_typing || m_queue.isEmpty()) return; const QStringList c = typeCommand(m_queue.takeFirst()); m_typing = new QProcess(this); QProcess *p = m_typing; p->setStandardErrorFile(QProcess::nullDevice()); p->setStandardOutputFile(QProcess::nullDevice());
    const auto next = [this, p] { if (m_typing == p) { m_typing = nullptr; p->deleteLater(); nextWrite(); } }; connect(p, &QProcess::finished, this, next); connect(p, &QProcess::errorOccurred, this, [next](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) next(); });
    p->start(c.first(), c.mid(1));
}
void Dictation::demo(const QString &what) {
    if (what == "error") { setState({}, "mic"); return; } setState("oyendo"); m_level = 0.62; emit levelChanged(); m_text = tr("quedamos el viernes a las 8:30 en la cabaña"); emit textChanged();
}
