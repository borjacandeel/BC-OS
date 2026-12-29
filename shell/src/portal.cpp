#include "portal.h"
#include "pick.h"
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QMimeDatabase>
#include <QProcess>
#include <QTimer>
#include <QUrl>
#include <QDebug>
#include <csignal>
#include <sys/prctl.h>
#include <sys/xattr.h>

// a(sa(us)): [(nombre, [(0 = patrón | 1 = tipo MIME, texto)])]
struct PortalRule { uint type = 0; QString pattern; };
struct PortalFilter { QString name; QList<PortalRule> rules; };
// a(ssa(ss)s): opciones que añade la app (casillas y listas): identificador, texto, [(id, texto)] y lo elegido
struct PortalPair { QString id, text; };
struct PortalChoice { QString id, label; QList<PortalPair> options; QString value; };
Q_DECLARE_METATYPE(PortalPair)
Q_DECLARE_METATYPE(PortalChoice)
QDBusArgument &operator<<(QDBusArgument &a, const PortalPair &p) { a.beginStructure(); a << p.id << p.text; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, PortalPair &p) { a.beginStructure(); a >> p.id >> p.text; a.endStructure(); return a; }
QDBusArgument &operator<<(QDBusArgument &a, const PortalChoice &c) { a.beginStructure(); a << c.id << c.label << c.options << c.value; a.endStructure(); return a; }
const QDBusArgument &operator>>(const QDBusArgument &a, PortalChoice &c) { a.beginStructure(); a >> c.id >> c.label >> c.options >> c.value; a.endStructure(); return a; }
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
    qDBusRegisterMetaType<PortalPair>();
    qDBusRegisterMetaType<QList<PortalPair>>();
    qDBusRegisterMetaType<PortalChoice>();
    qDBusRegisterMetaType<QList<PortalChoice>>();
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
    const QVariant cv = o.value("choices");
    QJsonArray ca;
    for (const PortalChoice &c : cv.canConvert<QDBusArgument>() ? qdbus_cast<QList<PortalChoice>>(cv.value<QDBusArgument>()) : cv.value<QList<PortalChoice>>()) {
        QJsonArray oa;
        for (const PortalPair &p : c.options) oa.append(QJsonObject{{"id", p.id}, {"label", p.text}});
        ca.append(QJsonObject{{"id", c.id}, {"label", c.label}, {"options", oa}, {"value", !c.value.isEmpty() ? c.value : c.options.isEmpty() ? QStringLiteral("false") : c.options.first().id}});
    }
    if (!ca.isEmpty()) j["choices"] = ca;
    return j;
}

// Los colores que se han elegido al guardar: el archivo lo escribe la app después, así que se le ponen cuando ya está en
// el disco y ha dejado de cambiar (muchas escriben otro al lado y lo cambian por el de antes, y se perderían)
static void tagLater(QObject *who, const QStringList &uris, const QStringList &tags) {
    if (tags.isEmpty() || uris.isEmpty()) return;
    const QString path = QUrl(uris.first()).toLocalFile();
    const QDateTime asked = QDateTime::currentDateTime().addSecs(-2);
    auto *t = new QTimer(who);
    t->setInterval(500);
    QObject::connect(t, &QTimer::timeout, who, [t, path, tags, asked, n = 0, was = QPair<qint64, QDateTime>()]() mutable {
        const QFileInfo f(path);
        const QPair<qint64, QDateTime> now(f.size(), f.lastModified());
        const bool ready = f.exists() && f.lastModified() >= asked && now == was;
        was = now;
        if (ready) {
            const QByteArray v = tags.join(',').toUtf8();
            setxattr(QFile::encodeName(path).constData(), "user.xdg.tags", v.constData(), size_t(v.size()), 0);      // las de Archivos
        }
        if (ready || ++n > 240) t->deleteLater();
    });
    t->start();
}

void PortalRequest::Close() { m_p->kill(); }

void FileChooserPortal::run(bool save, const QString &handle, const QString &title, const QVariantMap &options, const QDBusMessage &msg) {
    registerTypes();
    msg.setDelayedReply(true);
    const QJsonObject req = requestJson(save, title, options);
    const QList<PortalFilter> fl = filtersOf(options.value("filters"));
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    p->setChildProcessModifier([] { ::prctl(PR_SET_PDEATHSIG, SIGTERM); });      // sin este servicio nadie recogería lo elegido: se va con él
    QDBusConnection::sessionBus().registerObject(handle, new PortalRequest(p, p), QDBusConnection::ExportAllSlots);      // se quita solo con el proceso
    const auto done = [this, p, msg, fl](bool ran, int code) {
        // Salida del panel: una URI file:// por línea y, si los hay, «filter:<formato>», «tags:<colores>» y «choice:<id>\t<valor>»
        QStringList uris, tags;
        QList<PortalPair> choices;
        QString filterName;
        for (const QByteArray &line : p->readAllStandardOutput().split('\n')) {
            const QString l = QString::fromUtf8(line).trimmed();
            if (l.startsWith("filter:")) filterName = l.mid(7);
            else if (l.startsWith("tags:")) tags = l.mid(5).split(',', Qt::SkipEmptyParts);
            else if (l.startsWith("choice:")) choices << PortalPair{l.mid(7).section('\t', 0, 0), l.section('\t', 1)};
            else if (l.startsWith("file://")) uris << l;
        }
        const uint r = answer(ran, code, !uris.isEmpty());
        QVariantMap res;
        if (r == 0) {
            res["uris"] = uris;
            for (const PortalFilter &f : fl)
                if (f.name == filterName) { res["current_filter"] = QVariant::fromValue(f); break; }
            if (!choices.isEmpty()) res["choices"] = QVariant::fromValue(choices);
            tagLater(this, uris, tags);
        } else if (r == 2) qWarning() << "[portal] el panel no se ha podido abrir:" << p->errorString() << code;
        QDBusConnection::sessionBus().send(msg.createReply(QVariantList{r, res}));
        p->deleteLater();
    };
    connect(p, &QProcess::finished, this, [done](int code, QProcess::ExitStatus st) { done(st == QProcess::NormalExit, code); });
    connect(p, &QProcess::errorOccurred, this, [done](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) done(false, 0); });
    p->start(Pick::program(),
             {"--app", "chooser", "--open", QString::fromUtf8(QJsonDocument(req).toJson(QJsonDocument::Compact))});
}

uint FileChooserPortal::OpenFile(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title,
                                 const QVariantMap &options, const QDBusMessage &msg, QVariantMap &) {
    run(false, handle.path(), title, options, msg);
    return 0;
}

uint FileChooserPortal::SaveFile(const QDBusObjectPath &handle, const QString &, const QString &, const QString &title,
                                 const QVariantMap &options, const QDBusMessage &msg, QVariantMap &) {
    run(true, handle.path(), title, options, msg);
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
