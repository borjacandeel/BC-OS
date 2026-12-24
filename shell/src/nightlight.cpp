#include "nightlight.h"
#include <QTimeZone>
#include <QtMath>

// ---- Horario ---------------------------------------------------------------------------------------
bool NightLight::sun(const QDate &day, double lat, double lon, QDateTime &rise, QDateTime &set) {
    // Ecuación del amanecer (NOAA, precisión de un par de minutos)
    const double n = qRound(day.toJulianDay() - 2451545.0 + 0.0008 - lon / 360.0) , js = n + lon / -360.0;
    const double M = std::fmod(357.5291 + 0.98560028 * js, 360.0), Mr = qDegreesToRadians(M);
    const double C = 1.9148 * qSin(Mr) + 0.02 * qSin(2 * Mr) + 0.0003 * qSin(3 * Mr), L = qDegreesToRadians(std::fmod(M + C + 180 + 102.9372, 360.0));
    const double noon = 2451545.0 + js + 0.0053 * qSin(Mr) - 0.0069 * qSin(2 * L), dec = qAsin(qSin(L) * qSin(qDegreesToRadians(23.44)));
    const double w = (qSin(qDegreesToRadians(-0.833)) - qSin(qDegreesToRadians(lat)) * qSin(dec)) / (qCos(qDegreesToRadians(lat)) * qCos(dec));
    if (w < -1 || w > 1) return false;
    const double h = qRadiansToDegrees(qAcos(w)) / 360.0;
    const auto at = [](double jd) { return QDateTime::fromMSecsSinceEpoch(qint64((jd - 2440587.5) * 86400000.0)); };
    rise = at(noon - h); set = at(noon + h);
    return true;
}
bool NightLight::dueAt(const QString &schedule, const QDateTime &now, double lat, double lon) {
    if (schedule == "sol") {
        QDateTime r, s;
        if (!sun(now.date(), lat, lon, r, s)) return now.date().month() < 4 || now.date().month() > 9 ? lat > 0 : lat < 0;   // noche o día polar
        return now < r || now >= s;
    }
    const QStringList p = schedule.split('-');
    if (p.size() != 2) return false;
    const QTime a = QTime::fromString(p[0], "HH:mm"), b = QTime::fromString(p[1], "HH:mm"), t = now.time();
    if (!a.isValid() || !b.isValid() || a == b) return false;
    return a < b ? t >= a && t < b : t >= a || t < b;       // de 22:00 a 07:00 cruza la medianoche
}
// Color del blanco a cada temperatura (aproximación de Tanner Helland), con 6500 K = sin cambio
void NightLight::whitePoint(int kelvin, double rgb[3]) {
    const auto raw = [](double k, double o[3]) {
        const double t = k / 100.0;
        o[0] = t <= 66 ? 255 : 329.698727446 * qPow(t - 60, -0.1332047592);
        o[1] = t <= 66 ? 99.4708025861 * qLn(t) - 161.1195681661 : 288.1221695283 * qPow(t - 60, -0.0755148492);
        o[2] = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * qLn(t - 10) - 305.0447927307;
        for (int i = 0; i < 3; ++i) o[i] = qBound(0.0, o[i], 255.0);
    };
    double ref[3], v[3];
    raw(6500, ref); raw(qBound(1900, kelvin, 6500), v);
    for (int i = 0; i < 3; ++i) rgb[i] = qBound(0.0, v[i] / ref[i], 1.0);
}

#ifdef BC_HAVE_GAMMA
#include "gammaproto.h"
#include <QSocketNotifier>
#include <cstring>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>

// Conexión propia con el compositor (la de Qt no hace falta tocarla). Las curvas se piden al encender y se sueltan al
// apagar: al soltarlas el compositor vuelve a poner las suyas.
struct NightLight::Private {
    struct Out { uint32_t name; wl_output *output; wl_proxy *ctl; uint32_t size; bool failed; Private *d; };
    NightLight *q;
    wl_display *dpy = nullptr;
    wl_registry *reg = nullptr;
    wl_proxy *mgr = nullptr;
    QSocketNotifier *note = nullptr;
    QList<Out *> outs;
    bool held = false;

    explicit Private(NightLight *qq) : q(qq) {
        dpy = wl_display_connect(nullptr);
        if (!dpy) return;
        reg = wl_display_get_registry(dpy);
        static const wl_registry_listener rl = {
            [](void *u, wl_registry *r, uint32_t name, const char *iface, uint32_t) {
                auto *d = static_cast<Private *>(u);
                if (!std::strcmp(iface, "wl_output")) {
                    auto *o = new Out{name, static_cast<wl_output *>(wl_registry_bind(r, name, &wl_output_interface, 1)), nullptr, 0, false, d};
                    d->outs << o;
                    if (d->held) d->take(o);          // pantalla conectada con el turno de noche puesto
                } else if (!std::strcmp(iface, gammaproto::manager.name)) d->mgr = static_cast<wl_proxy *>(wl_registry_bind(r, name, &gammaproto::manager, 1));
            },
            [](void *u, wl_registry *, uint32_t name) {
                auto *d = static_cast<Private *>(u);
                for (Out *o : std::as_const(d->outs)) if (o->name == name) { d->outs.removeOne(o); d->drop(o); wl_output_destroy(o->output); delete o; break; }
            }};
        wl_registry_add_listener(reg, &rl, this);
        wl_display_roundtrip(dpy);
        note = new QSocketNotifier(wl_display_get_fd(dpy), QSocketNotifier::Read, q);
        QObject::connect(note, &QSocketNotifier::activated, q, [this] { if (wl_display_dispatch(dpy) < 0) { note->setEnabled(false); mgr = nullptr; } });
    }
    ~Private() { if (dpy) wl_display_disconnect(dpy); qDeleteAll(outs); }
    void take(Out *o) {
        if (!mgr || o->ctl) return;
        o->failed = false; o->size = 0;
        o->ctl = wl_proxy_marshal_flags(mgr, 0, &gammaproto::control, 1, 0, nullptr, o->output);
        struct L { void (*size)(void *, wl_proxy *, uint32_t); void (*failed)(void *, wl_proxy *); };
        static const L l = {[](void *u, wl_proxy *, uint32_t n) { auto *o = static_cast<Out *>(u); o->size = n; o->d->set(o); o->d->q->update(); },
                            [](void *u, wl_proxy *) { auto *o = static_cast<Out *>(u); o->failed = true; o->d->drop(o); o->d->q->update(); }};
        wl_proxy_add_listener(o->ctl, reinterpret_cast<void (**)(void)>(const_cast<L *>(&l)), o);
    }
    void drop(Out *o) { if (o->ctl) { wl_proxy_marshal_flags(o->ctl, 1, nullptr, 1, WL_MARSHAL_FLAG_DESTROY); o->ctl = nullptr; } o->size = 0; }
    void set(Out *o) {
        if (!o->ctl || o->size < 2 || o->size > 65536) return;
        const size_t bytes = size_t(o->size) * 3 * sizeof(uint16_t);
        const int fd = memfd_create("bc-noche", MFD_CLOEXEC);
        if (fd < 0) return;
        if (ftruncate(fd, off_t(bytes)) == 0) {
            QVector<uint16_t> t(int(o->size) * 3);
            double w[3]; whitePoint(qRound(q->m_now), w);
            for (int c = 0; c < 3; ++c) for (uint32_t i = 0; i < o->size; ++i) t[int(c * o->size + i)] = uint16_t(qRound(65535.0 * i / (o->size - 1) * w[c]));
            if (write(fd, t.constData(), bytes) == ssize_t(bytes) && lseek(fd, 0, SEEK_SET) == 0) {
                wl_proxy_marshal_flags(o->ctl, 0, nullptr, 1, 0, fd);
                wl_display_flush(dpy);
            }
        }
        close(fd);
    }
    void hold(bool on) {
        if (on == held) return;
        held = on;
        for (Out *o : std::as_const(outs)) { if (on) take(o); else { drop(o); o->failed = false; } }
        if (dpy) wl_display_flush(dpy);
    }
    // Sin gestor, o con todas las pantallas rechazadas, no hay curvas que cambiar
    bool cannot() const { if (!mgr) return true; for (const Out *o : outs) if (!o->failed) return false; return held && !outs.isEmpty(); }
    void all() { for (Out *o : std::as_const(outs)) set(o); }
};
#else
struct NightLight::Private {
    explicit Private(NightLight *) {}
    void hold(bool) {}
    void all() {}
    bool cannot() const { return true; }
};
#endif

NightLight::NightLight(QObject *parent) : QObject(parent), d(new Private(this)) {
    m_minute.setInterval(30000);
    connect(&m_minute, &QTimer::timeout, this, &NightLight::update);
    m_fade.setInterval(33);
    connect(&m_fade, &QTimer::timeout, this, &NightLight::step);
}
NightLight::~NightLight() { delete d; }

void NightLight::update() {
    if (m_schedule.isEmpty()) { m_minute.stop(); m_due = false; m_skip = false; }
    else {
        if (!m_minute.isActive()) m_minute.start();
        const QDateTime now = QDateTime::currentDateTime();
        double lat = 40, lon = now.offsetFromUtc() / 240.0;                     // 15° por hora de diferencia
        if (place) place(lat, lon);
        const bool v = dueAt(m_schedule, now, lat, lon);
        if (v != m_due) { m_due = v; m_skip = false; }
    }
    const bool warm = on() || m_mode == "relax";
    m_goal = on() ? m_temp : warm ? 5400 : 6500;
    if (warm) d->hold(true);
    m_veil = warm && d->cannot();
    if (!qFuzzyCompare(m_now, m_goal) && !m_fade.isActive()) m_fade.start();
    else if (!warm && !m_fade.isActive()) d->hold(false);
    emit changed();
}
// El color cambia poco a poco (1,5 s), sin golpe
void NightLight::step() {
    const double by = 2500.0 / 45;
    m_now = m_now < m_goal ? qMin(m_goal, m_now + by) : qMax(m_goal, m_now - by);
    d->all();
    if (!qFuzzyCompare(m_now, m_goal)) return;
    m_fade.stop();
    if (m_goal >= 6500) d->hold(false);
}
