#include "pointer.h"
#include "proc.h"
#include <QBuffer>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QCursor>
#include <QPixmap>
#include <QRegularExpression>
#include <QSaveFile>
#include <QScreen>
#include <QSettings>
#include <QtEndian>

static QString systemTheme() {
    const QString own = qEnvironmentVariable("BC_PUNTEROS");
    return own.isEmpty() ? QStringLiteral("/usr/share/icons/BC-cursors") : own;
}
static QString configFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/bc/puntero"; }
static QString cleanColor(const QString &c) { static const QRegularExpression ok("^#[0-9A-Fa-f]{6}$"); return ok.match(c).hasMatch() ? c.toUpper() : QString(); }

Pointer::Pointer(QObject *parent) : QObject(parent) {
    QSettings s("BC-OS", "bc-shell");
    m_size = qBound(24, s.value("punteroTamano", 24).toInt(), 96); m_fill = cleanColor(s.value("punteroRelleno").toString()); m_outline = cleanColor(s.value("punteroContorno").toString());
}
void Pointer::changedNow() {
    QSettings s("BC-OS", "bc-shell");
    s.setValue("punteroTamano", m_size); s.setValue("punteroRelleno", m_fill); s.setValue("punteroContorno", m_outline);
    emit changed(); apply();
}
void Pointer::setSize(int v) { v = qBound(24, v, 96); if (v != m_size) { m_size = v; changedNow(); } }
void Pointer::setFill(const QString &c) { const QString v = cleanColor(c) == "#000000" ? QString() : cleanColor(c); if (v != m_fill) { m_fill = v; changedNow(); } }
void Pointer::setOutline(const QString &c) { const QString v = cleanColor(c) == "#FFFFFF" ? QString() : cleanColor(c); if (v != m_outline) { m_outline = v; changedNow(); } }
void Pointer::reset() { if (!custom()) return; m_size = 24; m_fill.clear(); m_outline.clear(); changedNow(); }

QString Pointer::current(int *size) {
    QFile f(configFile());
    const QStringList l = f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed().split(' ') : QStringList();
    if (size) *size = l.size() > 1 ? qBound(16, l[1].toInt(), 192) : 24;
    return l.value(0).isEmpty() ? QStringLiteral("BC-cursors") : l[0];
}
QString Pointer::themeName(int size, const QString &fill, const QString &outline) {
    if (fill.isEmpty() && outline.isEmpty() && size <= 48) return QStringLiteral("BC-cursors");
    // Los colores y el tamaño van en el nombre: el escritorio solo vuelve a leer un tema si cambia de nombre
    return QString("BC-puntero-%1-%2-%3").arg(fill.isEmpty() ? "000000" : fill.mid(1), outline.isEmpty() ? "FFFFFF" : outline.mid(1)).arg(size);
}
// En las flechas el relleno es negro y el contorno blanco; en las manos (guante blanco), al revés
QString Pointer::recolor(QString svg, const QString &name, const QString &fill, const QString &outline) {
    static const QStringList hands{"pointer", "openhand", "dnd-move", "dnd-no-drop"};
    const bool hand = hands.contains(name);
    const QString body = hand ? "#FFFFFF" : "#000000", edge = hand ? "#000000" : "#FFFFFF";
    svg.replace(body, "\x01", Qt::CaseInsensitive); svg.replace(edge, "\x02", Qt::CaseInsensitive);
    svg.replace("\x01", fill.isEmpty() ? body : fill); svg.replace("\x02", outline.isEmpty() ? edge : outline);
    return svg;
}
static QImage raster(const QByteArray &svg, int px) {
    QBuffer b; b.setData(svg); b.open(QIODevice::ReadOnly);
    QImageReader r(&b, "svg"); r.setScaledSize(QSize(px, px));
    return r.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
}
static QByteArray readAll(const QString &p) { QFile f(p); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }

bool Pointer::build(const QString &from, const QString &to, int size, const QString &fill, const QString &outline) {
    // Tamaños: el elegido, los de las pantallas con escala y los de «agitar para localizarlo»
    QList<int> sizes{size, size * 5 / 4, size * 3 / 2, size * 2, size * 3, size * 4};
    for (int &z : sizes) z = qMin(z, 192);
    sizes.erase(std::unique(sizes.begin(), sizes.end()), sizes.end());
    const QJsonObject hot = QJsonDocument::fromJson(readAll(from + "/svg/puntos.json")).object();
    if (hot.isEmpty()) return false;
    const QString tmp = to + ".nuevo";
    QDir(tmp).removeRecursively();
    if (!QDir().mkpath(tmp + "/cursors")) return false;
    const auto dots = QDir(from + "/cursors").entryInfoList(QDir::Files | QDir::System | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo &i : dots) {
        const QString name = i.fileName(), out = tmp + "/cursors/" + name;
        if (i.isSymLink()) { QFile::link(QFileInfo(i.symLinkTarget()).fileName(), out); continue; }
        QStringList frames{name};
        if (name == "progress") { frames = QDir(from + "/svg").entryList({"progreso-*.svg"}, QDir::Files, QDir::Name); for (QString &f : frames) f.chop(4); }
        const QJsonArray h = hot.value(name == "progress" ? "progreso" : name).toArray();
        if (h.size() != 2) { QFile::copy(i.filePath(), out); continue; }      // la rueda de espera, tal cual
        QList<QByteArray> svg; for (const QString &f : frames) svg << recolor(QString::fromUtf8(readAll(from + "/svg/" + f + ".svg")), f, fill, outline).toUtf8();
        QByteArray toc, data; const int n = int(sizes.size() * svg.size());
        auto put = [](QByteArray &b, quint32 v) { v = qToLittleEndian(v); b.append(reinterpret_cast<const char *>(&v), 4); };
        for (int z : sizes) {
            const int px = z * 4 / 3; const double k = px / 32.0;
            for (const QByteArray &s : svg) {
                const QImage im = raster(s, px); if (im.isNull()) return false;
                put(toc, 0xFFFD0002); put(toc, z); put(toc, 16 + 12 * n + data.size());
                for (quint32 v : {36u, 0xFFFD0002u, quint32(z), 1u, quint32(px), quint32(px), quint32(qRound(h[0].toDouble() * k)), quint32(qRound(h[1].toDouble() * k)), svg.size() > 1 ? 40u : 0u}) put(data, v);
                for (int y = 0; y < px; ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(im.constScanLine(y)); for (int x = 0; x < px; ++x) put(data, l[x]); }
            }
        }
        QByteArray head("Xcur"); put(head, 16); put(head, 0x10000); put(head, n);
        QFile f(out); if (!f.open(QIODevice::WriteOnly) || f.write(head + toc + data) < 0) return false;
    }
    QFile t(tmp + "/index.theme"); if (!t.open(QIODevice::WriteOnly)) return false;
    t.write("[Icon Theme]\nName=BC OS (a tu gusto)\nInherits=BC-cursors\n"); t.close();
    QDir(to).removeRecursively();
    return QDir().rename(tmp, to);
}
void Pointer::apply() {
    // Un cambio cada vez; con el deslizador en marcha solo cuenta el último
    if (m_busy) { m_again = true; return; }
    m_busy = true;
    const int size = m_size; const QString fill = m_fill, outline = m_outline, name = themeName(size, fill, outline);
    const QString icons = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/icons", from = systemTheme();
    QPointer<Pointer> me(this);
    QThreadPool::globalInstance()->start([me, size, fill, outline, name, icons, from] {
        QString theme = name;
        if (name != "BC-cursors" && !QFileInfo::exists(icons + "/" + name + "/index.theme") && !build(from, icons + "/" + name, size, fill, outline)) theme = "BC-cursors";
        QDir().mkpath(QFileInfo(configFile()).path());
        QSaveFile c(configFile()); if (c.open(QIODevice::WriteOnly)) { c.write(QString("%1 %2\n").arg(theme).arg(size).toUtf8()); c.commit(); }
        QMetaObject::invokeMethod(QCoreApplication::instance(), [me, theme, size, icons] {
            if (!me) return;
            if (!qEnvironmentVariableIsEmpty("HYPRLAND_INSTANCE_SIGNATURE")) Proc::run(me, "hyprctl", {"setcursor", theme, QString::number(size)}, [](int, const QString &, const QString &) {});
            else if (!qEnvironmentVariableIsEmpty("SWAYSOCK")) Proc::run(me, "swaymsg", {"seat", "*", "xcursor_theme", theme, QString::number(size)}, [](int, const QString &, const QString &) {});
            // Apps GTK (Firefox…)
            Proc::run(me, "gsettings", {"set", "org.gnome.desktop.interface", "cursor-size", QString::number(size)}, [](int, const QString &, const QString &) {});
            Proc::run(me, "gsettings", {"set", "org.gnome.desktop.interface", "cursor-theme", theme}, [me, theme, icons](int, const QString &, const QString &) {
                // Ya nadie usa los anteriores
                const auto old = QDir(icons).entryList({"BC-puntero-*"}, QDir::Dirs); for (const QString &d : old) if (d != theme) QDir(icons + "/" + d).removeRecursively();
                if (!me) return;
                me->m_busy = false; if (me->m_again) { me->m_again = false; me->apply(); }
            });
        }, Qt::QueuedConnection);
    });
}
QString Pointer::image(const QString &name) const {
    const QString s = recolor(QString::fromUtf8(readAll(systemTheme() + "/svg/" + name + ".svg")), name, m_fill, m_outline);
    return s.isEmpty() ? QString() : "data:image/svg+xml;base64," + QString::fromLatin1(s.toUtf8().toBase64());
}
void Pointer::show(const QString &name) {
    if (name == m_shown) return;
    if (!m_shown.isEmpty()) QGuiApplication::restoreOverrideCursor();
    m_shown.clear();
    if (name.isEmpty()) return;
    const QByteArray svg = recolor(QString::fromUtf8(readAll(systemTheme() + "/svg/" + name + ".svg")), name, m_fill, m_outline).toUtf8();
    const QJsonArray h = QJsonDocument::fromJson(readAll(systemTheme() + "/svg/puntos.json")).object().value(name).toArray();
    if (svg.isEmpty() || h.size() != 2) return;
    const qreal dpr = qGuiApp->devicePixelRatio(); const int px = m_size * 4 / 3;
    QPixmap pm = QPixmap::fromImage(raster(svg, qRound(px * dpr))); pm.setDevicePixelRatio(dpr);
    QGuiApplication::setOverrideCursor(QCursor(pm, qRound(h[0].toDouble() * px / 32), qRound(h[1].toDouble() * px / 32)));
    m_shown = name;
}
