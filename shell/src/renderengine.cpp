#include <QElapsedTimer>
#include <QScreen>
#include <QAnimationDriver>
#include <cmath>
#include "renderengine.h"
#include <QTime>
#include <QGuiApplication>
#include <QEvent>
#include <QTimer>
#include <cstdio>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QStandardPaths>
#include <QThread>

// Reloj común para saber cuándo se dibujó cada ventana por última vez
static const QElapsedTimer s_clock = [] { QElapsedTimer t; t.start(); return t; }();

static const char *kService = "org.bcos.Hardware";
static const char *kPath = "/org/bcos/Hardware";
static const char *kIface = "org.bcos.Hardware1";

QString RenderEngine::s_backend = QStringLiteral("opengl");
QAtomicInt RenderEngine::s_blurPx(22);
QAtomicInt RenderEngine::s_lens(0);

const QStringList &RenderEngine::tiers() {
    static const QStringList t{QStringLiteral("minimo"), QStringLiteral("eficiente"), QStringLiteral("equilibrado"),
                               QStringLiteral("alto"), QStringLiteral("ultra")};
    return t;
}

static QString xdg(const char *var, const char *fallback) {
    const QString v = qEnvironmentVariable(var);
    return v.isEmpty() ? QDir::homePath() + QLatin1Char('/') + QLatin1String(fallback) : v;
}
QString RenderEngine::cachePath() { return xdg("XDG_CACHE_HOME", ".cache") + QStringLiteral("/bc/render-profile.json"); }
QString RenderEngine::qualityPath() { return xdg("XDG_CONFIG_HOME", ".config") + QStringLiteral("/bc/calidad"); }

static bool hasRenderNode() {
    const QString root = qEnvironmentVariable("BC_HW_ROOT", QStringLiteral("/"));
    return !QDir(root + QStringLiteral("/dev/dri")).entryList({QStringLiteral("renderD*")}, QDir::System | QDir::Files | QDir::AllEntries).isEmpty();
}
static bool hasVulkanIcd() {
    for (const char *d : {"/usr/share/vulkan/icd.d", "/etc/vulkan/icd.d"})
        if (!QDir(QLatin1String(d)).entryList({QStringLiteral("*.json")}, QDir::Files).isEmpty()) return true;
    return false;
}

QString RenderEngine::configureBackend() {
    // Petición: BC_RENDER_BACKEND > QT_QUICK_BACKEND de la sesión > perfil de BC Core en caché > automático
    QString want = qEnvironmentVariable("BC_RENDER_BACKEND").trimmed().toLower();
    const QString qtb = qEnvironmentVariable("QT_QUICK_BACKEND");
    if (want.isEmpty() && (qtb == QLatin1String("software") || qtb == QLatin1String("softwarecontext"))) want = QStringLiteral("software");
    QJsonObject cached;
    {
        QFile f(cachePath());
        if (f.open(QIODevice::ReadOnly)) cached = QJsonDocument::fromJson(f.readAll()).object();
    }
    if (want.isEmpty()) want = cached.value(QLatin1String("parametros")).toObject().value(QLatin1String("backend")).toString();
    if (want.isEmpty()) want = QStringLiteral("auto");
    // Cadena de reserva: vulkan → opengl → software, según lo que haya de verdad
    const QString platform = qEnvironmentVariable("QT_QPA_PLATFORM");
    const bool offscreen = platform.startsWith(QLatin1String("offscreen")) || platform.startsWith(QLatin1String("minimal"));
    // BC_RENDER_FORCE=1: usar el backend pedido aunque no haya nodo de render (diagnóstico y pruebas con llvmpipe)
    const bool gpu = (hasRenderNode() || qEnvironmentVariable("BC_RENDER_FORCE") == QLatin1String("1")) && !offscreen;
    QString b = want;
    if (b == QLatin1String("auto")) b = gpu ? QStringLiteral("opengl") : QStringLiteral("software");
    if (b == QLatin1String("vulkan") && !(gpu && hasVulkanIcd())) b = QStringLiteral("opengl");
    if ((b == QLatin1String("opengl") || b == QLatin1String("rhi")) && !gpu) b = QStringLiteral("software");
    if (b != QLatin1String("vulkan") && b != QLatin1String("opengl") && b != QLatin1String("software")) b = gpu ? QStringLiteral("opengl") : QStringLiteral("software");
    if (b == QLatin1String("vulkan")) QQuickWindow::setGraphicsApi(QSGRendererInterface::Vulkan);
    else if (b == QLatin1String("opengl")) {
        QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
        // El panel tiene muchas superficies (barra, Dock, widgets, capas emergentes…): con el bucle «threaded» de Qt
        // cada una lleva su hilo, su contexto OpenGL y sus búferes. En un equipo real con nouveau eran 25 hilos y
        // 456 MB. Con GPU lenta (nouveau) o nivel bajo, bucle «basic»: un solo contexto compartido por todas.
        const QJsonArray g = cached.value(QLatin1String("gpus")).toArray();
        const bool nouveau = !g.isEmpty() && g.first().toObject().value(QLatin1String("controlador")).toString() == QLatin1String("nouveau");
        // (solo con nouveau: con «basic» las animaciones de Qt van por temporizador, no al ritmo del monitor, y a 120/144 Hz
        // se notaban a saltos; con «threaded» cada ventana anima sincronizada con el refresco real de la pantalla)
        if (!qEnvironmentVariableIsSet("QSG_RENDER_LOOP") && nouveau)
            qputenv("QSG_RENDER_LOOP", "basic");
    }
    else {
        QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);
        // Las ventanas hijas y procesos que lancen lo heredan; el resto del código lo consulta así
        qputenv("QT_QUICK_BACKEND", "software");
    }
    s_backend = b;
    return b;
}

static QString compositorNow() {
    if (qEnvironmentVariable("BC_COMPOSITOR") == QLatin1String("hyprland") || qEnvironmentVariableIsSet("HYPRLAND_INSTANCE_SIGNATURE"))
        return QStringLiteral("hyprland");
    if (qEnvironmentVariable("XDG_SESSION_TYPE") == QLatin1String("x11")) return QStringLiteral("x11");
    if (qEnvironmentVariableIsSet("BC_FX")) return QStringLiteral("swayfx");
    return QStringLiteral("sway");
}

// Misma tabla que BC Core (core/crates/bc-hardware-service/src/render.rs, fn parametros): se usa sin BC Core
static QJsonObject localParams(int n, bool gpuReal) {
    struct P { bool lente, aberr; int blur; bool transl; int sombras; double anim; bool genio; int tex, capas, cbs, cbp; };
    static const P t[5] = {
        {false, false, 18, false, 0, 0.70, true, 96, 1, 0, 0},     // mínimo
        {false, false, 22, true, 1, 0.85, true, 160, 2, 4, 1},     // eficiente
        {true, false, 26, true, 1, 1.0, true, 256, 4, 5, 2},        // equilibrado
        {true, true, 30, true, 2, 1.0, true, 384, 6, 6, 2},         // alto
        {true, true, 32, true, 2, 1.0, true, 512, 8, 10, 3},        // ultra
    };
    const P &p = t[qBound(0, n, 4)];
    const QString comp = compositorNow();
    const bool hypr = comp == QLatin1String("hyprland"), fx = hypr || comp == QLatin1String("swayfx");
    return QJsonObject{
        {"backend", gpuReal ? "opengl" : "software"}, {"vidrio_lente", p.lente}, {"vidrio_aberracion", p.aberr},
        {"vidrio_blur_px", p.blur}, {"vidrio_blur_real", hypr && p.cbs > 0}, {"translucidez", p.transl},
        {"sombras", p.sombras}, {"animaciones", p.anim}, {"genio", p.genio}, {"antialias", n >= 2},
        {"texturas_mb", p.tex}, {"capas_offscreen", p.capas}, {"compositor_blur_size", fx ? p.cbs : 0},
        {"compositor_blur_passes", fx ? p.cbp : 0}, {"compositor_sombras", fx && p.sombras > 0},
        {"compositor_animaciones", hypr && n >= 1}, {"radio_esquinas", 12}};
}

RenderEngine *RenderEngine::instance() {
    static RenderEngine *e = new RenderEngine(QCoreApplication::instance());
    return e;
}

RenderEngine::RenderEngine(QObject *parent) : QObject(parent) {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (bus.isConnected())
        bus.connect(QLatin1String(kService), QLatin1String(kPath), QLatin1String(kIface), QStringLiteral("NivelRenderCambiado"),
                    this, SLOT(onCoreChanged(QString, QString)));
    load();
}

int RenderEngine::tierIndex() const { return qMax(0, tiers().indexOf(m_tier)); }

QString RenderEngine::tierName() const {
    static const char *n[5] = {QT_TR_NOOP("Mínimo"), QT_TR_NOOP("Eficiente"), QT_TR_NOOP("Equilibrado"), QT_TR_NOOP("Alto"), QT_TR_NOOP("Ultra")};
    return tr(n[tierIndex()]);
}

QString RenderEngine::profileJson() const {
    return QString::fromUtf8(QJsonDocument(m_profile).toJson(QJsonDocument::Compact));
}

QString RenderEngine::gpuSummary() const {
    const QJsonArray g = m_profile.value(QLatin1String("gpus")).toArray();
    if (g.isEmpty() || software()) return tr("Renderizado por software");
    const QJsonObject o = g.first().toObject();
    return QStringLiteral("%1 (%2)").arg(o.value(QLatin1String("fabricante")).toString(), o.value(QLatin1String("controlador")).toString());
}

void RenderEngine::load() {
    QFile q(qualityPath());
    m_quality = q.open(QIODevice::ReadOnly) ? QString::fromUtf8(q.readAll()).trimmed().toLower() : QString();
    if (!tiers().contains(m_quality)) m_quality = QStringLiteral("auto");
    // BC_RENDER_DISABLE_CORE=1 (pruebas): no preguntar a BC Core
    const bool core = qEnvironmentVariable("BC_RENDER_DISABLE_CORE") != QLatin1String("1");
    if (!(core && loadFromCore()) && !loadFromCache()) loadDefaults();
    applyOverrides();
    publish();
}

void RenderEngine::applyJson(const QByteArray &json, const QString &source) {
    const QJsonObject o = QJsonDocument::fromJson(json).object();
    if (o.isEmpty() || !tiers().contains(o.value(QLatin1String("nivel")).toString())) return;
    m_profile = o;
    m_params = o.value(QLatin1String("parametros")).toObject();
    m_tier = o.value(QLatin1String("nivel")).toString();
    m_source = source;
    m_base = m_profile;
}

bool RenderEngine::loadFromCore() {
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) return false;
    const QDBusMessage r = bus.call(QDBusMessage::createMethodCall(QLatin1String(kService), QLatin1String(kPath),
                                                                    QLatin1String(kIface), QStringLiteral("PerfilRender")),
                                    QDBus::Block, 250);
    if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) return false;
    applyJson(r.arguments().first().toString().toUtf8(), QStringLiteral("bc-core"));
    m_coreConnected = m_source == QLatin1String("bc-core");
    return m_coreConnected;
}

bool RenderEngine::loadFromCache() {
    QFile f(cachePath());
    if (!f.open(QIODevice::ReadOnly)) return false;
    applyJson(f.readAll(), QStringLiteral("cache"));
    return m_source == QLatin1String("cache");
}

void RenderEngine::loadDefaults() {
    // Sin BC Core ni caché: con GPU, «equilibrado»; por software, «eficiente»
    const bool gpu = !software();
    m_tier = gpu ? QStringLiteral("equilibrado") : QStringLiteral("eficiente");
    m_params = localParams(tierIndex(), gpu);
    m_profile = QJsonObject{{"nivel", m_tier}, {"parametros", m_params}};
    m_source = QStringLiteral("local");
    m_base = m_profile;
}

void RenderEngine::applyOverrides() {
    // Siempre desde el perfil de partida: las rebajas no se acumulan al recalcular
    m_profile = m_base;
    m_params = m_base.value(QLatin1String("parametros")).toObject();
    m_tier = m_base.value(QLatin1String("nivel")).toString();
    if (m_source == QLatin1String("entorno")) m_source = m_coreConnected ? QStringLiteral("bc-core") : QStringLiteral("local");
    int n = tierIndex();
    const QString env = qEnvironmentVariable("BC_RENDER_TIER").trimmed().toLower();
    const bool gpu = !software();
    // El nivel nunca supera lo que el backend de este proceso puede dibujar con fluidez
    const int techo = gpu ? 4 : 1;
    if (tiers().contains(env)) { n = qMin(tiers().indexOf(env), techo); m_source = QStringLiteral("entorno"); }
    else if (m_source != QLatin1String("bc-core") && m_quality != QLatin1String("auto")) n = qMin(tiers().indexOf(m_quality), techo);
    n = qMax(0, n - m_localDrop);
    if (n != tierIndex() || m_source == QLatin1String("entorno") || m_localDrop > 0) {
        m_tier = tiers().at(n);
        m_params = localParams(n, gpu);
        m_profile.insert(QStringLiteral("nivel"), m_tier);
        m_profile.insert(QStringLiteral("parametros"), m_params);
    }
}

void RenderEngine::publish() {
    s_blurPx.storeRelaxed(blurPx());
    s_lens.storeRelaxed(lens() ? 1 : 0);
    emit changed();
}

void RenderEngine::reload() { load(); }

void RenderEngine::onCoreChanged(const QString &nivel, const QString &perfil) {
    Q_UNUSED(nivel)
    applyJson(perfil.toUtf8(), QStringLiteral("bc-core"));
    m_coreConnected = true;
    m_localDrop = 0;
    QFile q(qualityPath());
    m_quality = q.open(QIODevice::ReadOnly) ? QString::fromUtf8(q.readAll()).trimmed().toLower() : QStringLiteral("auto");
    if (!tiers().contains(m_quality)) m_quality = QStringLiteral("auto");
    applyOverrides();
    publish();
}

void RenderEngine::setQuality(const QString &q) {
    const QString v = tiers().contains(q) ? q : QStringLiteral("auto");
    QDir().mkpath(QFileInfo(qualityPath()).absolutePath());
    if (v == QLatin1String("auto")) QFile::remove(qualityPath());
    else {
        QFile f(qualityPath());
        if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(v.toUtf8() + '\n');
    }
    m_quality = v;
    m_localDrop = 0;
    if (m_coreConnected) {
        // BC Core lee la preferencia, recalcula y avisa a todos los procesos con NivelRenderCambiado
        QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(
            QLatin1String(kService), QLatin1String(kPath), QLatin1String(kIface), QStringLiteral("ReevaluarRender")));
    } else {
        load();
    }
    // Compositor (Hyprland/swayfx): desenfoque, sombras y animaciones según el nivel, en caliente
    const QString apply = QStandardPaths::findExecutable(QStringLiteral("bc-render-apply"));
    if (!apply.isEmpty()) QProcess::startDetached(apply, {});
    emit changed();
}

// Reloj de las animaciones por software. Qt usa uno fijo de 16 ms (60 por segundo) aunque la pantalla dé 75, 120 o 144 Hz;
// con GPU ya sigue al monitor. Este avanza al ritmo de la pantalla y, si el equipo no llega a dibujar tan deprisa, baja a
// la mitad (nunca por debajo de 60).
class ScreenClock : public QAnimationDriver {
public:
    explicit ScreenClock(RenderEngine *e) : QAnimationDriver(e), m_e(e) {
        m_t.setTimerType(Qt::PreciseTimer);
        connect(&m_t, &QTimer::timeout, this, [this] { advance(); m_t.start(next()); });
        m_t.setSingleShot(true);
    }
    static qreal hz() {
        qreal r = 0;
        for (const QScreen *s : QGuiApplication::screens()) r = qMax(r, s->refreshRate());
        return r;
    }
protected:
    void start() override { m_wall.start(); m_due = 0; QAnimationDriver::start(); m_t.start(next()); }
    void stop() override { m_t.stop(); QAnimationDriver::stop(); }
private:
    int next() {
        qreal step = 1000.0 / qBound<qreal>(60, hz(), 240);
        while (step < 12 && m_e->frameMs() > step * 0.7) step *= 2;
        step = qMin(step, 1000.0 / 60);
        const qreal now = m_wall.nsecsElapsed() / 1e6;
        m_due = qMax(m_due + step, now);          // instantes exactos: sin deriva por redondear a milisegundos
        return qMax(1, qRound(m_due - now));
    }
    RenderEngine *m_e;
    QTimer m_t;
    QElapsedTimer m_wall;
    qreal m_due = 0;
};

void RenderEngine::followRefreshRate() {
    if (!software() || m_clock || QGuiApplication::platformName() == QLatin1String("offscreen")) return;   // siempre: el monitor puede cambiar de Hz
    m_clock = new ScreenClock(this);
    m_clock->install();
}

void RenderEngine::watchWindow(QObject *w) { watch(qobject_cast<QQuickWindow *>(w)); }

void RenderEngine::watch(QQuickWindow *w) {
    if (!w) return;
    followRefreshRate();
    for (const Meter *m : std::as_const(m_meters)) if (m->win == w) return;
    auto *m = new Meter;
    m->win = w;
    m_meters.append(m);
    connect(w, &QObject::destroyed, this, [this, m] { m_meters.removeOne(m); delete m; });
    // Wayland: cada «configure» del compositor (Hyprland reorganiza las capas al abrir, cerrar o enfocar ventanas,
    // cambiar de escritorio…) llega a Qt como un «expose» y Qt Quick redibuja la superficie ENTERA aunque no haya
    // cambiado nada; con la capa del escritorio (pantalla completa) eso era un redibujado de 1920×1080 y un recompuesto
    // completo en el compositor cada vez. El compositor conserva nuestro último búfer: los «expose» repetidos con la
    // ventana ya visible y del mismo tamaño se descartan. BC_EXPOSE_ALL=1 lo desactiva.
    static const QString rt0 = qEnvironmentVariable("XDG_RUNTIME_DIR");
    const bool frameLog = qEnvironmentVariableIsSet("BC_FRAME_LOG") || (!rt0.isEmpty() && QFileInfo::exists(rt0 + QStringLiteral("/bc-frame-log")));
    if (QGuiApplication::platformName().startsWith(QLatin1String("wayland")) && (s_exposeFilter || frameLog))
        w->installEventFilter(this);
    if (software()) connect(w, &QQuickWindow::frameSwapped, w, [w] { w->setProperty("_bcSwapAt", s_clock.elapsed()); });
    // BC_FRAME_LOG=1 (o el archivo $XDG_RUNTIME_DIR/bc-frame-log, que pone bc-diagnostico-fps): cada segundo, cuántos
    // fotogramas ha dibujado cada superficie (diagnóstico de redibujados). Con el archivo, se escribe en
    // $XDG_RUNTIME_DIR/bc-fotogramas.log con la hora.
    static const QString rt = qEnvironmentVariable("XDG_RUNTIME_DIR");
    static const bool toFile = !rt.isEmpty() && QFileInfo::exists(rt + QStringLiteral("/bc-frame-log"));
    if (qEnvironmentVariableIsSet("BC_FRAME_LOG") || toFile) {
        auto *count = new QAtomicInt(0);
        connect(w, &QQuickWindow::frameSwapped, w, [count] { count->ref(); }, Qt::DirectConnection);
        auto *t = new QTimer(w);
        connect(t, &QTimer::timeout, w, [w, count] {
            const int n = count->fetchAndStoreRelaxed(0);
            if (n > 0) {
                const QString scope = w->property("scope").toString();
                const int ex = w->property("_bcExposeCount").toInt();
                w->setProperty("_bcExposeCount", 0);
                const QByteArray line = QStringLiteral("[fotogramas] %1 %2 %3x%4: %5/s (expose %6)\n").arg(QTime::currentTime().toString(QStringLiteral("HH:mm:ss")),
                    scope.isEmpty() ? w->title() : scope).arg(w->width()).arg(w->height()).arg(n).arg(ex).toUtf8();
                if (toFile) { QFile f(rt + QStringLiteral("/bc-fotogramas.log")); if (f.open(QIODevice::Append)) f.write(line); }
                else fputs(line.constData(), stderr);
            }
        });
        connect(w, &QObject::destroyed, [count] { delete count; });
        t->start(1000);
    }
    // Coste de cada fotograma: de sincronizar a terminar de dibujar (en el hilo de render si lo hay)
    connect(w, &QQuickWindow::beforeSynchronizing, w, [m] { m->t.start(); }, Qt::DirectConnection);
    connect(w, &QQuickWindow::afterRendering, w, [this, m] {
        if (!m->t.isValid()) return;
        const qint64 us = m->t.nsecsElapsed() / 1000;
        m->t.invalidate();
        m->sum += us;
        ++m->n;
        if (us > 16667) ++m->slow;
        if (m->n >= 180) {
            const qreal mean = qreal(m->sum) / m->n / 1000.0, dropped = 100.0 * m->slow / m->n;
            m->sum = 0; m->n = 0; m->slow = 0;
            QMetaObject::invokeMethod(this, [this, mean, dropped] { frameWindow(mean, dropped); }, Qt::QueuedConnection);
        }
    }, Qt::DirectConnection);
}

// «Expose» repetidos de Wayland (ver watch). Medido en sway con layer-shell: sin filtro, TODAS las superficies del panel
// (también el escritorio a pantalla completa) se redibujaban ~2 veces por segundo en reposo; con él, ninguna. Abrir y
// cerrar Spotlight, el Centro de control y menús se dibuja igual. BC_EXPOSE_ALL=1 lo desactiva.
const bool RenderEngine::s_exposeFilter = !qEnvironmentVariableIsSet("BC_EXPOSE_ALL");

bool RenderEngine::eventFilter(QObject *o, QEvent *e) {
    if (e->type() == QEvent::Expose) {
        auto *w = static_cast<QQuickWindow *>(o);
        const bool now = w->isExposed();
        const QSize sz = w->size() * w->devicePixelRatio();
        const QVariant prevSize = w->property("_bcExposedSize");
        const bool was = w->property("_bcExposed").toBool();
        w->setProperty("_bcExposed", now);
        w->setProperty("_bcExposedSize", sz);
        w->setProperty("_bcExposeCount", w->property("_bcExposeCount").toInt() + 1);
        if (s_exposeFilter && was && now && prevSize.toSize() == sz) return true;   // repetido: nada que redibujar
        // Tamaño nuevo: se dibuja en el acto (lo hace Qt con este «expose»). Esperar al aviso de pantalla daba parones de
        // 100–140 ms: sway no pide otro tamaño ni repinta nada hasta recibir la ventana con el que ya ha pedido, y si en
        // la espera llega otro, da el primero por perdido y aguarda su plazo entero.
        if (was && now) w->setProperty("_bcResizedAt", s_clock.elapsed());
    } else if (e->type() == QEvent::UpdateRequest && s_exposeFilter && software()) {
        // …y el segundo dibujado de cada tamaño (al recolocarse los elementos) se junta con el siguiente: eran hasta 118
        // por segundo de la ventana entera en una pantalla de 60 Hz
        auto *w = static_cast<QQuickWindow *>(o);
        const qint64 t = s_clock.elapsed();
        const QVariant r = w->property("_bcResizedAt");
        if (r.isValid() && t - r.toLongLong() < 100 && t - w->property("_bcSwapAt").toLongLong() < 9) { w->requestUpdate(); return true; }
    }
    return QObject::eventFilter(o, e);
}

bool RenderEngine::frameWindow(qreal meanMs, qreal droppedPct) {
    m_frameMs = meanMs;
    m_droppedPct = droppedPct;
    emit statsChanged();
    if (m_coreConnected) {
        // BC Core decide para todo el sistema (con histéresis): un solo criterio para todos los procesos
        QDBusMessage msg = QDBusMessage::createMethodCall(QLatin1String(kService), QLatin1String(kPath), QLatin1String(kIface),
                                                          QStringLiteral("ReportarFotogramas"));
        msg << meanMs << droppedPct;
        QDBusConnection::sessionBus().asyncCall(msg);
        return false;
    }
    // Sin BC Core: misma regla en local (3 ventanas malas rebajan; 6 buenas devuelven)
    if (droppedPct >= 8.0) { ++m_bad; m_good = 0; }
    else if (droppedPct <= 1.0) { ++m_good; m_bad = 0; }
    int drop = m_localDrop;
    if (m_bad >= 3 && tierIndex() > 0) { ++drop; m_bad = 0; }
    else if (m_good >= 6 && m_localDrop > 0) { --drop; m_good = 0; }
    if (drop == m_localDrop) return false;
    m_localDrop = drop;
    const int before = tierIndex();
    applyOverrides();
    publish();
    return tierIndex() != before;
}

// Muelle amortiguado (WWDC23 «Animate with springs»): duración perceptiva = periodo sin amortiguar (ω0 = 2π),
// amortiguamiento ζ = 1 − rebote. Normalizado para terminar exactamente en 1 al acabar la animación.
namespace {
template <int B> qreal springAt(qreal t)
{
    constexpr double W = 6.283185307179586, z = 1.0 - B / 100.0;
    auto y = [](double t) {
        if (z >= 1.0) return 1.0 - (1.0 + W * t) * std::exp(-W * t);
        const double wd = W * std::sqrt(1.0 - z * z);
        return 1.0 - std::exp(-z * W * t) * (std::cos(wd * t) + z * W / wd * std::sin(wd * t));
    };
    static const double end = y(1.0);
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return y(t) / end;
}
QEasingCurve make(QEasingCurve::EasingFunction f) { QEasingCurve c; c.setCustomType(f); return c; }
}
QEasingCurve RenderEngine::springSmooth() { static const QEasingCurve c = make(springAt<0>); return c; }
QEasingCurve RenderEngine::springSnappy() { static const QEasingCurve c = make(springAt<15>); return c; }
QEasingCurve RenderEngine::springBouncy() { static const QEasingCurve c = make(springAt<30>); return c; }
