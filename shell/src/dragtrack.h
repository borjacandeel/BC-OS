#pragma once
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QObject>
#include <QPointer>
#include <QWindow>

// Sigue el puntero de un arrastre que ha perdido a su dueño: en Archivos, al mantener algo sobre una carpeta esta se
// abre y el icono que se arrastraba (y su MouseArea) desaparece. El compositor sigue mandando los movimientos a la
// ventana mientras el botón esté pulsado; aquí se recogen hasta que se suelta.
class DragTracker : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
public:
    using QObject::QObject;
    bool active() const { return !m_win.isNull(); }
    Q_INVOKABLE void follow(QWindow *w) {
        if (!w || m_win) return;
        m_win = w;
        w->installEventFilter(this);
        emit activeChanged();
    }
    Q_INVOKABLE void stop() {
        if (!m_win) return;
        m_win->removeEventFilter(this);
        m_win = nullptr;
        emit activeChanged();
    }
signals:
    void activeChanged();
    void moved(double x, double y, int modifiers);
    void dropped(double x, double y, int modifiers);
    void cancelled();

protected:
    bool eventFilter(QObject *o, QEvent *e) override {
        if (o != m_win) return false;
        switch (e->type()) {
        case QEvent::MouseMove: {
            auto *m = static_cast<QMouseEvent *>(e);
            m_pos = m->position();
            // Se soltó fuera sin avisar: el arrastre se ha acabado
            if (!(m->buttons() & Qt::LeftButton)) { stop(); emit cancelled(); return false; }
            emit moved(m_pos.x(), m_pos.y(), int(m->modifiers()));
            return true;
        }
        case QEvent::MouseButtonRelease: {
            auto *m = static_cast<QMouseEvent *>(e);
            if (m->button() != Qt::LeftButton) return true;
            m_pos = m->position();
            stop();
            emit dropped(m_pos.x(), m_pos.y(), int(m->modifiers()));
            return false;      // que Qt suelte también lo suyo
        }
        case QEvent::MouseButtonPress: return true;
        case QEvent::KeyPress:
            if (static_cast<QKeyEvent *>(e)->key() == Qt::Key_Escape) { stop(); emit cancelled(); return true; }
            return false;
        case QEvent::Close: case QEvent::Hide: stop(); emit cancelled(); return false;
        default: return false;
        }
    }

private:
    QPointer<QWindow> m_win;
    QPointF m_pos;
};
