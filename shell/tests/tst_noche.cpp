// Turno de noche: horario, temperatura y la curva que recibe de verdad un compositor (de mentira, con libwayland-server).
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QThread>
#include <atomic>
#include <mutex>
#include <unistd.h>
#include <wayland-server.h>
#include "../src/gammaproto.h"
#include "../src/nightlight.h"

static std::atomic<bool> s_refuse{false};
static std::atomic<int> s_held{0};
static std::mutex s_mx;
static QVector<uint16_t> s_curve;
static constexpr uint32_t N = 256;

struct ControlImpl { void (*set)(wl_client *, wl_resource *, int32_t); void (*destroy)(wl_client *, wl_resource *); };
struct ManagerImpl { void (*get)(wl_client *, wl_resource *, uint32_t, wl_resource *); void (*destroy)(wl_client *, wl_resource *); };
static const ControlImpl control = {
    [](wl_client *, wl_resource *, int32_t fd) { QVector<uint16_t> t(N * 3); const ssize_t n = read(fd, t.data(), N * 6); close(fd); if (n == N * 6) { std::lock_guard<std::mutex> l(s_mx); s_curve = t; } },
    [](wl_client *, wl_resource *r) { wl_resource_destroy(r); }};
static const ManagerImpl manager = {
    [](wl_client *c, wl_resource *, uint32_t id, wl_resource *) {
        wl_resource *r = wl_resource_create(c, &gammaproto::control, 1, id);
        ++s_held;
        wl_resource_set_implementation(r, &control, nullptr, [](wl_resource *) { --s_held; });
        if (s_refuse) wl_resource_post_event(r, 1); else wl_resource_post_event(r, 0, N);
    },
    [](wl_client *, wl_resource *r) { wl_resource_destroy(r); }};

class TstNoche : public QObject {
    Q_OBJECT
    QTemporaryDir dir; wl_display *srv = nullptr; QThread *th = nullptr; std::atomic<bool> run{true};
private slots:
    void initTestCase() {
        qputenv("XDG_RUNTIME_DIR", dir.path().toUtf8()); qunsetenv("WAYLAND_DISPLAY");
        srv = wl_display_create();
        QVERIFY(wl_display_add_socket(srv, "wayland-prueba") == 0);
        qputenv("WAYLAND_DISPLAY", "wayland-prueba");
        wl_global_create(srv, &wl_output_interface, 1, nullptr, [](wl_client *c, void *, uint32_t v, uint32_t id) { wl_resource_create(c, &wl_output_interface, int(v), id); });
        wl_global_create(srv, &gammaproto::manager, 1, nullptr, [](wl_client *c, void *, uint32_t, uint32_t id) { wl_resource_set_implementation(wl_resource_create(c, &gammaproto::manager, 1, id), &manager, nullptr, nullptr); });
        th = QThread::create([this] { while (run) { wl_event_loop_dispatch(wl_display_get_event_loop(srv), 5); wl_display_flush_clients(srv); } });
        th->start();
    }
    void cleanupTestCase() { run = false; th->wait(); delete th; wl_display_destroy_clients(srv); wl_display_destroy(srv); }
    void horario() {
        const auto at = [](int h, int m) { return QDateTime(QDate(2026, 12, 24), QTime(h, m)); };
        QVERIFY(NightLight::dueAt("22:00-07:00", at(23, 0), 0, 0)); QVERIFY(NightLight::dueAt("22:00-07:00", at(6, 59), 0, 0));
        QVERIFY(!NightLight::dueAt("22:00-07:00", at(7, 0), 0, 0)); QVERIFY(!NightLight::dueAt("22:00-07:00", at(21, 59), 0, 0));
        QVERIFY(NightLight::dueAt("13:00-15:00", at(14, 0), 0, 0)); QVERIFY(!NightLight::dueAt("13:00-15:00", at(15, 0), 0, 0));
        for (const char *s : {"", "nada", "25:00-07:00", "10:00-10:00"}) QVERIFY(!NightLight::dueAt(s, at(23, 0), 0, 0));
    }
    void sol() {
        // Madrid, 21 de junio y 21 de diciembre de 2026: 4:44–19:48 y 7:34–16:51 UTC
        QDateTime r, s;
        QVERIFY(NightLight::sun(QDate(2026, 6, 21), 40.42, -3.70, r, s));
        QVERIFY2(qAbs(r.toUTC().time().secsTo(QTime(4, 44))) < 300, qPrintable(r.toUTC().toString())); QVERIFY2(qAbs(s.toUTC().time().secsTo(QTime(19, 48))) < 300, qPrintable(s.toUTC().toString()));
        QVERIFY(NightLight::sun(QDate(2026, 12, 21), 40.42, -3.70, r, s));
        QVERIFY2(qAbs(r.toUTC().time().secsTo(QTime(7, 34))) < 300, qPrintable(r.toUTC().toString())); QVERIFY2(qAbs(s.toUTC().time().secsTo(QTime(16, 51))) < 300, qPrintable(s.toUTC().toString()));
        QCOMPARE(s.toUTC().date(), QDate(2026, 12, 21));
        QVERIFY(!NightLight::sun(QDate(2026, 6, 21), 78.2, 15.6, r, s));      // Svalbard: no se pone
        QVERIFY(NightLight::dueAt("sol", QDateTime(QDate(2026, 12, 21), QTime(12, 0), Qt::UTC), 78.2, 15.6));
    }
    void blanco() {
        double a[3], b[3];
        NightLight::whitePoint(6500, a); for (double v : a) QCOMPARE(v, 1.0);
        NightLight::whitePoint(4000, a); NightLight::whitePoint(2700, b);
        QVERIFY(a[0] == 1.0 && a[1] < 1 && a[2] < a[1]); QVERIFY(b[2] < a[2] && b[1] < a[1]);
    }
    void curva() {
        NightLight n; n.setTemperature(4000);
        QVERIFY(!n.on()); QCOMPARE(int(s_held), 0);
        n.setMode("night"); QVERIFY(n.on());
        QTest::qWait(2200);
        QVERIFY(!n.veil()); QCOMPARE(int(s_held), 1);
        double w[3]; NightLight::whitePoint(4000, w);
        { std::lock_guard<std::mutex> l(s_mx);
          QCOMPARE(s_curve.size(), int(N * 3)); QCOMPARE(int(s_curve[0]), 0); QCOMPARE(int(s_curve[N * 2]), 0);      // el negro sigue negro
          QCOMPARE(int(s_curve[N - 1]), 65535); QVERIFY(qAbs(s_curve[N * 3 - 1] - qRound(65535 * w[2])) <= 1); }
        n.setMode(""); QTest::qWait(2200);
        QCOMPARE(int(s_held), 0);                                              // se sueltan: vuelve la curva del compositor
    }
    void sinCurvas() {
        s_refuse = true;
        NightLight n; n.setMode("night");
        QTRY_VERIFY(n.veil());
        n.setMode(""); QVERIFY(!n.veil());
        s_refuse = false;
    }
    void saltar() {
        NightLight n; const QTime t = QTime::currentTime();
        n.setSchedule(t.addSecs(-3600).toString("HH:mm") + "-" + t.addSecs(3600).toString("HH:mm"));
        QVERIFY(n.due() && n.on());
        n.setSkip(true); QVERIFY(n.due() && !n.on());
        n.setSchedule(""); QVERIFY(!n.due() && !n.skip());
    }
};
QTEST_GUILESS_MAIN(TstNoche)
#include "tst_noche.moc"
