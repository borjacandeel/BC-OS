#include "shadowframe.h"
#include <QImage>
#include <QQuickWindow>
#include <QSGImageNode>
#include <QSGRendererInterface>

QList<ShadowFrame::Piece> ShadowFrame::pieces(const QSizeF &s, const QSizeF &i) {
    const qreal w = s.width(), h = s.height(), W = i.width(), H = i.height();
    if (w <= 0 || h <= 0 || W < 2 * Corner || H < 2 * Corner) return {};
    // Si no caben las esquinas enteras (algo diminuto), se encogen a la mitad, como hace BorderImage
    const qreal cx = qMin<qreal>(Corner, w / 2), cy = qMin<qreal>(Corner, h / 2), C = Corner, ex = qMin<qreal>(Edge, cx), ey = qMin<qreal>(Edge, cy);
    QList<Piece> l{{{0, 0, cx, cy}, {0, 0, C, C}, true}, {{w - cx, 0, cx, cy}, {W - C, 0, C, C}, true},
                   {{0, h - cy, cx, cy}, {0, H - C, C, C}, true}, {{w - cx, h - cy, cx, cy}, {W - C, H - C, C, C}, true}};
    if (w > 2 * cx) l << Piece{{cx, 0, w - 2 * cx, ey}, {C, 0, W - 2 * C, Edge}, false} << Piece{{cx, h - ey, w - 2 * cx, ey}, {C, H - Edge, W - 2 * C, Edge}, false};
    if (h > 2 * cy) l << Piece{{0, cy, ex, h - 2 * cy}, {0, C, Edge, H - 2 * C}, false} << Piece{{w - ex, cy, ex, h - 2 * cy}, {W - Edge, C, Edge, H - 2 * C}, false};
    return l;
}

namespace {
// De transformación, aunque no mueva nada: ver htmlview.cpp
struct Root : QSGTransformNode { std::unique_ptr<QSGTexture> tex, across, down; };
constexpr int Tile = 512;
// Por software, a escala 1: los lados ya estirados, en tiras largas que se copian tal cual (estirarlos en cada fotograma
// va píxel a píxel; copiar usa las instrucciones vectoriales). Son iguales de punta a punta: sale lo mismo.
QImage strips(const QImage &i, bool across) {
    constexpr int E = ShadowFrame::Edge, C = ShadowFrame::Corner;
    QImage out(across ? QSize(Tile, 2 * E) : QSize(2 * E, Tile), QImage::Format_ARGB32_Premultiplied);
    out.fill(Qt::transparent);
    for (int e = 0; e < 2 * E; ++e) for (int k = 0; k < Tile; ++k) {
        const int from = e < E ? e : (across ? i.height() : i.width()) - 2 * E + e;
        if (across) reinterpret_cast<QRgb *>(out.scanLine(e))[k] = reinterpret_cast<const QRgb *>(i.constScanLine(from))[C + (i.width() - 2 * C) / 2];
        else reinterpret_cast<QRgb *>(out.scanLine(k))[e] = reinterpret_cast<const QRgb *>(i.constScanLine(C + (i.height() - 2 * C) / 2))[from];
    }
    return out;
}
}

QSGNode *ShadowFrame::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    static const QImage img = QImage(QStringLiteral(":/BCShell/assets/window-shadow.png")).convertToFormat(QImage::Format_ARGB32_Premultiplied);
    static const QImage across = strips(img, true), down = strips(img, false);
    QList<Piece> list = pieces(size(), img.size());
    auto *root = static_cast<Root *>(old);
    if (list.isEmpty()) { delete root; return nullptr; }
    const bool plain = window()->rendererInterface()->graphicsApi() == QSGRendererInterface::Software && qFuzzyCompare(window()->effectiveDevicePixelRatio(), 1.0);
    if (!root) { root = new Root; root->tex.reset(window()->createTextureFromImage(img)); }
    if (plain && !root->across) { root->across.reset(window()->createTextureFromImage(across)); root->down.reset(window()->createTextureFromImage(down)); }
    QList<QSGTexture *> tex(list.size(), root->tex.get());
    if (plain) {
        const QList<Piece> whole = list; list.clear(); tex.clear();
        for (const Piece &p : whole) {
            if (p.corner) { list << p; tex << root->tex.get(); continue; }
            const bool h = p.from.height() == Edge && p.from.width() != Edge, far = h ? p.from.y() > 0 : p.from.x() > 0;
            const qreal len = h ? p.to.width() : p.to.height();
            for (qreal at = 0; at < len; at += Tile) {
                const qreal n = qMin<qreal>(Tile, len - at);
                const QRectF to = h ? QRectF(p.to.x() + at, p.to.y(), n, p.to.height()) : QRectF(p.to.x(), p.to.y() + at, p.to.width(), n);
                list << Piece{to, h ? QRectF(0, far ? 2 * Edge - to.height() : 0, n, to.height()) : QRectF(far ? 2 * Edge - to.width() : 0, 0, to.width(), n), false};
                tex << (h ? root->across : root->down).get();
            }
        }
    }
    while (root->childCount() > list.size()) { QSGNode *n = root->lastChild(); root->removeChildNode(n); delete n; }
    while (root->childCount() < list.size()) {
        QSGImageNode *n = window()->createImageNode();
        n->setOwnsTexture(false); n->setFiltering(QSGTexture::Linear); n->setFlag(QSGNode::OwnedByParent);
        n->setTexture(root->tex.get());
        root->appendChildNode(n);
    }
    QSGNode *c = root->firstChild();
    for (int i = 0; i < list.size(); ++i, c = c->nextSibling()) {
        auto *n = static_cast<QSGImageNode *>(c);
        if (n->texture() != tex.at(i)) n->setTexture(tex.at(i));
        n->setRect(list.at(i).to); n->setSourceRect(list.at(i).from);
    }
    return root;
}
