// Cuadrícula de un mes en pequeño (barra lateral del Calendario y vista Año), dibujada de una vez.
// Antes eran 42 casillas con su texto, su círculo y su zona de ratón por mes: la vista Año creaba más de mil objetos, y en
// un equipo lento eso eran 50 ms parada y otros 40 en cada fotograma del fundido.
#pragma once
#include <QColor>
#include <QDate>
#include <QFont>
#include <QPainter>
#include <QQuickPaintedItem>
#include <QStringList>

class MiniMonthItem : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(int year MEMBER m_year NOTIFY changed)
    Q_PROPERTY(int month MEMBER m_month NOTIFY changed)              // 0–11, como en JavaScript
    Q_PROPERTY(int today MEMBER m_today NOTIFY changed)              // aaaammdd: sin zonas horarias de por medio
    Q_PROPERTY(QStringList names MEMBER m_names NOTIFY changed)      // cabecera; vacía = sin ella
    Q_PROPERTY(qreal rowHeight MEMBER m_rh NOTIFY changed)
    Q_PROPERTY(QFont font MEMBER m_font NOTIFY changed)
    Q_PROPERTY(QColor primary MEMBER m_primary NOTIFY changed)
    Q_PROPERTY(QColor secondary MEMBER m_secondary NOTIFY changed)
    Q_PROPERTY(QColor accent MEMBER m_accent NOTIFY changed)
public:
    explicit MiniMonthItem(QQuickItem *parent = nullptr) : QQuickPaintedItem(parent) { connect(this, &MiniMonthItem::changed, this, [this] { update(); }); }
    QDate firstCell() const { const QDate f(m_year, m_month + 1, 1); return f.addDays(1 - f.dayOfWeek()); }
    void paint(QPainter *p) override {
        if (width() < 7 || m_rh < 1 || !QDate(m_year, m_month + 1, 1).isValid()) return;
        const qreal cw = width() / 7;
        qreal y0 = 0;
        p->setFont(m_font);
        p->setRenderHints(QPainter::Antialiasing | QPainter::TextAntialiasing);
        if (!m_names.isEmpty()) {
            p->setPen(m_secondary);
            for (int i = 0; i < 7; ++i) p->drawText(QRectF(i * cw, 0, cw, m_rh), Qt::AlignCenter, m_names.value(i));
            y0 = m_rh;
        }
        QDate d = firstCell();
        for (int i = 0; i < 42; ++i, d = d.addDays(1)) {
            const bool in = d.month() == m_month + 1, isToday = in && d.year() * 10000 + d.month() * 100 + d.day() == m_today;
            const QRectF r((i % 7) * cw, y0 + (i / 7) * m_rh, cw, m_rh);
            if (isToday) {
                const qreal s = qMin(m_rh - 4, cw - 2);
                p->setPen(Qt::NoPen); p->setBrush(m_accent);
                p->drawEllipse(r.center(), s / 2, s / 2);
            }
            QColor c = isToday ? QColor(Qt::white) : in && i % 7 < 5 ? m_primary : m_secondary;
            if (!in) c.setAlphaF(c.alphaF() * 0.45);
            p->setPen(c);
            p->drawText(r, Qt::AlignCenter, QString::number(d.day()));
        }
    }
signals:
    void changed();
private:
    int m_year = 2026, m_month = 0;
    int m_today = 0;
    QStringList m_names;
    qreal m_rh = 24;
    QFont m_font;
    QColor m_primary = Qt::white, m_secondary = Qt::gray, m_accent = Qt::red;
};
