#pragma once
#include <QQuickImageProvider>

// image://caratula/<radio>@<ancho>/<ruta>: portada de una canción, ya con las esquinas redondas (f<radio>@<ancho>x<alto>:
// fondo desenfocado para «Reproduciendo»). Sale del propio archivo o de la imagen que acompaña al disco (cover.jpg, folder.jpg…). Si no hay, una imagen de 1×1: la app pone la suya.
class CoverProvider : public QQuickImageProvider {
public:
    CoverProvider() : QQuickImageProvider(QQuickImageProvider::Image, QQuickImageProvider::ForceAsynchronousImageLoading) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
};
