#pragma once
#include <QQuickItem>
#include <memory>
class QSGTexture;

// Sombra de las ventanas: el marco de assets/window-shadow.png sin su centro. Con BorderImage el centro, transparente
// del todo, también se dibujaba estirado a toda la ventana: por software, un millón de píxeles interpolados en cada
// fotograma de cada app (el 40 % de lo que costaba redimensionar).
class ShadowFrame : public QQuickItem {
    Q_OBJECT
public:
    explicit ShadowFrame(QQuickItem *parent = nullptr) : QQuickItem(parent) { setFlag(ItemHasContents); }
    static constexpr int Corner = 64, Edge = 40;           // esquinas de la imagen, y grosor de los lados (más allá no hay sombra)
    // Trozos: dónde se dibuja y de qué parte de la imagen sale. Puro, para las pruebas
    struct Piece { QRectF to, from; bool corner; };
    static QList<Piece> pieces(const QSizeF &size, const QSizeF &image);
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override { QQuickItem::geometryChange(n, o); if (n.size() != o.size()) update(); }
};
