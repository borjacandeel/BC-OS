#pragma once
#include <QImage>
#include <QMutex>
#include <QQuickImageProvider>

// Miniaturas y dibujos de iconos guardados en disco: image://mini/<fecha>/<ruta en base64url>[/<color>|/encaja]
// (la crea QuickTools::mini; con color, el icono va tintado; «encaja», reducida al tamaño pedido)
//  · Fotos: la miniatura estándar de freedesktop (~/.cache/thumbnails, la comparten Nautilus, Thunar…). Una foto de
//    12 Mpx tarda decenas de ms en leerse; su miniatura, menos de uno.
//  · SVG del tema de iconos: ya dibujados al tamaño pedido (~/.cache/bc/iconos).
// Si el archivo cambia, cambia su fecha y se rehace sola.
class MiniProvider : public QQuickImageProvider {
public:
    explicit MiniProvider(const QString &cacheRoot = QString());
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
    static QImage thumbnail(const QString &path, const QSize &want, const QString &cacheRoot);
    static QImage icon(const QString &path, const QSize &want, const QString &cacheRoot, const QString &look = {});
    static bool foreign(const QString &path);                    // icono de app que no es del tema: se le da la silueta de BC
    static void prune(const QString &cacheRoot);                 // borra los dibujos de iconos sin usar en 60 días
private:
    QString m_root;
};
