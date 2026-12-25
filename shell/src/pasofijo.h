#pragma once
// Reloj de animaciones a paso fijo para revisar movimientos (BC_PASO=<archivo o tubería>, solo con --screenshot y BC_BURST).
// Cada fotograma avanza exactamente 1/60 s, tarde lo que tarde en dibujarse: la misma escena da siempre los mismos
// fotogramas, y tools/bench/golpes.py los compara uno a uno para encontrar lo que cambia de golpe.
#include <QAnimationDriver>
#include <QFile>
#include <QImage>
#include <QPainter>
#include <QVariantAnimation>

class PasoFijo : public QAnimationDriver {
public:
    static bool on() { return qEnvironmentVariableIsSet("BC_PASO"); }
    explicit PasoFijo(QObject *p) : QAnimationDriver(p) {
        install();
        // Siempre hay algo en marcha: si solo quedasen pausas y temporizadores, Qt los llevaría en tiempo real
        auto *a = new QVariantAnimation(this);
        a->setStartValue(0.0); a->setEndValue(1.0); a->setDuration(1000); a->setLoopCount(-1); a->start();
        m_out.setFileName(qEnvironmentVariable("BC_PASO"));
    }
    void step() { if (isRunning()) { m_ms += 1000.0 / 60; advance(); } }
    qint64 elapsed() const override { return isRunning() ? qRound64(m_ms) : 0; }
    // Ancho y alto (int32) una vez y después cada fotograma en BGRX sin comprimir
    bool write(const QImage &i) {
        QImage f = i;
        if (i.hasAlphaChannel()) {        // sobre un color liso: sin él, un fundido de una ventana transparente parecía entero desde el principio
            f = QImage(i.size(), QImage::Format_RGB32); f.setDevicePixelRatio(i.devicePixelRatio()); f.fill(QColor("#22324f"));
            QPainter(&f).drawImage(QPointF(), i);
        } else f = i.convertToFormat(QImage::Format_RGB32);
        if (!m_out.isOpen()) {
            if (!m_out.open(QIODevice::WriteOnly)) return false;
            m_size = f.size(); const qint32 wh[2] = {f.width(), f.height()}; m_out.write(reinterpret_cast<const char *>(wh), sizeof wh);
        }
        const QImage g = f.size() == m_size ? f : f.copy(QRect(QPoint(), m_size));
        for (int y = 0; y < g.height(); ++y) if (m_out.write(reinterpret_cast<const char *>(g.constScanLine(y)), g.width() * 4) < 0) return false;
        return true;
    }
protected:
    void start() override { m_ms = 0; QAnimationDriver::start(); }
private:
    double m_ms = 0;
    QFile m_out;
    QSize m_size;
};
