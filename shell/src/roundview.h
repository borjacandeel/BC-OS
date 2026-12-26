#pragma once
#include <QQuickItem>

// Enseña una imagen ya cargada (`image`, un Image de QML) recortada a este rectángulo con las esquinas de abajo
// redondeadas y suavizadas. El «clip» de Qt es rectangular: una foto ampliada tapaba las esquinas de la ventana.
// Con nodos corrientes del grafo de escena: sirve igual con gráfica y por software, sin copiar la imagen ni sombreadores.
class QSGNode;
class RoundView : public QQuickItem {
    Q_OBJECT
    Q_PROPERTY(QQuickItem *image READ image WRITE setImage NOTIFY changed)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY changed)
    Q_PROPERTY(bool leftCorner READ leftCorner WRITE setLeftCorner NOTIFY changed)   // también la inferior izquierda
    Q_PROPERTY(QRectF place READ place WRITE setPlace NOTIFY changed)                // la imagen sin girar, en este elemento
    Q_PROPERTY(qreal turn READ turn WRITE setTurn NOTIFY changed)                    // giro sobre su centro, en grados
public:
    explicit RoundView(QQuickItem *parent = nullptr) : QQuickItem(parent) { setFlag(ItemHasContents); }
    QQuickItem *image() const { return m_image; }
    void setImage(QQuickItem *i) { if (i != m_image) { m_image = i; poke(); } }
    qreal radius() const { return m_radius; }
    void setRadius(qreal r) { if (r != m_radius) { m_radius = r; poke(); } }
    bool leftCorner() const { return m_left; }
    void setLeftCorner(bool l) { if (l != m_left) { m_left = l; poke(); } }
    QRectF place() const { return m_place; }
    void setPlace(const QRectF &p) { if (p != m_place) { m_place = p; poke(); } }
    qreal turn() const { return m_turn; }
    void setTurn(qreal t) { if (t != m_turn) { m_turn = t; poke(); } }

    // Trozos en que se parte la vista: rectángulo y opacidad (0–1). Puro, para las pruebas
    struct Piece { QRectF r; qreal o; };
    static QList<Piece> pieces(const QSizeF &size, qreal radius, qreal dpr, bool left);
signals:
    void changed();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
private:
    void fill(QSGNode *root);
    void poke() { update(); emit changed(); }
    QPointer<QQuickItem> m_image;
    qreal m_radius = 0, m_turn = 0;
    bool m_left = false;
    QRectF m_place;
};
