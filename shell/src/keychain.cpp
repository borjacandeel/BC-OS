#include "keychain.h"
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QEventLoop>
#include <QPointer>
#include <QCoreApplication>
#include <QThreadPool>
#include <QTimer>

struct Secret { QDBusObjectPath session; QByteArray params, value; QString type; };
Q_DECLARE_METATYPE(Secret)
static QDBusArgument &operator<<(QDBusArgument &a, const Secret &s) { a.beginStructure(); a << s.session << s.params << s.value << s.type; a.endStructure(); return a; }
static const QDBusArgument &operator>>(const QDBusArgument &a, Secret &s) { a.beginStructure(); a >> s.session >> s.params >> s.value >> s.type; a.endStructure(); return a; }

static const QString kS = QStringLiteral("org.freedesktop.secrets"), kP = QStringLiteral("/org/freedesktop/secrets"), kI = QStringLiteral("org.freedesktop.Secret.");
static QDBusMessage call(const QString &path, const QString &iface, const QString &method, const QVariantList &args, int ms = 20000) {
    QDBusMessage m = QDBusMessage::createMethodCall(kS, path, kI + iface, method); m.setArguments(args);
    return QDBusConnection::sessionBus().call(m, QDBus::Block, ms);
}
// Espera a que el usuario responda en la ventana del llavero
class Waiter : public QObject {
    Q_OBJECT
public:
    QEventLoop loop; bool dismissed = true; QVariant result;
public slots:
    void done(bool no, const QDBusVariant &r) { dismissed = no; result = r.variant(); loop.quit(); }
};
static bool prompt(const QString &path, QVariant *result = nullptr) {
    if (path.isEmpty() || path == "/") return true;
    Waiter w; QDBusConnection::sessionBus().connect(kS, path, kI + "Prompt", "Completed", &w, SLOT(done(bool, QDBusVariant)));
    if (call(path, "Prompt", "Prompt", {QString()}).type() == QDBusMessage::ErrorMessage) return false;
    QTimer::singleShot(180000, &w.loop, &QEventLoop::quit); w.loop.exec();
    if (result) *result = w.result;
    return !w.dismissed;
}
static void fail(QString *e, const QString &t) { if (e) *e = t; }
static QString session(QString *error) {
    static bool reg = [] { qDBusRegisterMetaType<Secret>(); qDBusRegisterMetaType<QMap<QString, QString>>(); return true; }(); Q_UNUSED(reg)
    const QDBusMessage r = call(kP, "Service", "OpenSession", {QStringLiteral("plain"), QVariant::fromValue(QDBusVariant(QString()))});
    if (r.type() == QDBusMessage::ErrorMessage || r.arguments().size() < 2) { fail(error, "sin-llavero"); return {}; }
    return r.arguments().at(1).value<QDBusObjectPath>().path();
}
static bool unlock(const QList<QDBusObjectPath> &p, QString *error) {
    if (p.isEmpty()) return true;
    const QDBusMessage r = call(kP, "Service", "Unlock", {QVariant::fromValue(p)});
    if (r.type() == QDBusMessage::ErrorMessage || r.arguments().size() < 2) { fail(error, "sin-llavero"); return false; }
    const QString ask = r.arguments().at(1).value<QDBusObjectPath>().path();
    if (ask.size() > 1 && qEnvironmentVariableIsSet("BC_SIN_PREGUNTAR")) { fail(error, "llavero-cerrado"); return false; }      // en segundo plano no salta ninguna ventana
    if (!prompt(ask)) { fail(error, "llavero-cerrado"); return false; }
    return true;
}
static QList<QDBusObjectPath> find(const Keychain::Attrs &a, QString *error) {
    const QDBusMessage r = call(kP, "Service", "SearchItems", {QVariant::fromValue(a)});
    if (r.type() == QDBusMessage::ErrorMessage || r.arguments().size() < 2) { fail(error, "sin-llavero"); return {}; }
    QList<QDBusObjectPath> open = qdbus_cast<QList<QDBusObjectPath>>(r.arguments().at(0)); const auto locked = qdbus_cast<QList<QDBusObjectPath>>(r.arguments().at(1));
    if (open.isEmpty() && !locked.isEmpty() && unlock(locked, error)) return locked;
    return open;
}
// El llavero «login» se crea y se abre con la contraseña de inicio; si no hay ninguno, el servicio lo crea al pedirlo
static QString collection(QString *error) {
    QDBusMessage r = call(kP, "Service", "ReadAlias", {QStringLiteral("default")}); QString p = r.arguments().value(0).value<QDBusObjectPath>().path();
    if (p.isEmpty() || p == "/") {
        r = call(kP, "Service", "CreateCollection", {QVariantMap{{"org.freedesktop.Secret.Collection.Label", QStringLiteral("Login")}}, QStringLiteral("default")});
        if (r.type() == QDBusMessage::ErrorMessage) { fail(error, "sin-llavero"); return {}; }
        p = r.arguments().value(0).value<QDBusObjectPath>().path();
        if (p.isEmpty() || p == "/") { QVariant made; if (!prompt(r.arguments().value(1).value<QDBusObjectPath>().path(), &made)) { fail(error, "llavero-cerrado"); return {}; } p = made.value<QDBusObjectPath>().path(); }
    }
    return unlock({QDBusObjectPath(p)}, error) ? p : QString();
}
QString Keychain::read(const Attrs &a, QString *error) {
    const QString s = session(error); if (s.isEmpty()) return {};
    for (const QDBusObjectPath &i : find(a, error)) {
        const QDBusMessage r = call(i.path(), "Item", "GetSecret", {QVariant::fromValue(QDBusObjectPath(s))});
        if (r.type() != QDBusMessage::ErrorMessage && !r.arguments().isEmpty()) return QString::fromUtf8(qdbus_cast<Secret>(r.arguments().at(0)).value);
    }
    return {};
}
void Keychain::ask(QObject *who, const Attrs &a, std::function<void(const QString &)> done) {
    QPointer<QObject> w(who);
    QThreadPool::globalInstance()->start([w, a, done] {
        const QString v = read(a);
        QMetaObject::invokeMethod(qApp, [w, v, done] { if (w) done(v); }, Qt::QueuedConnection);
    });
}
void Keychain::keep(const QString &label, const Attrs &a, const QString &secret) {
    QThreadPool::globalInstance()->start([label, a, secret] { write(label, a, secret); });
}
bool Keychain::write(const QString &label, const Attrs &a, const QString &secret, QString *error) {
    const QString s = session(error); if (s.isEmpty()) return false;
    const QString c = collection(error); if (c.isEmpty()) return false;
    const Secret x{QDBusObjectPath(s), {}, secret.toUtf8(), QStringLiteral("text/plain; charset=utf8")};
    QVariantMap props{{"org.freedesktop.Secret.Item.Label", label}, {"org.freedesktop.Secret.Item.Attributes", QVariant::fromValue(a)}};
    const QDBusMessage r = call(c, "Collection", "CreateItem", {props, QVariant::fromValue(x), true});
    if (r.type() == QDBusMessage::ErrorMessage) { fail(error, r.errorMessage()); return false; }
    return prompt(r.arguments().value(1).value<QDBusObjectPath>().path());
}
QStringList Keychain::readAll(const Attrs &a, QString *error) {
    const QString s = session(error); if (s.isEmpty()) return {};
    const QDBusMessage r = call(kP, "Service", "SearchItems", {QVariant::fromValue(a)});
    if (r.type() == QDBusMessage::ErrorMessage || r.arguments().size() < 2) { fail(error, "sin-llavero"); return {}; }
    QList<QDBusObjectPath> items = qdbus_cast<QList<QDBusObjectPath>>(r.arguments().at(0)); const auto locked = qdbus_cast<QList<QDBusObjectPath>>(r.arguments().at(1));
    if (!locked.isEmpty()) { if (!unlock(locked, error)) return {}; items += locked; }
    if (items.isEmpty()) return {};
    const QDBusMessage g = call(kP, "Service", "GetSecrets", {QVariant::fromValue(items), QVariant::fromValue(QDBusObjectPath(s))});
    if (g.type() == QDBusMessage::ErrorMessage || g.arguments().isEmpty()) { fail(error, "sin-llavero"); return {}; }
    QStringList out; const QDBusArgument m = g.arguments().at(0).value<QDBusArgument>();
    m.beginMap();
    while (!m.atEnd()) { QDBusObjectPath p; Secret x; m.beginMapEntry(); m >> p >> x; m.endMapEntry(); out << QString::fromUtf8(x.value); }
    m.endMap();
    return out;
}
bool Keychain::remove(const Attrs &a, QString *error) {
    const QString s = session(error); if (s.isEmpty()) return false;
    for (const QDBusObjectPath &i : find(a, error)) { const QDBusMessage r = call(i.path(), "Item", "Delete", {}); if (r.type() == QDBusMessage::ErrorMessage) return false; prompt(r.arguments().value(0).value<QDBusObjectPath>().path()); }
    return true;
}
#include "keychain.moc"
