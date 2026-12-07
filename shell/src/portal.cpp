#include "portal.h"
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QProcess>
#include <QUrl>
#include <QDebug>

// a(sa(us)): [(nombre, [(0 = patrón | 1 = tipo MIME, texto)])]
struct PortalRule { uint type = 0; QString pattern; };
struct PortalFilter { QString name; QList<PortalRule> rules; };
Q_DECLARE_METATYPE(PortalRule)
Q_DECLARE_METATYPE(PortalFilter)
QDBusArgument &operator<<(QDBusArgument &a, const PortalRule &r) { a.beginStructure(); a << r.type << r.pattern; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, PortalRule &r) { a.beginStructure(); a >> r.type >> r.pattern; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const PortalFilter &f) { a.beginStructure(); a << f.name << f.rules; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, PortalFilter &f) { a.beginStructure(); a >> f.name >> f.rules; a.endStructure(); return a; }

namespace {
void registerTypes() {
    static bool done = false;
    if (done) return;
    done = true;
    qDBusRegisterMetaType<PortalRule>();
    qDBusRegisterMetaType<QList<PortalRule>>();
    qDBusRegisterMetaType<PortalFilter>();
    qDBusRegisterMetaType<QList<PortalFilter>>();
}

QStringList globsOf(const PortalFilter &f) {
    static QMimeDatabase db;
    QStringList out;
    for (const PortalRule &r : f.rules) {
        if (r.type == 0) out << r.pattern;
        else { const QStringList g = db.mimeTypeForName(r.pattern).globPatterns(); out << (g.isEmpty() ? QStringList{"*"} : g); }
    }
    return out;
}

QList<PortalFilter> filtersOf(const QVariant &v) {
    if (v.canConvert<QDBusArgument>()) return qdbus_cast<QList<PortalFilter>>(v.value<QDBusArgument>());
    return v.value<QList<PortalFilter>>();
}

// «ay» terminado en NUL (rutas en bytes)
QString bytesPath(const QVariant &v) {
    QByteArray b = v.canConvert<QDBusArgument>() ? qdbus_cast<QByteArray>(v.value<QDBusArgument>()) : v.toByteArray();
    while (b.endsWith('\0')) b.chop(1);
    return QString::fromLocal8Bit(b);
}
}  // namespace

QJsonObject FileChooserPortal::requestJson(bool save, const QString &title, const QVariantMap &o) {
    QJsonObject j;
    j["mode"] = save ? "save" : "open";
    j["title"] = title;
    j["accept"] = o.value("accept_label").toString().remove('_');   // «_Abrir» (mnemónico GTK) → «Abrir»
    j["multiple"] = o.value("multiple").toBool();
    j["directory"] = o.value("directory").toBool();
    j["name"] = o.value("current_name").toString();
    QString folder = bytesPath(o.value("current_folder"));
    const QString file = bytesPath(o.value("current_file"));
    if (!file.isEmpty()) {   // Guardar un archivo que ya existe: su carpeta y su nombre
        const int s = file.lastIndexOf('/');
        if (folder.isEmpty()) folder = file.left(qMax(1, s));
        if (j["name"].toString().isEmpty()) j["name"] = file.mid(s + 1);
    }
    j["folder"] = folder;
    registerTypes();
    QJsonArray fa;
    const QList<PortalFilter> fl = filtersOf(o.value("filters"));
    int current = -1;
    QString curName;
    if (o.contains("current_filter")) {
        const QVariant cv = o.value("current_filter");
        curName = cv.canConvert<QDBusArgument>() ? qdbus_cast<PortalFilter>(cv.value<QDBusArgument>()).name : cv.value<PortalFilter>().name;
    }
    for (int i = 0; i < fl.size(); ++i) {
        fa.append(QJsonObject{{"name", fl[i].name}, {"globs", QJsonArray::fromStringList(globsOf(fl[i]))}});
        if (!curName.isEmpty() && fl[i].name == curName) current = i;
    }
    j["filters"] = fa;
    j["current"] = qMax(0, current);
    return j;
}

void FileChooserPortal::run(bool save, const QString &title, const QVariantMap &options, const QDBusMessage &msg) {
    registerTypes();
    msg.setDelayedReply(true);
    const QJsonObject req = requestJson(save, title, options);
    const QList<PortalFilter> fl = filtersOf(options.value("filters"));
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(p, &QProcess::finished, this, [p, msg, fl](int code, QProcess::ExitStatus st) {
        // Salida del panel: una URI file:// por línea y, si se eligió formato, «filter:<nombre>»
        QStringList uris;
        QString filterName;
        for (const QByteArray &line : p->readAllStandardOutput().split('\n')) {
            const QString l = QString::fromUtf8(line).trimmed();
            if (l.startsWith("filter:")) filterName = l.mid(7);
            else if (l.startsWith("file://")) uris << l;
        }
        const bool ok = st == QProcess::NormalExit && code == 0 && !uris.isEmpty();
        QVariantMap res;
        if (ok) {
            res["uris"] = uris;
            for (const PortalFilter &f : fl)
                if (f.name == filterName) { res["current_filter"] = QVariant::fromValue(f); break; }
        }
        QDBusConnection::sessionBus().send(msg.createReply(QVariantList{ok ? 0u : 1u, res}));
        p->deleteLater();
    });
    p->start(QCoreApplication::applicationFilePath(),
             {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}

uint FileChooserPortal::OpenFile(const QDBusObjectPath &, const QString &, const QString &, const QString &title,
                                 const QVariantMap &options, const QDBusMessage &msg, QVariantMap &) {
    run(false, title, options, msg);
    return 0;
}

uint FileChooserPortal::SaveFile(const QDBusObjectPath &, const QString &, const QString &, const QString &title,
                                 const QVariantMap &options, const QDBusMessage &msg, QVariantMap &) {
    run(true, title, options, msg);
    return 0;
}

int runPortal(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    app.setApplicationName("bc-portal");
    registerTypes();
    qRegisterMetaType<QDBusObjectPath>();
    FileChooserPortal chooser;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.registerObject("/org/freedesktop/portal/desktop", &chooser,
                            QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllProperties)) {
        qCritical() << "[portal] no se pudo publicar el objeto";
        return 1;
    }
    if (!bus.registerService("org.freedesktop.impl.portal.desktop.bc")) {
        qCritical() << "[portal] el servicio ya está en marcha";
        return 1;
    }
    return app.exec();
}
