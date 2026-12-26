#pragma once
// BC_BURST_MOUSE=<guion>: puntero guionizado para grabar vídeos de demostración (solo con --screenshot y BC_FRAMES=1).
// Cada línea: «<ms> <orden> [args]», con <ms> en tiempo de ANIMACIÓN desde el inicio de la ráfaga.
//   move X Y [dur]   ir de donde esté a (X, Y) en dur ms (500 por defecto), con aceleración suave
//   click | rclick | dclick    clic izquierdo, derecho o doble donde esté el puntero
//   down | up        pulsar o soltar el botón izquierdo (arrastrar: down, move…, up)
//   wheel DY         rueda (DY en píxeles; negativo = bajar)
//   type TEXTO       teclear (un carácter cada 110 ms) en el campo con foco
//   key NOMBRE       Return, Escape, Space, Tab, Up, Down, Left, Right, Backspace
//   js CÓDIGO        evaluar JavaScript en el contexto del panel
//   shot ARCHIVO     captura de la ventana en ese momento
//   explora X0 Y0 X1 Y1 [no|esc]   recorrer solo todo lo que se puede pulsar en esa zona: pasar por encima, pulsar y Esc
//   mono SEMILLA     sin parar y sin volver atrás: clics, clic derecho, doble clic, arrastres, rueda y teclas al azar (repetible)
//   win ultima|principal|scope:<nombre>   a qué ventana de la app van las órdenes (la última abierta, por ejemplo la de redactar)
// Coordenadas lógicas de la pantalla (o de la ventana en modo app). Los eventos se entregan a la superficie que hay
// debajo, en orden de capa, como lo haría el compositor.
#include <QCoreApplication>
#include <QFile>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPointer>
#include <QRandomGenerator>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSet>
#include <QWheelEvent>
#include <QtMath>

class BurstMouse {
public:
    struct Cmd { qint64 t; QString op; QStringList a; bool done = false; };

    bool load(const QString &path, QQuickWindow *main, bool appMode) {
        m_main = main; m_app = appMode;
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) return false;
        while (!f.atEnd()) {
            const QString line = QString::fromUtf8(f.readLine()).trimmed();
            if (line.isEmpty() || line.startsWith('#')) continue;
            const QString t = line.section(' ', 0, 0), op = line.section(' ', 1, 1), rest = line.section(' ', 2);
            if (op == "type") {   // un carácter cada 110 ms
                for (int i = 0; i < rest.size(); ++i) m_cmds.append({t.toLongLong() + i * 110, "char", {rest.mid(i, 1)}});
                continue;
            }
            m_cmds.append({t.toLongLong(), op, op == "js" ? QStringList{rest} : rest.split(' ', Qt::SkipEmptyParts)});
        }
        std::stable_sort(m_cmds.begin(), m_cmds.end(), [](const Cmd &a, const Cmd &b) { return a.t < b.t; });
        return true;
    }

    QPointF pos() const { return m_pos; }
    bool pressed() const { return m_buttons != Qt::NoButton; }
    bool toured() const { return m_toured; }
    int clicks() const { return m_clickFlag; }

    void step(qint64 ms) {
        m_clickFlag = 0;
        for (Cmd &c : m_cmds) {
            if (c.done || c.t > ms) continue;
            c.done = true;
            if (c.op == "move" && c.a.size() >= 2) {
                m_from = m_pos; m_to = QPointF(c.a[0].toDouble(), c.a[1].toDouble());
                m_t0 = c.t; m_dur = c.a.size() > 2 ? c.a[2].toDouble() : 500; m_moving = true;
            } else if (c.op == "click" || c.op == "rclick" || c.op == "dclick") {
                const Qt::MouseButton b = c.op == "rclick" ? Qt::RightButton : Qt::LeftButton;
                button(QEvent::MouseButtonPress, b, b); button(QEvent::MouseButtonRelease, b, Qt::NoButton);
                if (c.op == "dclick") {
                    button(QEvent::MouseButtonPress, b, b); button(QEvent::MouseButtonDblClick, b, b);
                    button(QEvent::MouseButtonRelease, b, Qt::NoButton);
                }
                m_clickFlag = c.op == "rclick" ? 2 : 1;
            } else if (c.op == "down") {
                button(QEvent::MouseButtonPress, Qt::LeftButton, Qt::LeftButton); m_clickFlag = 1;
            } else if (c.op == "up") {
                button(QEvent::MouseButtonRelease, Qt::LeftButton, Qt::NoButton);
            } else if (c.op == "wheel" && !c.a.isEmpty()) {
                QPointF local; QQuickWindow *w = hit(m_pos, local);
                const int dy = c.a[0].toInt();
                QWheelEvent ev(local, m_pos, QPoint(0, dy), QPoint(0, dy * 3), m_buttons, Qt::NoModifier, Qt::NoScrollPhase, false);
                ev.setTimestamp(quint64(ms) + 1000);   // sin marca de tiempo, Flickable descarta los giros seguidos
                QCoreApplication::sendEvent(w, &ev);
            } else if (c.op == "char" && !c.a.isEmpty()) {
                key(0, c.a[0]);
            } else if (c.op == "key" && !c.a.isEmpty()) {
                static const QHash<QString, int> names{{"Return", Qt::Key_Return}, {"Escape", Qt::Key_Escape}, {"Space", Qt::Key_Space},
                    {"Tab", Qt::Key_Tab}, {"Up", Qt::Key_Up}, {"Down", Qt::Key_Down}, {"Left", Qt::Key_Left}, {"Right", Qt::Key_Right},
                    {"Backspace", Qt::Key_Backspace}, {"Delete", Qt::Key_Delete}, {"Home", Qt::Key_Home}, {"End", Qt::Key_End}, {"Comma", Qt::Key_Comma}};
                // «Ctrl+Shift+C»: modificadores por delante
                QStringList parts = c.a[0].split('+'); const QString last = parts.takeLast(); Qt::KeyboardModifiers mods;
                for (const QString &p : std::as_const(parts)) mods |= p == "Ctrl" ? Qt::ControlModifier : p == "Shift" ? Qt::ShiftModifier : p == "Alt" ? Qt::AltModifier : Qt::MetaModifier;
                key(names.value(last, last.size() == 1 ? last[0].toUpper().unicode() : 0), last == "Space" ? QStringLiteral(" ") : QString(), mods);
            } else if (c.op == "shot" && !c.a.isEmpty()) {
                m_main->grabWindow().save(c.a[0]);
            } else if (c.op == "explora" && c.a.size() >= 4) {
                m_zone = QRectF(QPointF(c.a[0].toDouble(), c.a[1].toDouble()), QPointF(c.a[2].toDouble(), c.a[3].toDouble()));
                m_seen.clear(); m_kinds.clear(); m_tour = c.t; m_phase = 0; m_onlyHover = c.a.value(4) == "no";
            } else if (c.op == "mono" && !c.a.isEmpty()) {
                m_rnd.seed(c.a[0].toUInt()); m_mono = c.t; m_zone = QRectF(0, 0, 1e5, 1e5);
            } else if (c.op == "win" && !c.a.isEmpty()) {
                if (!m_first) m_first = m_main; m_over = nullptr;
                m_scope = c.a[0].startsWith("scope:") ? c.a[0].mid(6) : QString();
                m_main = c.a[0] == "ultima" ? last(m_first) : c.a[0].startsWith("scope:") ? scoped(c.a[0].mid(6), m_first) : m_first.data();
            } else if (c.op == "js" && !c.a.isEmpty()) {
                QQmlExpression ex(QQmlEngine::contextForObject(m_main), m_main, c.a[0]);
                ex.evaluate();
                if (ex.hasError()) qWarning() << "BC_BURST_MOUSE js:" << ex.error().toString();
            }
        }
        if (m_tour > 0 && ms >= m_tour) tour(ms);
        if (m_mono > 0 && ms >= m_mono) mono(ms);
        if (m_moving) {
            const qreal u = m_dur <= 0 ? 1.0 : qBound(0.0, (ms - m_t0) / m_dur, 1.0);
            const qreal e = u < 0.5 ? 4 * u * u * u : 1 - qPow(-2 * u + 2, 3) / 2;   // ease-in-out cúbica
            m_pos = m_from + (m_to - m_from) * e;
            if (u >= 1.0) m_moving = false;
            moveTo();
        } else if (!m_started) moveTo();
        m_started = true;
    }

    // la última ventana normal que se ha abierto (o la principal, si no hay más)
    static QQuickWindow *last(QQuickWindow *main) { QQuickWindow *r = main; for (QWindow *w : QGuiApplication::topLevelWindows()) if (auto *q = qobject_cast<QQuickWindow *>(w); q && q != main && q->isVisible() && !q->transientParent() && q->width() > 200) r = q; return r; }

    // una superficie del panel (Dock, barra, Centro de control…) por su nombre
    static QQuickWindow *scoped(const QString &n, QQuickWindow *other = nullptr) {
        QQuickWindow *r = nullptr;
        for (QWindow *w : QGuiApplication::topLevelWindows()) if (w->property("scope").toString() == n && (!r || w->isVisible())) r = qobject_cast<QQuickWindow *>(w);
        return r ? r : other;
    }

private:
    struct Spot { QString name; QPointF at; QString kind; };
    // Lo que se puede pulsar, en orden de pintado, recortado por quien recorte
    static void walk(QQuickItem *i, QRectF clip, QList<QPair<QQuickItem *, QRectF>> &out) {
        if (!i->isVisible() || !i->isEnabled() || i->opacity() < .05) return;
        const QRectF r = i->mapRectToScene(QRectF(0, 0, i->width(), i->height()));
        if (i->clip()) clip = clip.intersected(r);
        if (i->inherits("QQuickMouseArea") && i->property("enabled").toBool()) { const QRectF v = r.intersected(clip); if (v.width() > 4 && v.height() > 4) out.append({i, v}); }
        QList<QQuickItem *> kids = i->childItems();
        std::stable_sort(kids.begin(), kids.end(), [](QQuickItem *a, QQuickItem *b) { return a->z() < b->z(); });
        for (QQuickItem *k : std::as_const(kids)) walk(k, clip, out);
    }
    static QString label(QQuickItem *i, int depth = 0) {
        const QString t = i->property("text").toString();
        if (!t.isEmpty() && i->isVisible()) return t.left(40).simplified();
        if (depth < 4) for (QQuickItem *k : i->childItems()) if (const QString l = label(k, depth + 1); !l.isEmpty()) return l;
        return {};
    }
    QList<Spot> spots() const {
        QList<QPair<QQuickItem *, QRectF>> all; walk(m_main->contentItem(), QRectF(0, 0, m_main->width(), m_main->height()), all);
        QList<Spot> r; const QPointF o(m_main->property("originX").toReal(), m_main->property("originY").toReal());
        for (const auto &a : std::as_const(all)) {
            const QPointF c = a.second.center(); if (!m_zone.contains(c) || (m_app && c.x() < 118 && c.y() < 68)) continue;   // sin cerrar la ventana
            QQuickItem *top = nullptr; for (const auto &b : std::as_const(all)) if (b.second.contains(c)) top = b.first;
            if (top != a.first) continue;
            QString n; QQuickItem *q = a.first; for (int k = 0; k < 3 && q && n.isEmpty(); ++k, q = q->parentItem()) n = label(q);
            r.append({n + QString(" @%1,%2").arg(qRound(c.x())).arg(qRound(c.y())), c + o,
                      QString("%1 %2 %3").arg(a.first->parentItem() ? a.first->parentItem()->metaObject()->className() : "").arg(qRound(a.first->width() / 6)).arg(qRound(a.first->height() / 6))});
        }
        std::stable_sort(r.begin(), r.end(), [](const Spot &a, const Spot &b) { return qRound(a.at.y() / 8) != qRound(b.at.y() / 8) ? a.at.y() < b.at.y() : a.at.x() < b.at.x(); });
        return r;
    }
    void mono(qint64 ms) {
        const auto say = [ms](const QString &t) { fprintf(stderr, "# %lld %s\n", (long long)ms, qPrintable(t)); };
        const auto any = [this](int n) { return int(m_rnd.bounded(n)); };
        const auto down = [this](Qt::MouseButton b) { button(QEvent::MouseButtonPress, b, b); };
        const auto up = [this](Qt::MouseButton b) { button(QEvent::MouseButtonRelease, b, Qt::NoButton); };
        static const QStringList skip = qEnvironmentVariable("BC_BURST_SIN").split('|', Qt::SkipEmptyParts);
        m_mono = ms + 40 + any(any(4) ? 160 : 700);      // casi siempre deprisa, a media animación; a veces, deja que acabe
        if (!m_first) m_first = m_main;
        if (m_app) m_main = last(m_first);
        else if (!m_drag) {      // el panel: cada vez una superficie, casi siempre lo que esté abierto encima; y de vez en cuando se abre algo (BC_BURST_ABRE, una orden por línea)
            static const QStringList opens = qEnvironmentVariable("BC_BURST_ABRE").split('\n', Qt::SkipEmptyParts);
            if (!opens.isEmpty() && !any(8)) { const QString js = opens[any(opens.size())]; say("abre " + js.left(90)); m_cmds.append({ms, "js", {js}}); m_mono = ms + 100 + any(700); return; }
            QList<QQuickWindow *> l; for (QWindow *w : QGuiApplication::topLevelWindows()) if (auto *q = qobject_cast<QQuickWindow *>(w); q && q->isVisible() && q->width() > 2) { const QString n = q->property("scope").toString(); for (int k = n == "bc-popups" || n == "bc-full" ? 8 : 1; k--;) l << q; }
            if (!l.isEmpty()) m_main = l[any(l.size())];
        }
        if (!m_to.isNull() && m_drag) { m_pos = m_drag == 1 ? m_to : (m_pos + m_to) / 2; moveTo(); if (!--m_drag) up(Qt::LeftButton); return; }
        QList<Spot> all = spots(); const int w = any(100);
        all.removeIf([](const Spot &s) { for (const QString &k : skip) if (s.name.startsWith(k)) return true; return false; });
        if (w >= 90 || all.isEmpty()) {
            static const QStringList keys{"Return", "Escape", "Escape", "Tab", "Up", "Down", "Left", "Right", "Delete", "Backspace", "Space", "Ctrl+Z", "Ctrl+A", "Ctrl+C", "Ctrl+V", "Ctrl+X", "Ctrl+N", "Ctrl+F", "Home", "End"},
                texts{"a", "hola", "ñ", "12", "%1", "<b>x", "/", "ana@ejemplo.es", "31/12/2026", "'\"\\\\"};
            if (any(3)) { const QString k = keys[any(keys.size())]; say("tecla " + k); m_cmds.append({ms, "key", {k}}); }
            else { const QString t = texts[any(texts.size())]; say("escribe " + t); for (const QChar c : t) key(0, QString(c)); }
            return;
        }
        // de seis al azar, el que menos se ha tocado: así llega a todos los rincones y no se queda en lo que más abunda
        Spot s = all[any(all.size())]; const auto id = [this](const Spot &x) { return m_main->property("scope").toString() + x.name.section(" @", 0, 0) + x.kind; };
        for (int k = 0; k < 5; ++k) if (const Spot x = all[any(all.size())]; m_used.value(id(x)) < m_used.value(id(s))) s = x;
        ++m_used[id(s)]; m_pos = s.at; m_moving = false; moveTo();
        if (w < 62) { say("clic " + s.name); down(Qt::LeftButton); up(Qt::LeftButton); }
        else if (w < 72) { say("clic derecho " + s.name); down(Qt::RightButton); up(Qt::RightButton); }
        else if (w < 78) { say("doble " + s.name); down(Qt::LeftButton); up(Qt::LeftButton); down(Qt::LeftButton); button(QEvent::MouseButtonDblClick, Qt::LeftButton, Qt::LeftButton); up(Qt::LeftButton); }
        else if (w < 85) { m_to = all[any(all.size())].at; m_drag = 4; say("arrastra " + s.name); down(Qt::LeftButton); m_mono = ms + 40; }
        else { say("rueda " + s.name); m_cmds.append({ms, "wheel", {QString::number((any(2) ? 1 : -1) * (60 + any(400)))}}); }
    }
    void tour(qint64 ms) {
        const auto say = [ms](const QString &t) { fprintf(stderr, "# %lld %s\n", (long long)ms, qPrintable(t)); };
        if (m_phase == 0) {
            static const QStringList skip = qEnvironmentVariable("BC_BURST_SIN").split('|', Qt::SkipEmptyParts);      // nombres que no se tocan
            const auto avoid = [](const QString &n) { for (const QString &k : skip) if (n.startsWith(k)) return true; return false; };
            for (const Spot &s : spots()) if (!m_seen.contains(s.name) && m_kinds.value(s.kind) < 6 && !avoid(s.name)) {   // de cada lista larga (días, filas…), seis
                m_seen.insert(s.name); ++m_kinds[s.kind]; m_name = s.name; say("encima: " + m_name);
                m_from = m_pos; m_to = s.at; m_t0 = ms; m_dur = 120; m_moving = true; m_tour = ms + 480; m_phase = m_onlyHover ? 0 : 1; return;
            }
            m_tour = 0; m_toured = true; say("fin"); return;
        }
        if (m_phase == 1) { say("pulsar: " + m_name); button(QEvent::MouseButtonPress, Qt::LeftButton, Qt::LeftButton); m_tour = ms + 60; m_phase = 2; return; }
        if (m_phase == 2) { button(QEvent::MouseButtonRelease, Qt::LeftButton, Qt::NoButton); m_tour = ms + 700; m_phase = 3; return; }
        static const QString open = qEnvironmentVariable("BC_BURST_ABRE");      // lo que se cierra al pulsar o con Esc se vuelve a abrir
        if (m_phase == 4) {
            QQmlExpression ex(QQmlEngine::contextForObject(m_first ? m_first.data() : m_main), m_first ? m_first.data() : m_main, open); ex.evaluate();
            if (!m_scope.isEmpty()) m_main = scoped(m_scope, m_first);
            m_tour = ms + 900; m_phase = 0; return;
        }
        say("Esc tras: " + m_name); key(Qt::Key_Escape, {}); m_tour = ms + 550; m_phase = open.isEmpty() ? 0 : 4;
    }
    QRandomGenerator m_rnd; qint64 m_mono = 0; int m_drag = 0; QHash<QString, int> m_used;
    QRectF m_zone; QSet<QString> m_seen; QHash<QString, int> m_kinds; QString m_name, m_scope; qint64 m_tour = 0; int m_phase = 0; bool m_toured = false, m_onlyHover = false;

    QQuickWindow *hit(QPointF g, QPointF &local) const {
        if (!m_app) {
            static const QStringList order{"overlay", "top", "bottom", "background"};
            const auto wins = QGuiApplication::topLevelWindows();
            for (const QString &layer : order) {
                for (int i = wins.size() - 1; i >= 0; --i) {
                    auto *qw = qobject_cast<QQuickWindow *>(wins[i]);
                    if (!qw || qw == m_main || !qw->isVisible() || qw->property("layer").toString() != layer
                        || qw->property("passthrough").toBool()) continue;
                    const QRectF r(qw->property("originX").toReal(), qw->property("originY").toReal(), qw->width(), qw->height());
                    if (!r.contains(g)) continue;
                    const QPointF l = g - r.topLeft();
                    const QRectF ir = qw->property("inputRect").toRectF();
                    if (!ir.isEmpty() && !ir.contains(l)) continue;
                    local = l; return qw;
                }
            }
        }
        local = g; return m_main;
    }
    void moveTo() {
        QPointF local; QQuickWindow *w = hit(m_pos, local);
        if (w != m_over) {
            if (m_over) { QEvent leave(QEvent::Leave); QCoreApplication::sendEvent(m_over, &leave); }
            QEnterEvent enter(local, local, m_pos); QCoreApplication::sendEvent(w, &enter);
            m_over = w;
        }
        QMouseEvent ev(QEvent::MouseMove, local, local, m_pos, Qt::NoButton, m_buttons, Qt::NoModifier);
        QCoreApplication::sendEvent(m_grab ? m_grab.data() : w, &ev);
    }
    void button(QEvent::Type type, Qt::MouseButton b, Qt::MouseButtons after) {
        QPointF local; QQuickWindow *w = hit(m_pos, local);
        if (type == QEvent::MouseButtonPress) m_grab = w;
        if (qEnvironmentVariableIsSet("BC_BURST_MOUSE_DEBUG"))
            qWarning() << "ratón" << type << w->property("scope").toString() << w->property("layer").toString() << local;
        QQuickWindow *target = (type == QEvent::MouseButtonRelease && m_grab) ? m_grab.data() : w;
        if (target != w) local = m_pos - QPointF(target->property("originX").toReal(), target->property("originY").toReal());
        m_buttons = after;
        QMouseEvent ev(type, local, local, m_pos, b, after, Qt::NoModifier);
        QCoreApplication::sendEvent(target, &ev);
        if (type == QEvent::MouseButtonRelease) m_grab = nullptr;
    }
    void key(int k, const QString &text, Qt::KeyboardModifiers mods = Qt::NoModifier) {
        QQuickWindow *target = nullptr;
        for (QWindow *w : QGuiApplication::topLevelWindows()) {
            auto *qw = qobject_cast<QQuickWindow *>(w);
            if (qw && qw->isVisible() && qw->activeFocusItem() && qw->activeFocusItem()->inherits("QQuickTextInput")) { target = qw; break; }
        }
        if (!target) target = qobject_cast<QQuickWindow *>(QGuiApplication::focusWindow());
        if (!target) target = m_over ? m_over.data() : m_main;
        QKeyEvent press(QEvent::KeyPress, k, mods, text), release(QEvent::KeyRelease, k, mods, text);
        QCoreApplication::sendEvent(target, &press); QCoreApplication::sendEvent(target, &release);
    }

    QList<Cmd> m_cmds;
    QQuickWindow *m_main = nullptr; QPointer<QQuickWindow> m_first;
    bool m_app = false, m_moving = false, m_started = false;
    QPointF m_pos{-50, -50}, m_from, m_to;
    qint64 m_t0 = 0; qreal m_dur = 0;
    Qt::MouseButtons m_buttons = Qt::NoButton;
    QPointer<QQuickWindow> m_over, m_grab;
    int m_clickFlag = 0;
};
