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
//   win ultima|principal   a qué ventana de la app van las órdenes (la última abierta, por ejemplo la de redactar)
// Coordenadas lógicas de la pantalla (o de la ventana en modo app). Los eventos se entregan a la superficie que hay
// debajo, en orden de capa, como lo haría el compositor.
#include <QCoreApplication>
#include <QFile>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPointer>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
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
            } else if (c.op == "win" && !c.a.isEmpty()) {
                if (!m_first) m_first = m_main; m_main = c.a[0] == "ultima" ? last(m_first) : m_first.data(); m_over = nullptr;
            } else if (c.op == "js" && !c.a.isEmpty()) {
                QQmlExpression ex(QQmlEngine::contextForObject(m_main), m_main, c.a[0]);
                ex.evaluate();
                if (ex.hasError()) qWarning() << "BC_BURST_MOUSE js:" << ex.error().toString();
            }
        }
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

private:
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
