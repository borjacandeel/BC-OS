#pragma once
#include <QImage>
#include <QQuickPaintedItem>
#include <QTransform>
#include <QRectF>
#include <QPointF>

// Efecto genio de macOS dibujado fila a fila en C++ (sin franjas): cada fila de destino toma su fila de la captura
// (interpolando entre dos filas) y la estira entre los bordes curvos del embudo con muestreo bilineal y bordes
// suavizados (cobertura parcial del primer y último píxel). Funciona igual con render por software y con GPU.
class GenieItem : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY changed)
    Q_PROPERTY(QRectF from READ from WRITE setFrom NOTIFY changed)
    Q_PROPERTY(QPointF target READ target WRITE setTarget NOTIFY changed)
    Q_PROPERTY(qreal iconSize READ iconSize WRITE setIconSize NOTIFY changed)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY changed)
    Q_PROPERTY(qreal progress READ progress WRITE setProgress NOTIFY changed)
    Q_PROPERTY(int side READ side WRITE setSide NOTIFY changed)   // Dock: 0 abajo, 1 izquierda, 2 derecha
public:
    explicit GenieItem(QQuickItem *parent = nullptr);
    QString source() const { return m_source; }
    void setSource(const QString &s);
    QRectF from() const { return m_from; }
    void setFrom(const QRectF &r) { m_from = r; update(); emit changed(); }
    QPointF target() const { return m_target; }
    void setTarget(const QPointF &p) { m_target = p; update(); emit changed(); }
    qreal iconSize() const { return m_icon; }
    void setIconSize(qreal s) { m_icon = s; update(); emit changed(); }
    // Esquinas de la ventana: la captura es rectangular y en ellas se veía el fondo de pantalla
    qreal radius() const { return m_radius; }
    void setRadius(qreal r) { m_radius = r; emit changed(); }
    int side() const { return m_side; }
    void setSide(int s) { m_side = s; m_smallKey = 0; update(); emit changed(); }
    qreal progress() const { return m_p; }
    // Solo se repinta la zona que ocupa el efecto (la de este fotograma y la del anterior), no toda la pantalla
    void setProgress(qreal p) { m_p = p; const QRect b = toScreen().mapRect(box()); update(b.united(m_lastBox).adjusted(-2, -2, 2, 2)); m_lastBox = b; emit changed(); }
    void paint(QPainter *painter) override;
    QRect box() const;   // zona del efecto en el fotograma actual (calculada «hacia abajo»)
    QTransform toScreen() const;   // de «hacia abajo» a la pantalla (con el Dock a un lado, girado)
signals:
    void changed();
private:
    QString m_source;
    QImage m_img;          // captura en ARGB32 premultiplicado
    QImage m_frame;        // fotograma (reutilizado)
    QImage m_small;        // captura reducida al tamaño lógico de la ventana
    qint64 m_smallKey = 0;
    QRect m_lastBox;
    QRectF m_from;
    QPointF m_target;
    qreal m_icon = 48, m_p = 0;
    qreal m_radius = 0;
    int m_side = 0;
};
