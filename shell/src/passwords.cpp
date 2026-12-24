#include "passwords.h"
#include "firefoxdata.h"
#include "keychain.h"
#include "otp.h"
#include "pamauth.h"
#include <QBuffer>
#include <QClipboard>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDateTime>
#include <QFile>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMutex>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QPointer>
#include <QProcess>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <QWindow>
#include <algorithm>
#include <memory>

static const Keychain::Attrs kMine{{"application", "bc-os"}, {"what", "contrasena"}};
static const qint64 kKeep = 30LL * 86400000;                       // en Eliminadas, treinta días
static qint64 nowMs() { return QDateTime::currentMSecsSinceEpoch(); }

static bool screenLocked() { const QString d = qEnvironmentVariable("XDG_RUNTIME_DIR"); return !d.isEmpty() && QFile::exists(d + "/bc-bloqueado"); }      // lo pone el panel

Passwords::Passwords(QObject *parent) : QObject(parent), m_demo(qEnvironmentVariable("BC_CLAVES_DEMO")) {
    m_pool.setMaxThreadCount(1); m_pool.setExpiryTimeout(4000);
    m_idle.setInterval(5000);
    connect(&m_idle, &QTimer::timeout, this, [this] { if (screenLocked() || (m_minutes > 0 && nowMs() - m_touch > m_minutes * 60000LL)) lock(); });
    if (!m_demo.isEmpty()) opened();
}
Passwords::~Passwords() { m_pool.waitForDone(); }                  // que no se quede nada a medio guardar

void Passwords::run(std::function<void()> work) { m_pool.start(std::move(work)); }
void Passwords::setState(const QString &s, const QString &error) { if (s == m_state && error == m_error) return; m_state = s; m_error = error; emit stateChanged(); }
bool Passwords::eventFilter(QObject *o, QEvent *e) {
    if (e->type() == QEvent::MouseMove || e->type() == QEvent::KeyPress || e->type() == QEvent::MouseButtonPress || e->type() == QEvent::Wheel) m_touch = nowMs();
    return QObject::eventFilter(o, e);
}

// ---- Abrir y cerrar ----------------------------------------------------------------------------
void Passwords::unlock(const QString &password) {
    if (m_state != "cerrada") return;
    setState("abriendo"); const int turn = ++m_turn;
    run([this, password, turn] {
        const bool ok = PamAuth::verifySync(PamAuth().currentUser(), password, QStringLiteral("bc-lock"));
        QMetaObject::invokeMethod(this, [this, ok, turn] { if (turn != m_turn) return; if (ok) load(); else setState("cerrada", "clave"); });
    });
}
void Passwords::opened() { if (m_state != "cerrada") return; ++m_turn; setState("abriendo"); load(); }
void Passwords::load() {
    const auto done = [this](const QStringList &all, const QString &error) {
        if (!error.isEmpty()) { setState("cerrada", error); return; }
        m_all.clear();
        for (const QString &s : all) { const QVariantMap m = QJsonDocument::fromJson(s.toUtf8()).object().toVariantMap(); if (!m.value("id").toString().isEmpty()) m_all.insert(m.value("id").toString(), m); }
        QStringList old; for (const QVariantMap &m : std::as_const(m_all)) if (const qint64 d = m.value("deleted").toLongLong(); d && nowMs() - d > kKeep) old << m.value("id").toString();
        m_touch = nowMs(); qApp->installEventFilter(this); m_idle.start();
        rebuild(); setState("abierta"); erase(old); loadIcons();
    };
    if (!m_demo.isEmpty()) {
        QFile f(m_demo); QStringList l;
        if (f.open(QIODevice::ReadOnly)) for (const QJsonValue &v : QJsonDocument::fromJson(f.readAll()).array()) l << QString::fromUtf8(QJsonDocument(v.toObject()).toJson(QJsonDocument::Compact));
        done(l, {}); return;
    }
    const int turn = m_turn;
    run([this, done, turn] {
        QString error; const QStringList l = Keychain::readAll(kMine, &error);
        QMetaObject::invokeMethod(this, [this, done, l, error, turn] { if (turn == m_turn) done(l, error); });
    });
}
void Passwords::lock() {
    if (m_state == "cerrada") return;
    ++m_turn; m_idle.stop(); qApp->removeEventFilter(this); m_all.clear(); m_leaks.clear(); m_prefixes.clear(); m_wifi.clear(); m_rows.clear(); ++m_rev;
    setState("cerrada"); emit changed(); emit wifiChanged();
}

// ---- Fichas ------------------------------------------------------------------------------------
QString Passwords::host(const QString &site) {
    const QString t = site.trimmed(); if (t.isEmpty() || t.contains(' ') || (!t.contains('.') && !t.contains("://") && t != "localhost")) return {};
    QString h = QUrl::fromUserInput(t).host().toLower(); if (h.startsWith(QLatin1String("www."))) h.remove(0, 4);
    return h;
}
static QString sha1(const QString &p) { return QString::fromLatin1(QCryptographicHash::hash(p.toUtf8(), QCryptographicHash::Sha1).toHex().toUpper()); }
QVariantMap Passwords::get(const QString &id) const { return m_state == "abierta" ? m_all.value(id) : QVariantMap(); }
void Passwords::rebuild() {
    QHash<QString, int> uses;
    for (const QVariantMap &m : std::as_const(m_all)) if (!m.value("deleted").toLongLong() && !m.value("password").toString().isEmpty()) ++uses[m.value("password").toString()];
    m_rows.clear(); m_rows.reserve(m_all.size());
    for (const QVariantMap &m : std::as_const(m_all)) {
        const QString pw = m.value("password").toString(), h = host(m.value("sites").toStringList().value(0)); const bool gone = m.value("deleted").toLongLong() > 0;
        QStringList issues;
        if (!gone && !pw.isEmpty() && !m.value("ignore").toBool()) {
            if (m_leaks.value(sha1(pw)) > 0) issues << "filtrada";
            if (uses.value(pw) > 1) issues << "repetida";
            if (const QString w = weakness(pw); !w.isEmpty()) issues << w;
        }
        QString title = m.value("title").toString(); if (title.isEmpty()) title = h.isEmpty() ? m.value("user").toString() : h;
        m_rows << QVariantMap{{"id", m.value("id")}, {"title", title}, {"host", h}, {"user", m.value("user")}, {"hasPassword", !pw.isEmpty()}, {"hasCode", !m.value("otp").toString().isEmpty()},
                              {"issues", issues}, {"modified", m.value("modified")}, {"created", m.value("created")}, {"deleted", m.value("deleted").toLongLong()}, {"icon", !h.isEmpty() && !siteIcon(h).isNull()}};
    }
    ++m_rev; emit changed();
}
void Passwords::store(const QVariantMap &item, bool gone) {
    if (!m_demo.isEmpty()) return;
    const QString id = item.value("id").toString(), label = item.value("title").toString().isEmpty() ? host(item.value("sites").toStringList().value(0)) : item.value("title").toString();
    const QString json = QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(item)).toJson(QJsonDocument::Compact));
    run([this, id, label, json, gone] {
        Keychain::Attrs a = kMine; a.insert("id", id); QString e;
        const bool ok = gone ? Keychain::remove(a, &e) : Keychain::write(QCoreApplication::translate("Passwords", "Contraseña de %1").arg(label), a, json, &e);
        if (!ok) QMetaObject::invokeMethod(this, [this, e] { emit failed(e); });
    });
}
QStringList Passwords::twins(const QString &id) const {
    const QString pw = get(id).value("password").toString(); QStringList r; if (pw.isEmpty()) return r;
    for (const QVariant &v : m_rows) { const QVariantMap m = v.toMap(); if (m.value("id") != id && !m.value("deleted").toLongLong() && m_all.value(m.value("id").toString()).value("password").toString() == pw) r << m.value("title").toString(); }
    r.sort(Qt::CaseInsensitive); return r;
}
QString Passwords::save(const QVariantMap &item) {
    if (m_state != "abierta") return {};
    QString id = item.value("id").toString(); if (id.isEmpty()) id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    QVariantMap m = m_all.value(id); const QVariantMap was = m;
    for (auto i = item.begin(); i != item.end(); ++i) m.insert(i.key(), i.value());
    m.insert("id", id);
    if (m == was) return id;
    if (!m.value("created").toLongLong()) m.insert("created", nowMs());
    if (was.isEmpty() ? !m.value("modified").toLongLong() : was.value("password") != m.value("password")) m.insert("modified", nowMs());
    if (was.value("password") != m.value("password")) m.remove("ignore");
    m_all.insert(id, m); store(m); rebuild();
    if (host(m.value("sites").toStringList().value(0)) != host(was.value("sites").toStringList().value(0))) loadIcons();
    return id;
}
void Passwords::trash(const QStringList &ids, bool on) {
    for (const QString &id : ids) if (m_all.contains(id)) { QVariantMap &m = m_all[id]; if (on) m.insert("deleted", nowMs()); else m.remove("deleted"); store(m); }
    if (!ids.isEmpty()) rebuild();
}
void Passwords::erase(const QStringList &ids) {
    for (const QString &id : ids) if (const QVariantMap m = m_all.take(id); !m.isEmpty()) store(m, true);
    if (!ids.isEmpty()) rebuild();
}
int Passwords::add(const QList<QVariantMap> &items) {
    QSet<QString> have; const auto key = [](const QVariantMap &m) { return host(m.value("sites").toStringList().value(0)) + '\n' + m.value("user").toString() + '\n' + m.value("password").toString() + '\n' + m.value("title").toString().toLower(); };
    const auto loose = [&key](const QVariantMap &m) { const QString k = key(m); return host(m.value("sites").toStringList().value(0)).isEmpty() ? k : k.section('\n', 0, 2); };   // con web, el nombre da igual
    for (const QVariantMap &m : std::as_const(m_all)) if (!m.value("deleted").toLongLong()) have.insert(loose(m));
    int n = 0;
    for (QVariantMap m : items) {
        if (have.contains(loose(m))) continue;
        have.insert(loose(m)); const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces); m.insert("id", id);
        if (!m.value("created").toLongLong()) m.insert("created", nowMs());
        if (!m.value("modified").toLongLong()) m.insert("modified", m.value("created"));
        m_all.insert(id, m); store(m); ++n;
    }
    if (n) { rebuild(); loadIcons(); }
    return n;
}

// ---- Códigos -----------------------------------------------------------------------------------
QVariantMap Passwords::code(const QString &id, qint64 now) const {
    const Otp o = Otp::parse(get(id).value("otp").toString()); if (!o.ok()) return {};
    const qint64 ms = now ? now : nowMs(), s = ms / 1000;
    return {{"code", o.code(s)}, {"next", o.code(s + o.period)}, {"left", o.period - double(ms % (o.period * 1000LL)) / 1000}, {"period", o.period}};
}
QVariantMap Passwords::readCode(const QString &text) {
    const Otp o = Otp::parse(text);
    return {{"ok", o.ok()}, {"url", o.url()}, {"issuer", o.issuer}, {"account", o.account}, {"code", o.code(nowMs() / 1000)}};
}
void Passwords::read(const QString &path, std::function<void(const QString &, const QString &)> then) {
    const QString exe = QStandardPaths::findExecutable("zbarimg"); if (exe.isEmpty()) { then({}, "sin-programa"); return; }
    auto *p = new QProcess(this); auto told = std::make_shared<bool>(false);
    const auto end = [p, told, then] {
        if (*told) return;
        *told = true; const QStringList l = QString::fromUtf8(p->readAllStandardOutput()).split('\n', Qt::SkipEmptyParts); p->deleteLater();
        for (const QString &t : l) if (t.startsWith("otpauth", Qt::CaseInsensitive) && Otp::parse(t).ok()) { then(t.trimmed(), {}); return; }
        then({}, l.isEmpty() ? "vacio" : "otro");
    };
    connect(p, &QProcess::finished, this, end); connect(p, &QProcess::errorOccurred, this, end);
    p->start(exe, {"-q", "--raw", "--set", "disable", "--set", "qrcode.enable", path});
}
void Passwords::scanImage(const QString &path) { read(path, [this](const QString &url, const QString &error) { emit scanned(url, error); }); }
void Passwords::scanScreen() {
    if (QStandardPaths::findExecutable("grim").isEmpty() || qEnvironmentVariableIsEmpty("XDG_RUNTIME_DIR")) { emit scanned({}, "sin-programa"); return; }
    shoot(false);
}
// Primero tal como está; si no se ve ninguno, otra vez con esta ventana apartada, por si lo tapaba
void Passwords::shoot(bool hidden) {
    const QString f = qEnvironmentVariable("XDG_RUNTIME_DIR") + "/bc-codigo-" + QString::number(QCoreApplication::applicationPid()) + ".png";
    auto *p = new QProcess(this); auto told = std::make_shared<bool>(false);
    QList<QPointer<QWindow>> mine; if (hidden) for (QWindow *w : QGuiApplication::topLevelWindows()) if (w->isVisible()) mine << w;
    const bool quits = QGuiApplication::quitOnLastWindowClosed(); if (hidden) { QGuiApplication::setQuitOnLastWindowClosed(false); for (const auto &w : std::as_const(mine)) w->hide(); }
    const auto end = [this, p, f, told, hidden, mine, quits](bool ok) {
        if (*told) return;
        *told = true; p->deleteLater();
        if (hidden) { for (const auto &w : mine) if (w) w->show(); QTimer::singleShot(1000, qApp, [quits] { QGuiApplication::setQuitOnLastWindowClosed(quits); }); }
        if (!ok) { QFile::remove(f); emit scanned({}, "vacio"); return; }
        read(f, [this, f, hidden](const QString &url, const QString &error) { QFile::remove(f); if (url.isEmpty() && !hidden && error != "sin-programa") shoot(true); else emit scanned(url, error); });
    };
    connect(p, &QProcess::finished, this, [end](int code, QProcess::ExitStatus) { end(code == 0); }); connect(p, &QProcess::errorOccurred, this, [end] { end(false); });
    QTimer::singleShot(hidden ? 450 : 0, p, [p, f] { p->start(QStandardPaths::findExecutable("grim"), {"-l", "1", f}); });
}
static void choose(QObject *ctx, const QJsonObject &req, std::function<void(const QString &)> then) {
    auto *p = new QProcess(ctx);
    QObject::connect(p, &QProcess::finished, ctx, [p, then](int code, QProcess::ExitStatus) {
        const QString l = QString::fromUtf8(p->readAllStandardOutput()).section('\n', 0, 0).trimmed(); p->deleteLater(); if (code == 0 && l.startsWith("file://")) then(QUrl(l).toLocalFile()); });
    p->start(QCoreApplication::applicationFilePath(), {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}
static QJsonObject request(const char *mode, const QString &title, QStandardPaths::StandardLocation where, const QString &name, const QStringList &globs) {
    return {{"mode", QString::fromLatin1(mode)}, {"title", title}, {"folder", QStandardPaths::writableLocation(where)}, {"name", name},
            {"filters", QJsonArray{QJsonObject{{"name", globs.join(", ")}, {"globs", QJsonArray::fromStringList(globs)}}}}};
}
void Passwords::chooseImage(const QString &title) { choose(this, request("open", title, QStandardPaths::PicturesLocation, {}, {"*.png", "*.jpg", "*.jpeg", "*.webp"}), [this](const QString &f) { scanImage(f); }); }

// ---- Crear y valorar ---------------------------------------------------------------------------
static int pick(int n) { return int(QRandomGenerator::system()->bounded(n)); }
QString Passwords::generate(const QString &kind) {
    static const QString low = "abcdefghijkmnopqrstuvwxyz", up = "ABCDEFGHJKLMNPQRSTUVWXYZ", num = "23456789";      // sin l, I, O, 0 ni 1: se confunden
    QString p;
    if (kind == "facil") {                                          // sílabas que se leen y se dictan: 3 grupos de 4
        static const QString con = "bcdfghjklmnprstvz", voc = "aeiou";
        for (int g = 0; g < 3; ++g) { if (g) p += '-'; for (int i = 0; i < 4; ++i) { p += con[pick(con.size())]; p += voc[pick(5)]; } }
        const int at = pick(3) * 9; p[at] = p[at].toUpper();
        return p + num[pick(num.size())];
    }
    const int n = kind == "simple" ? 20 : 18;                       // segura: seis-seis-seis, como las de macOS
    for (int i = 0; i < n; ++i) p += low[pick(low.size())];
    const int a = pick(n); int b; do b = pick(n); while (b == a);
    p[a] = up[pick(up.size())]; p[b] = num[pick(num.size())];
    if (kind != "simple") { p.insert(12, '-'); p.insert(6, '-'); }
    return p;
}
QString Passwords::weakness(const QString &pw) {
    if (pw.isEmpty()) return {};
    static const QSet<QString> common = [] {
        const char *l = "123456 password 12345678 qwerty 123456789 12345 1234 111111 1234567 dragon 123123 baseball abc123 football monkey letmein shadow master 666666 qwertyuiop 123321 mustang 1234567890 michael 654321 superman "
                        "1qaz2wsx 7777777 121212 000000 qazwsx 123qwe killer trustno1 jordan jennifer zxcvbnm asdfgh hunter buster soccer harley batman andrew tigger sunshine iloveyou 2000 charlie robert thomas hockey ranger daniel "
                        "starwars klaster 112233 george computer michelle jessica pepper 1111 zxcvbn 555555 11111111 131313 freedom 777777 pass maggie 159753 aaaaaa ginger princess joshua cheese amanda summer love ashley nicole chelsea "
                        "matthew access yankees 987654321 dallas austin thunder taylor matrix admin welcome login passw0rd password1 qwerty123 administrator root user test guest changeme secret "
                        "contraseña contrasena hola holahola hola123 hola1234 tequiero teamo teamo123 realmadrid barcelona barça valencia betis sevilla atletico españa espana alejandro alejandra carlos antonio maria jose david javier manuel "
                        "lucia paula laura marta sofia carmen francisco miguel pedro pablo daniela andrea cristina estrella princesa mariposa corazon amor amorcito familia bonita chocolate futbol pokemon naruto minecraft fortnite "
                        "clave clave123 usuario administrador invitado prueba asdf asdf1234 asdfghjkl 1q2w3e 1q2w3e4r 1q2w3e4r5t q1w2e3r4 qwer1234 zaq12wsx aa123456 a123456 123456a 147258369 159357 1234qwer 246810 101010 987654 696969";
        const QStringList w = QString::fromUtf8(l).split(' ', Qt::SkipEmptyParts); return QSet<QString>(w.begin(), w.end()); }();
    const QString low = pw.toLower(); QString core = low; while (!core.isEmpty() && !core.back().isLetter()) core.chop(1);      // «Verano2024!» es «verano»
    const auto plain = [](QString leet) { return leet.replace('0', 'o').replace('1', 'i').replace('3', 'e').replace('4', 'a').replace('5', 's').replace('$', 's').replace('@', 'a'); };      // «P4ssw0rd!»
    if (common.contains(low) || common.contains(plain(low)) || (core.size() >= 4 && pw.size() - core.size() <= 5 && (common.contains(core) || common.contains(plain(core))))) return "comun";
    if (pw.size() < 8) return "corta";
    static const QStringList rows{"abcdefghijklmnñopqrstuvwxyz", "01234567890", "qwertyuiop", "asdfghjklñ", "zxcvbnm"};
    int runs = 0; QSet<QChar> set;                                  // seguidas del teclado o del abecedario, y repetidas
    for (int i = 0; i < low.size(); ++i) {
        set.insert(low[i]); if (i < 2) continue;
        const QString three = low.mid(i - 2, 3), back = QString(three[2]) + three[1] + three[0];
        if (three[0] == three[1] && three[1] == three[2]) { ++runs; continue; }
        for (const QString &r : rows) if (r.contains(three) || r.contains(back)) { ++runs; break; }
    }
    if (set.size() <= 4 || runs * 2 >= low.size() - 2) return "patron";
    for (int n = 1; n <= low.size() / 2; ++n) if (low.size() % n == 0 && low.left(n).repeated(low.size() / n) == low) return "patron";
    static const QRegularExpression wordYear("^\\p{L}{1,10}\\d{0,4}[^\\p{L}\\d]{0,2}$", QRegularExpression::UseUnicodePropertiesOption);      // «libros2019», «Gatito22!»
    if (wordYear.match(pw).hasMatch()) return "sencilla";
    int kinds = 0; bool l = false, u = false, d = false, s = false;
    for (const QChar c : pw) { if (c.isLower()) l = true; else if (c.isUpper()) u = true; else if (c.isDigit()) d = true; else s = true; }
    kinds = l * 26 + u * 26 + d * 10 + s * 20;
    if (double(pw.size()) * std::log2(double(kinds)) < 48 || (d && !l && !u && !s)) return "sencilla";      // menos de 48 bits aun siendo al azar
    return {};
}

// ---- Copiar ------------------------------------------------------------------------------------
void Passwords::copy(const QString &text, bool secret) {
    if (text.isEmpty()) return;
    const QString exe = QStandardPaths::findExecutable("wl-copy");
    if (exe.isEmpty()) { if (QClipboard *c = QGuiApplication::clipboard()) c->setText(text); return; }
    auto *p = new QProcess(qApp); QObject::connect(p, &QProcess::finished, p, &QObject::deleteLater); QObject::connect(p, &QProcess::errorOccurred, p, &QObject::deleteLater);
    p->setStandardOutputFile(QProcess::nullDevice()); p->setStandardErrorFile(QProcess::nullDevice());
    // «--sensitive»: el historial del portapapeles no la guarda. A los 90 segundos se borra, si sigue ahí; de eso se encarga
    // un proceso aparte (la app puede haberse cerrado) que solo conoce su huella
    p->start(exe, secret ? QStringList{"--sensitive", "--type", "text/plain;charset=utf-8"} : QStringList{"--type", "text/plain;charset=utf-8"}); p->write(text.toUtf8()); p->closeWriteChannel();
    if (const QString sh = QStandardPaths::findExecutable("sh"); secret && !sh.isEmpty())
        QProcess::startDetached(sh, {"-c", "sleep 90; [ \"$(wl-paste -n 2>/dev/null | sha256sum | cut -d' ' -f1)\" = \"$1\" ] && wl-copy --clear", "sh",
                                     QString::fromLatin1(QCryptographicHash::hash(text.toUtf8(), QCryptographicHash::Sha256).toHex())});
}

// ---- Filtradas ---------------------------------------------------------------------------------
// Con «k-anonimato»: se pide la lista de todas las huellas que empiezan por esas cinco letras y se busca aquí
void Passwords::checkLeaks() {
    if (m_state != "abierta") return;
    for (const QVariantMap &m : std::as_const(m_all)) if (const QString p = m.value("password").toString(); !p.isEmpty() && !m.value("deleted").toLongLong()) if (const QString h = sha1(p); !m_leaks.contains(h) && !m_prefixes.contains(h.left(5))) m_prefixes << h.left(5);
    while (m_asking < 4 && !m_prefixes.isEmpty()) askLeak(m_prefixes.takeFirst());
    emit changed();
}
void Passwords::askLeak(const QString &prefix) {
    if (!m_net) m_net = new QNetworkAccessManager(this);
    QNetworkRequest q(QUrl(qEnvironmentVariable("BC_FILTRADAS", "https://api.pwnedpasswords.com") + "/range/" + prefix));
    q.setRawHeader("Add-Padding", "true"); q.setRawHeader("User-Agent", "bc-os"); q.setTransferTimeout(15000);
    QNetworkReply *r = m_net->get(q); ++m_asking; const int turn = m_turn;
    connect(r, &QNetworkReply::finished, this, [this, r, prefix, turn] {
        r->deleteLater(); --m_asking;
        if (turn == m_turn && r->error() == QNetworkReply::NoError) {
            QHash<QString, int> got; for (const QByteArray &l : r->readAll().split('\n')) { const int c = l.indexOf(':'); if (c == 35) got.insert(prefix + QString::fromLatin1(l.left(35)).toUpper(), l.mid(36).trimmed().toInt()); }
            for (const QVariantMap &m : std::as_const(m_all)) if (const QString h = sha1(m.value("password").toString()); h.startsWith(prefix)) m_leaks.insert(h, got.value(h));
        }
        if (turn == m_turn && !m_prefixes.isEmpty()) askLeak(m_prefixes.takeFirst());
        rebuild();
    });
}

// ---- Wi-Fi -------------------------------------------------------------------------------------
using NmSettings = QMap<QString, QVariantMap>;
static const QString kNm = QStringLiteral("org.freedesktop.NetworkManager"), kConn = QStringLiteral("org.freedesktop.NetworkManager.Settings.Connection");
static void nm(QObject *ctx, const QString &path, const QString &iface, const QString &method, const QVariantList &args, std::function<void(const QDBusMessage &)> then) {
    static bool reg = [] { qDBusRegisterMetaType<NmSettings>(); return true; }(); Q_UNUSED(reg)
    QDBusMessage m = QDBusMessage::createMethodCall(kNm, path, iface, method); m.setArguments(args);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 120000), ctx);      // puede pedir la contraseña del administrador
    QObject::connect(w, &QDBusPendingCallWatcher::finished, ctx, [w, then] { then(w->reply()); w->deleteLater(); });
}
void Passwords::loadWifi() {
    if (m_state != "abierta") return;
    if (!m_demo.isEmpty()) { m_wifi = {QVariantMap{{"id", "casa"}, {"title", "Casa"}, {"security", "WPA3"}, {"used", nowMs() - 3600000}}, QVariantMap{{"id", "oficina"}, {"title", "Oficina"}, {"security", "WPA2"}, {"used", nowMs() - 5 * 86400000LL}}}; emit wifiChanged(); return; }
    const int turn = m_turn;
    nm(this, "/org/freedesktop/NetworkManager/Settings", "org.freedesktop.NetworkManager.Settings", "ListConnections", {}, [this, turn](const QDBusMessage &r) {
        if (turn != m_turn) return;
        const auto paths = r.type() == QDBusMessage::ReplyMessage ? qdbus_cast<QList<QDBusObjectPath>>(r.arguments().value(0)) : QList<QDBusObjectPath>();
        auto left = std::make_shared<int>(paths.size()); auto out = std::make_shared<QVariantList>();
        if (paths.isEmpty()) { m_wifi.clear(); emit wifiChanged(); }
        for (const QDBusObjectPath &p : paths) nm(this, p.path(), kConn, "GetSettings", {}, [this, p, left, out, turn](const QDBusMessage &g) {
            const NmSettings s = g.type() == QDBusMessage::ReplyMessage ? qdbus_cast<NmSettings>(g.arguments().value(0)) : NmSettings();
            if (s.contains("802-11-wireless")) {
                const QString key = s.value("802-11-wireless-security").value("key-mgmt").toString(); const QVariantMap w = s.value("802-11-wireless");
                *out << QVariantMap{{"id", p.path()}, {"title", QString::fromUtf8(w.value("ssid").toByteArray())}, {"hidden", w.value("hidden").toBool()}, {"used", s.value("connection").value("timestamp").toLongLong() * 1000},
                                    {"security", key == "sae" ? "WPA3" : key == "wpa-psk" ? "WPA2" : key == "wpa-eap" ? "802.1X" : key == "none" ? "WEP" : ""}};
            }
            if (--*left == 0 && turn == m_turn) { m_wifi = *out; emit wifiChanged(); }
        });
    });
}
void Passwords::revealWifi(const QString &path) {
    if (m_state != "abierta") return;
    if (!m_demo.isEmpty()) { emit wifiSecret(path, "limon-verde-42", true); return; }
    const int turn = m_turn;
    nm(this, path, kConn, "GetSecrets", {QStringLiteral("802-11-wireless-security")}, [this, path, turn](const QDBusMessage &r) {
        if (turn != m_turn) return;
        const QVariantMap s = r.type() == QDBusMessage::ReplyMessage ? qdbus_cast<NmSettings>(r.arguments().value(0)).value("802-11-wireless-security") : QVariantMap();
        const QString p = s.contains("psk") ? s.value("psk").toString() : s.value("wep-key0").toString();
        emit wifiSecret(path, p, r.type() == QDBusMessage::ReplyMessage);
    });
}
QString Passwords::wifiQr(const QString &ssid, const QString &password, const QString &security, bool hidden) {
    const auto e = [](QString s) { for (const char c : {'\\', ';', ',', ':', '"'}) s.replace(QChar(c), QString('\\') + QChar(c)); return s; };
    return "WIFI:T:" + QString(password.isEmpty() ? "nopass" : security == "WEP" ? "WEP" : "WPA") + ";S:" + e(ssid) + ";" + (password.isEmpty() ? QString() : "P:" + e(password) + ";") + (hidden ? "H:true;" : "") + ";";
}

// ---- Traer y llevar ----------------------------------------------------------------------------
QList<QStringList> Passwords::parseCsv(const QString &text) {
    QList<QStringList> out; QStringList row; QString cell; bool in = false, any = false;
    const QString first = text.section('\n', 0, 0); const QChar sep = first.count(';') > first.count(',') ? ';' : ',';
    for (int i = text.startsWith(QChar(0xFEFF)) ? 1 : 0; i < text.size(); ++i) {
        const QChar c = text[i];
        if (in) { if (c != '"') cell += c; else if (i + 1 < text.size() && text[i + 1] == '"') { cell += '"'; ++i; } else in = false; }
        else if (c == '"') { in = true; any = true; }
        else if (c == sep) { row << cell; cell.clear(); any = true; }
        else if (c == '\n' || c == '\r') { if (any || !cell.isEmpty()) { row << cell; out << row; } row.clear(); cell.clear(); any = false; }
        else cell += c;
    }
    if (any || !cell.isEmpty()) { row << cell; out << row; }
    return out;
}
QList<QVariantMap> Passwords::readCsv(const QString &text) {
    const QList<QStringList> t = parseCsv(text); if (t.size() < 2) return {};
    static const QHash<QString, QString> names{{"title", "title"}, {"name", "title"}, {"account", "title"}, {"url", "url"}, {"urls", "url"}, {"website", "url"}, {"login_uri", "url"}, {"web site", "url"}, {"hostname", "url"},
        {"username", "user"}, {"user name", "user"}, {"login_username", "user"}, {"login name", "user"}, {"login", "user"}, {"user", "user"}, {"password", "password"}, {"login_password", "password"},
        {"notes", "notes"}, {"note", "notes"}, {"extra", "notes"}, {"comments", "notes"}, {"otpauth", "otp"}, {"totp", "otp"}, {"login_totp", "otp"}, {"otp", "otp"}, {"otpsecret", "otp"},
        {"título", "title"}, {"usuario", "user"}, {"nombre de usuario", "user"}, {"contraseña", "password"}, {"notas", "notes"}};
    QHash<QString, int> col; const QStringList head = t.first();
    for (int i = 0; i < head.size(); ++i) if (const QString n = names.value(head[i].trimmed().toLower()); !n.isEmpty() && !col.contains(n)) col.insert(n, i);
    QList<QVariantMap> out; if (!col.contains("password")) return out;
    for (int i = 1; i < t.size(); ++i) {
        const auto v = [&](const char *k) { return col.contains(k) ? t[i].value(col.value(k)) : QString(); };
        QVariantMap m; const QString url = v("url").section(',', 0, 0).trimmed(), h = host(url); QString title = v("title").trimmed();
        if (!h.isEmpty()) { if (const int at = title.lastIndexOf(" ("); at > 0 && title.endsWith(')')) title.truncate(at); if (host(title) == h) title.clear(); }      // «github.com (yo)» de Safari
        if (!title.isEmpty()) m.insert("title", title);
        if (!url.isEmpty()) m.insert("sites", QStringList{url});
        m.insert("user", v("user")); m.insert("password", v("password")); if (!v("notes").isEmpty()) m.insert("notes", v("notes"));
        if (const Otp o = Otp::parse(v("otp")); o.ok()) m.insert("otp", o.url());
        if (!v("password").isEmpty() || m.contains("otp")) out << m;
    }
    return out;
}
QString Passwords::writeCsv(const QList<QVariantMap> &items) {
    const auto q = [](QString s) { if (!s.contains(QChar(',')) && !s.contains('"') && !s.contains('\n')) return s; s.replace("\"", "\"\""); return '"' + s + '"'; };
    QString out = "Title,URL,Username,Password,Notes,OTPAuth\n";
    for (const QVariantMap &m : items) {
        const QString url = m.value("sites").toStringList().value(0); QString title = m.value("title").toString(); if (title.isEmpty()) title = host(url);
        out += QStringList{q(title), q(url), q(m.value("user").toString()), q(m.value("password").toString()), q(m.value("notes").toString()), q(m.value("otp").toString())}.join(',') + '\n';
    }
    return out;
}
void Passwords::chooseImport(const QString &title) { choose(this, request("open", title, QStandardPaths::DownloadLocation, {}, {"*.csv"}), [this](const QString &f) { importFrom(f); }); }
void Passwords::importFrom(const QString &path) {
    if (m_state != "abierta") return;
    QFile f(path); if (!f.open(QIODevice::ReadOnly) || f.size() > 32 * 1024 * 1024) { emit imported(0, 0, "ilegible"); return; }
    const QList<QVariantMap> l = readCsv(QString::fromUtf8(f.readAll()));
    if (l.isEmpty()) emit imported(0, 0, "sin-nada"); else { const int n = add(l); emit imported(n, l.size(), {}); }
}
bool Passwords::hasFirefox() { return !FirefoxData::profiles("logins.json").isEmpty(); }
void Passwords::importFirefox(const QString &master) {
    if (m_state != "abierta") return;
    const int turn = m_turn;
    run([this, master, turn] {
        QString error; const QStringList dirs = FirefoxData::profiles("logins.json"); QList<FirefoxData::Login> l; if (!dirs.isEmpty()) l = FirefoxData::logins(dirs.first(), master, &error);
        QList<QVariantMap> m; for (const FirefoxData::Login &x : std::as_const(l)) m << QVariantMap{{"sites", QStringList{x.url}}, {"user", x.user}, {"password", x.password}, {"created", x.created}, {"modified", x.modified}};
        QMetaObject::invokeMethod(this, [this, m, error, turn] { if (turn != m_turn) return; if (!error.isEmpty() || m.isEmpty()) emit imported(0, 0, error.isEmpty() ? "sin-nada" : error); else { const int n = add(m); emit imported(n, m.size(), {}); } });
    });
}
void Passwords::chooseExport(const QString &title, const QString &name) {
    choose(this, request("save", title, QStandardPaths::DocumentsLocation, name, {"*.csv"}), [this](const QString &path) {
        if (m_state != "abierta") { emit exported(false); return; }
        QList<QVariantMap> l; for (const QVariantMap &m : std::as_const(m_all)) if (!m.value("deleted").toLongLong()) l << m;
        QSaveFile f(path); bool ok = f.open(QIODevice::WriteOnly); if (ok) { f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner); f.write(writeCsv(l).toUtf8()); ok = f.commit(); }
        emit exported(ok);
    });
}

// ---- Iconos de las webs ------------------------------------------------------------------------
static QMutex g_iconLock; static QHash<QString, QImage> g_icons; static QSet<QString> g_iconsAsked;
QImage Passwords::siteIcon(const QString &h) { QMutexLocker l(&g_iconLock); return g_icons.value(h); }
void Passwords::loadIcons() {
    QStringList want; { QMutexLocker l(&g_iconLock); for (const QVariantMap &m : std::as_const(m_all)) if (const QString h = host(m.value("sites").toStringList().value(0)); !h.isEmpty() && !g_iconsAsked.contains(h)) { want << h; g_iconsAsked.insert(h); } }
    if (want.isEmpty() || !m_demo.isEmpty()) return;
    const int turn = m_turn;
    m_pool.start([this, want, turn] {
        const QHash<QString, QByteArray> got = FirefoxData::icons(want); bool any = false;
        for (auto i = got.begin(); i != got.end(); ++i) {
            QByteArray d = i.value(); QBuffer b(&d); b.open(QIODevice::ReadOnly); QImageReader r(&b); if (r.supportsOption(QImageIOHandler::ScaledSize) && r.format() == "svg") r.setScaledSize({128, 128});
            const QImage img = r.read(); if (img.width() >= 16) { QMutexLocker l(&g_iconLock); g_icons.insert(i.key(), img); any = true; }
        }
        if (any) QMetaObject::invokeMethod(this, [this, turn] { if (turn == m_turn && m_state == "abierta") rebuild(); });
    }, -1);                                                        // después de lo que haya que guardar
}
QImage SiteIconProvider::requestImage(const QString &id, QSize *size, const QSize &want) {
    QImage i = Passwords::siteIcon(id); if (!i.isNull() && want.isValid() && !want.isEmpty()) i = i.scaled(want, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    if (size) *size = i.size();
    return i;
}
