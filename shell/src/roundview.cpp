#include "roundview.h"
#include <QQuickWindow>
#include <QSGImageNode>
#include <QSGOpacityNode>
#include <QSGRendererInterface>
#include <QSGTextureProvider>
#include <QTransform>
#include <QtMath>

QList<RoundView::Piece> RoundView::pieces(const QSizeF &size, qreal radius, qreal dpr, bool left) {
    QList<Piece> out;
    const qreal w = size.width(), h = size.height(), r = qBound(0.0, radius, qMin(w, h) / 2);
    if (w <= 0 || h <= 0) return out;
    const int n = qCeil(r * dpr);                              // filas de píxeles reales con curva
    if (n < 1) { out << Piece{QRectF(0, 0, w, h), 1}; return out; }
    const qreal px = 1 / dpr, top = h - n * px, R = r * dpr;
    out << Piece{QRectF(0, 0, w, top), 1};
    for (int y = 0; y < n; ++y) {
        // Cuánto cubre el círculo cada píxel de la fila, contando desde el borde de la ventana hacia dentro
        const auto cover = [&](int x) {
            int in = 0;
            for (int a = 0; a < 8; ++a) for (int b = 0; b < 8; ++b) {
                const qreal cx = R - (x + (a + 0.5) / 8), cy = y + (b + 0.5) / 8 - (n - R);
                if (cx <= 0 || cy <= 0 || cx * cx + cy * cy <= R * R) ++in;
            }
            return in / 64.0;
        };
        int x = 0;
        QList<QPair<int, qreal>> edge;
        for (; x < n; ++x) { const qreal c = cover(x); if (c >= 1) break; if (c > 0) edge << qMakePair(x, c); }
        const qreal yy = top + y * px;
        for (const auto &e : std::as_const(edge)) {
            out << Piece{QRectF(w - (e.first + 1) * px, yy, px, px), e.second};
            if (left) out << Piece{QRectF(e.first * px, yy, px, px), e.second};
        }
        const qreal from = left ? x * px : 0;
        out << Piece{QRectF(from, yy, w - x * px - from, px), 1};
    }
    return out;
}

// La textura es de la imagen, no nuestra: cuando la imagen cambia o se va, Qt la borra en ese mismo fotograma y estos trozos
// seguían pintándola (Fotos se cerraba al pasar de una sección a otra). Se rehacen con el aviso, antes de que desaparezca
// (y es también el aviso de que ya se ha cargado: preguntarlo en cada fotograma no dejaba descansar la gráfica con una foto rota).
namespace { class Root : public QObject, public QSGTransformNode { public: QPointer<QSGTextureProvider> from; }; }

QSGNode *RoundView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    QSGTextureProvider *tp = m_image && m_image->isTextureProvider() ? m_image->textureProvider() : nullptr;
    auto *root = static_cast<Root *>(old);
    if (root && root->from != tp) { delete root; root = nullptr; }
    if (!tp) return nullptr;
    if (!root) {
        root = new Root; root->from = tp;
        connect(tp, &QSGTextureProvider::textureChanged, root, [this, root] { fill(root); }, Qt::DirectConnection);
        connect(tp, &QObject::destroyed, root, [root] { while (QSGNode *n = root->firstChild()) { root->removeChildNode(n); delete n; } }, Qt::DirectConnection);
    }
    fill(root);
    return root;
}
void RoundView::fill(QSGNode *node) {
    auto *root = static_cast<Root *>(node);
    while (QSGNode *n = root->firstChild()) { root->removeChildNode(n); delete n; }       // son pocos nodos y solo cambian al mover o ampliar
    QSGTexture *tex = root->from ? root->from->texture() : nullptr;
    if (!tex || !window() || m_place.isEmpty() || width() <= 0 || height() <= 0) return;
    const QSizeF ts = tex->textureSize();
    // De la imagen (en su sitio, sin girar) a este elemento, y al revés; los giros son de 90 en 90 y un rectángulo sigue siéndolo
    QMatrix4x4 m;
    m.translate(float(m_place.center().x()), float(m_place.center().y())); m.rotate(float(m_turn), 0, 0, 1);
    m.translate(float(-m_place.center().x()), float(-m_place.center().y()));
    const QTransform back = m.toTransform().inverted();
    root->setMatrix(m);
    const auto add = [&](QSGNode *to, const QRectF &piece) {
        const QRectF r = back.mapRect(piece) & m_place;
        if (r.width() <= 0.001 || r.height() <= 0.001) return;
        QSGImageNode *n = window()->createImageNode();
        n->setOwnsTexture(false); n->setTexture(tex);
        n->setFiltering(QSGTexture::Linear); n->setMipmapFiltering(tex->hasMipmaps() ? QSGTexture::Linear : QSGTexture::None);
        n->setRect(r);
        n->setSourceRect(QRectF((r.x() - m_place.x()) / m_place.width() * ts.width(), (r.y() - m_place.y()) / m_place.height() * ts.height(),
                                r.width() / m_place.width() * ts.width(), r.height() / m_place.height() * ts.height()));
        n->setFlag(QSGNode::OwnedByParent); to->appendChildNode(n);
    };
    const QList<Piece> list = pieces(size(), m_radius, window()->effectiveDevicePixelRatio(), m_left);
    // Sin gráfica, Qt no vuelve a pintar un nodo opaco cuando cambia lo de debajo, y lo de debajo sí se pinta en los puntos
    // que el nodo no llena del todo: las filas de medio punto (escala 200 %) desaparecían al repintarse la ventana.
    // Con una opacidad que no se nota deja de contar como opaco y se pinta siempre.
    const qreal full = window()->rendererInterface()->graphicsApi() == QSGRendererInterface::Software ? 0.9985 : 1;
    for (const Piece &p : list) {
        const qreal op = p.o >= 1 ? full : p.o;
        if (op >= 1) { add(root, p.r); continue; }
        auto *o = new QSGOpacityNode; o->setOpacity(op); o->setFlag(QSGNode::OwnedByParent);
        add(o, p.r); root->appendChildNode(o);
    }
}
