#include "pulse.h"
#include <QCoreApplication>
#include <QTimer>
#include <QtMath>

PulseLive *PulseLive::instance() { static PulseLive *p = new PulseLive(QCoreApplication::instance()); return p; }
QString PulseLive::iconFor(const QString &w) {
    const QString s = w.toLower();
    return s.contains("head") ? "audio-headphones-symbolic" : s.contains("hdmi") || s.contains("displayport") ? "video-display-symbolic" : "audio-volume-high-symbolic";
}
#ifndef BC_HAVE_PULSE
PulseLive::PulseLive(QObject *parent) : QObject(parent) {}
PulseLive::~PulseLive() = default;
void PulseLive::connectServer() {}
void PulseLive::setVolume(double) {}
void PulseLive::toggleMute() {}
void PulseLive::setOutput(const QString &) {}
void PulseLive::setAppVolume(const QString &, double) {}
void PulseLive::toggleAppMute(const QString &) {}
#else
#include <pulse/pulseaudio.h>

// Todo lo de «Private» se toca solo desde el hilo de libpulse (o con su cerrojo); los resultados llegan al hilo de la
// interfaz como una copia.
struct PulseLive::Private {
    PulseLive *q = nullptr;
    pa_threaded_mainloop *ml = nullptr;
    pa_context *ctx = nullptr;
    int pending = 0;
    bool again = false;
    QString def;
    struct Sink { QString id, name, what; pa_cvolume vol; bool mute; };
    struct App { uint32_t index; QString id, name, icon; pa_cvolume vol; bool mute; };
    QList<Sink> sinks;
    QList<App> streams, shown;                                  // «shown»: la última lista completa, para las órdenes
    pa_cvolume cur{};
    bool curMute = false, mic = false;

    void refresh() {
        if (pending) { again = true; return; }
        pending = 4;
        sinks.clear(); streams.clear(); mic = false;
        auto run = [this](pa_operation *o) { if (o) pa_operation_unref(o); else done(); };
        run(pa_context_get_server_info(ctx, [](pa_context *, const pa_server_info *i, void *u) {
            auto *d = static_cast<Private *>(u);
            if (i) d->def = QString::fromUtf8(i->default_sink_name);
            d->done(); }, this));
        run(pa_context_get_sink_info_list(ctx, [](pa_context *, const pa_sink_info *i, int eol, void *u) {
            auto *d = static_cast<Private *>(u);
            if (eol) { d->done(); return; }
            const char *ff = pa_proplist_gets(i->proplist, "device.form_factor");
            d->sinks << Sink{QString::fromUtf8(i->name), QString::fromUtf8(i->description),
                             QString::fromUtf8(i->name) + ' ' + QString::fromUtf8(i->active_port ? i->active_port->name : "") + ' ' + QString::fromUtf8(ff ? ff : ""), i->volume, i->mute != 0}; }, this));
        run(pa_context_get_source_output_info_list(ctx, [](pa_context *, const pa_source_output_info *, int eol, void *u) {
            auto *d = static_cast<Private *>(u);
            if (eol) d->done(); else d->mic = true; }, this));
        readApps();
    }
    void readApps() {
        pa_operation *o = pa_context_get_sink_input_info_list(ctx, [](pa_context *, const pa_sink_input_info *i, int eol, void *u) {
            auto *d = static_cast<Private *>(u);
            if (eol) { d->done(); return; }
            const auto prop = [i](const char *k) { return QString::fromUtf8(pa_proplist_gets(i->proplist, k)); };
            // Los sonidos cortos del sistema no son una app a la que subir o bajar el volumen
            if (!i->has_volume || !i->volume_writable || prop("media.role") == "event") return;
            const QString bin = prop("application.process.binary"), name = prop("application.name"), icon = prop("application.icon_name");
            if (name.isEmpty() && bin.isEmpty()) return;
            d->streams << App{i->index, bin.isEmpty() ? name : bin, name.isEmpty() ? bin : name, icon.isEmpty() ? bin : icon, i->volume, i->mute != 0}; }, this);
        if (o) pa_operation_unref(o); else done();
    }
    void done() {
        if (--pending > 0) return;
        QVariantList out; bool has = false, mute = false; double v = 0;
        for (const Sink &s : std::as_const(sinks)) {
            const bool on = s.id == def;
            out << QVariantMap{{"id", s.id}, {"name", s.name.isEmpty() ? s.id : s.name}, {"icon", iconFor(s.what)}, {"active", on}};
            if (on) { has = true; mute = s.mute; v = double(pa_cvolume_max(&s.vol)) / PA_VOLUME_NORM; cur = s.vol; curMute = s.mute; }
        }
        const bool m = mic;
        QVariantList apps; QStringList ids;
        shown = streams;
        for (const App &a : std::as_const(streams)) {
            if (ids.contains(a.id)) continue;
            ids << a.id;
            double top = 0; bool all = true;                    // la app entera: su flujo más alto; muda si lo están todos
            for (const App &b : std::as_const(streams)) if (b.id == a.id) { top = qMax(top, double(pa_cvolume_max(&b.vol)) / PA_VOLUME_NORM); all = all && b.mute; }
            apps << QVariantMap{{"id", a.id}, {"name", a.name}, {"icon", a.icon}, {"volume", qRound(top * 100) / 100.0}, {"muted", all}};
        }
        QMetaObject::invokeMethod(q, [q = q, out, apps, has, mute, v, m] {
            const double r = qRound(v * 100) / 100.0;
            if (q->m_live && q->m_has == has && q->m_muted == mute && qFuzzyCompare(q->m_volume + 1, r + 1) && q->m_mic == m && q->m_outputs == out && q->m_apps == apps) return;
            q->m_live = true; q->m_has = has; q->m_muted = mute; q->m_volume = r; q->m_mic = m; q->m_outputs = out; q->m_apps = apps;
            emit q->changed();
        }, Qt::QueuedConnection);
        if (again) { again = false; refresh(); }
    }
};

PulseLive::PulseLive(QObject *parent) : QObject(parent), d(new Private) {
    d->q = this;
    d->ml = pa_threaded_mainloop_new();
    if (d->ml && pa_threaded_mainloop_start(d->ml) == 0) connectServer();
}
PulseLive::~PulseLive() {
    if (d->ml) pa_threaded_mainloop_stop(d->ml);
    if (d->ctx) { pa_context_disconnect(d->ctx); pa_context_unref(d->ctx); }
    if (d->ml) pa_threaded_mainloop_free(d->ml);
    delete d;
}
void PulseLive::connectServer() {
    pa_threaded_mainloop_lock(d->ml);
    if (d->ctx) { pa_context_set_state_callback(d->ctx, nullptr, nullptr); pa_context_disconnect(d->ctx); pa_context_unref(d->ctx); }
    d->pending = 0; d->again = false;
    d->ctx = pa_context_new(pa_threaded_mainloop_get_api(d->ml), "BC OS");
    pa_context_set_state_callback(d->ctx, [](pa_context *c, void *u) {
        auto *d = static_cast<Private *>(u);
        const pa_context_state_t s = pa_context_get_state(c);
        if (s == PA_CONTEXT_READY) {
            pa_context_set_subscribe_callback(c, [](pa_context *, pa_subscription_event_type_t, uint32_t, void *u2) { static_cast<Private *>(u2)->refresh(); }, d);
            if (pa_operation *o = pa_context_subscribe(c, pa_subscription_mask_t(PA_SUBSCRIPTION_MASK_SINK | PA_SUBSCRIPTION_MASK_SINK_INPUT | PA_SUBSCRIPTION_MASK_SERVER | PA_SUBSCRIPTION_MASK_SOURCE_OUTPUT), nullptr, nullptr)) pa_operation_unref(o);
            d->refresh();
        } else if (!PA_CONTEXT_IS_GOOD(s)) {
            // Servidor aún sin arrancar o reiniciado: se intenta de nuevo
            QMetaObject::invokeMethod(d->q, [q = d->q] {
                if (q->m_live) { q->m_live = false; emit q->changed(); }
                QTimer::singleShot(5000, q, [q] { q->connectServer(); });
            }, Qt::QueuedConnection);
        }
    }, d);
    pa_context_connect(d->ctx, nullptr, PA_CONTEXT_NOAUTOSPAWN, nullptr);
    pa_threaded_mainloop_unlock(d->ml);
}
void PulseLive::setVolume(double v) {
    if (!m_live || !m_has) return;
    m_volume = qRound(v * 100) / 100.0;
    pa_threaded_mainloop_lock(d->ml);
    pa_cvolume cv = d->cur;
    const pa_volume_t t = pa_volume_t(qRound(v * PA_VOLUME_NORM));
    if (pa_cvolume_max(&cv) == PA_VOLUME_MUTED) pa_cvolume_set(&cv, cv.channels, t); else pa_cvolume_scale(&cv, t);   // conserva el balance
    if (pa_operation *o = pa_context_set_sink_volume_by_name(d->ctx, d->def.toUtf8().constData(), &cv, nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(d->ml);
}
void PulseLive::toggleMute() {
    if (!m_live || !m_has) return;
    m_muted = !m_muted;
    pa_threaded_mainloop_lock(d->ml);
    if (pa_operation *o = pa_context_set_sink_mute_by_name(d->ctx, d->def.toUtf8().constData(), m_muted, nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(d->ml);
}
void PulseLive::setAppVolume(const QString &id, double v) {
    if (!m_live) return;
    const pa_volume_t t = pa_volume_t(qRound(qBound(0.0, v, 1.0) * PA_VOLUME_NORM));
    pa_threaded_mainloop_lock(d->ml);
    for (const auto &a : std::as_const(d->shown)) {
        if (a.id != id) continue;
        pa_cvolume cv = a.vol;
        if (pa_cvolume_max(&cv) == PA_VOLUME_MUTED) pa_cvolume_set(&cv, cv.channels, t); else pa_cvolume_scale(&cv, t);
        if (pa_operation *o = pa_context_set_sink_input_volume(d->ctx, a.index, &cv, nullptr, nullptr)) pa_operation_unref(o);
        if (a.mute && t > PA_VOLUME_MUTED) if (pa_operation *o = pa_context_set_sink_input_mute(d->ctx, a.index, 0, nullptr, nullptr)) pa_operation_unref(o);
    }
    pa_threaded_mainloop_unlock(d->ml);
}
void PulseLive::toggleAppMute(const QString &id) {
    if (!m_live) return;
    pa_threaded_mainloop_lock(d->ml);
    bool all = true;
    for (const auto &a : std::as_const(d->shown)) if (a.id == id) all = all && a.mute;
    for (const auto &a : std::as_const(d->shown)) if (a.id == id) if (pa_operation *o = pa_context_set_sink_input_mute(d->ctx, a.index, !all, nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(d->ml);
}
void PulseLive::setOutput(const QString &id) {
    if (!m_live) return;
    pa_threaded_mainloop_lock(d->ml);
    if (pa_operation *o = pa_context_set_default_sink(d->ctx, id.toUtf8().constData(), nullptr, nullptr)) pa_operation_unref(o);
    pa_threaded_mainloop_unlock(d->ml);
}
#endif
