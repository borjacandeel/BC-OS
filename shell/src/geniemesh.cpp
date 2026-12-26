#include "geniemesh.h"
#include "genieshape.h"
#include <QQuickWindow>
#include <QSGGeometryNode>
#include <QSGTexture>
#include <QSGTextureMaterial>
#include <QPainter>
#include <QUrl>
#include <QtMath>
#include <cmath>
#include <memory>

static inline qreal clamp01(qreal x) { return x < 0 ? 0 : (x > 1 ? 1 : x); }
static constexpr int kRows = 144;  // tiras: curva suave sin escalones, coste despreciable en la GPU
static constexpr int kPad = 2;     // marco transparente de la textura (px)

GenieMesh::GenieMesh(QQuickItem *parent) : QQuickItem(parent) { setFlag(ItemHasContents, true); }

void GenieMesh::setSource(const QString &s) {
    if (s == m_source) return;
    m_source = s;
    if (s.isEmpty()) m_img = QImage();
    else {
        const QUrl u(s);
        const QImage in = rounded(QImage(u.isLocalFile() ? u.toLocalFile() : (s.startsWith("qrc:") ? s.mid(3) : s)), m_radius);
        m_img = QImage();
        if (!in.isNull()) {
            m_img = QImage(in.size() + QSize(2 * kPad, 2 * kPad), QImage::Format_ARGB32_Premultiplied);
            m_img.fill(Qt::transparent);
            QPainter q(&m_img);
            q.drawImage(kPad, kPad, in);
        }
    }
    m_newImage = true;
    update();
    emit changed();
}

QImage GenieMesh::rounded(const QImage &src, qreal r) {
    if (src.isNull()) return src;
    QImage img = src.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const int w = img.width(), h = img.height(), n = qMin(qCeil(r), qMin(w, h) / 2);
    for (int y = 0; y < n; ++y) {
        auto *a = reinterpret_cast<QRgb *>(img.scanLine(y)), *b = reinterpret_cast<QRgb *>(img.scanLine(h - 1 - y));
        for (int x = 0; x < n; ++x) {
            const qreal k = clamp01(r + 0.5 - std::hypot(r - x - 0.5, r - y - 0.5));   // parte del píxel dentro del arco
            if (k >= 1) continue;
            const int c = qRound(k * 256);
            for (QRgb *p : {a + x, a + w - 1 - x, b + x, b + w - 1 - x})
                *p = qRgba(qRed(*p) * c >> 8, qGreen(*p) * c >> 8, qBlue(*p) * c >> 8, qAlpha(*p) * c >> 8);
        }
    }
    return img;
}

// Cada fila lleva kCols vértices: borde exterior transparente, la ventana en 20 columnas (con menos, el texto salía en
// zigzag al inclinarse: cada tira son dos triángulos con distinta inclinación) y borde transparente a la derecha. El exterior cae
// en el marco transparente de la textura: los lados curvos salen suavizados sin multimuestreo (las tiras de solo dos
// vértices los dejaban en escalera).
QVector<float> GenieMesh::strip(const QRectF &from, const QPointF &target, qreal icon, qreal p, int rows, int side, const QSizeF &tex) {
    QVector<float> out;
    out.reserve((rows + 1) * kCols * 4);
    const GenieShape g(from, target, icon, p, side);
    const qreal bu = tex.width() > 0 ? kPad / tex.width() : 0, bv = tex.height() > 0 ? kPad / tex.height() : 0;
    const bool turned = side != GenieShape::Down;
    const qreal bc = turned ? bv : bu, ba = turned ? bu : bv;   // marco a lo ancho y a lo largo del embudo
    for (int i = 0; i <= rows; ++i) {
        const qreal v = qreal(i) / rows, y = g.top + (g.bottom - g.top) * v;
        qreal l, r;
        g.sides(y, l, r);
        const qreal e = qMin<qreal>(0.75, (r - l) / 4), a = ba + v * (1 - 2 * ba);
        for (int k = 0; k < kCols; ++k) {
            const qreal c = qreal(k - 1) / (kCols - 3);      // 0..1 entre los dos bordes de la ventana
            const bool first = k == 0, last = k == kCols - 1;
            const qreal x = first ? l - e : last ? r + e : l + e + (r - l - 2 * e) * c;
            const qreal u = first ? bc * 0.5 : last ? 1 - bc * 0.5 : bc * 1.25 + (1 - bc * 2.5) * c;
            const QPointF q = GenieShape::fromDown(x, y, side);
            // (u, v) de la textura: con el Dock a la izquierda, lo que va delante es el borde izquierdo de la ventana
            const qreal tu = !turned ? u : side == GenieShape::Left ? 1 - a : a, tv = turned ? u : a;
            out << float(q.x()) << float(q.y()) << float(tu) << float(tv);
        }
    }
    return out;
}

// La imagen de la ventana se va con el nodo: el material de Qt no la suelta y cada ventana minimizada dejaba la suya en la gráfica
namespace { struct MeshNode : QSGGeometryNode { std::unique_ptr<QSGTexture> tex; }; }

QSGNode *GenieMesh::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *node = static_cast<MeshNode *>(old);
    if (m_img.isNull() || m_from.width() < 2 || m_from.height() < 2 || !window()) {
        delete node;
        return nullptr;
    }
    if (!node) {
        node = new MeshNode;
        auto *g = new QSGGeometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), kCols * (kRows + 1), 6 * (kCols - 1) * kRows);
        g->setDrawingMode(QSGGeometry::DrawTriangles);
        quint16 *ix = g->indexDataAsUShort();
        for (int r = 0; r < kRows; ++r)
            for (int c = 0; c < kCols - 1; ++c) {
                const quint16 a = quint16(r * kCols + c), b = quint16(a + kCols);
                *ix++ = a; *ix++ = quint16(a + 1); *ix++ = b;
                *ix++ = b; *ix++ = quint16(a + 1); *ix++ = quint16(b + 1);
            }
        node->setGeometry(g);
        node->setFlag(QSGNode::OwnsGeometry);
        auto *m = new QSGTextureMaterial;
        m->setFlag(QSGMaterial::Blending);
        m->setFiltering(QSGTexture::Linear);
        m->setMipmapFiltering(QSGTexture::Linear);   // al comprimirse en el embudo, sin punteado
        node->setMaterial(m);
        node->setFlag(QSGNode::OwnsMaterial);
        m_newImage = true;
    }
    auto *mat = static_cast<QSGTextureMaterial *>(node->material());
    if (m_newImage) {
        std::unique_ptr<QSGTexture> t(window()->createTextureFromImage(m_img, QQuickWindow::CreateTextureOptions(QQuickWindow::TextureHasAlphaChannel) | QQuickWindow::TextureHasMipmaps));
        mat->setTexture(t.get()); node->tex = std::move(t);
        m_newImage = false;
        node->markDirty(QSGNode::DirtyMaterial);
    }
    const QVector<float> s = strip(m_from, m_target, m_icon, m_p, kRows, m_side, m_img.size());
    auto *v = node->geometry()->vertexDataAsTexturedPoint2D();
    for (int i = 0; i < kCols * (kRows + 1); ++i) v[i].set(s[i * 4], s[i * 4 + 1], s[i * 4 + 2], s[i * 4 + 3]);
    node->markDirty(QSGNode::DirtyGeometry);
    return node;
}
