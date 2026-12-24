#pragma once
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QQuickImageProvider>

// Liquid Glass sin shaders (funciona con el renderizador por software de Qt en máquinas virtuales):
// el fondo de pantalla se desenfoca UNA vez y cada superficie de cristal pide su recorte ya redondeado.
//   image://glass/[<escala>x_]<x>_<y>_<w>_<h>_<radio>_<anchoPantalla>_<altoPantalla>_<versión>_<L|R>_<M|N>[_<material>]
// Con material (ver requestImage), la imagen ya lleva tinte, reflejo, bordes y sombra: una sola capa por fotograma.
// El fondo se toma de ~/.config/bc/wallpaper (o el de BC OS por defecto).
class GlassProvider : public QQuickImageProvider {
public:
    static constexpr int ShadowSide = 7, ShadowBottom = 14;   // margen de la sombra alrededor del cristal (igual en Glass.qml)
    GlassProvider();
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
    static QString wallpaperPath();
    // Legibilidad (vibrancia): donde lo de detrás es demasiado claro para el texto blanco —u oscuro para el negro— se
    // comprime su brillo conservando el color; el resto del cristal queda igual de transparente
    static void legible(QImage &img, bool dark, bool saturate);
    static void rimLight(QImage &img, int radius, const QColor &rim, const QColor &low, int width, bool leftOnly, int u = 1);
    static void refract(QImage &img, int radius, bool leftOnly);
    static QImage blurred(const QImage &src, int radiusPx);   // desenfoque por reducción y ampliación sucesivas
    static QImage blurSmall(const QImage &src, int radiusPx);
    static QImage blurUp(const QImage &small, const QSize &full);
    static QImage loadCover(const QString &path, int sw, int sh);
    static QString diskCachePath(const QString &key);
    // Fondo desenfocado a tamaño de pantalla: de la caché en disco o calculado (y guardado)
    static QImage blurredBackground(const QString &path, int sw, int sh, int radius);

private:
    QMutex m_lock;
    QHash<QString, QImage> m_blur;   // un fondo desenfocado por tamaño de pantalla (multimonitor)
    QString m_columnKey;          // columna de una barra lateral, con el brillo ya tratado (ver requestImage)
    QImage m_column;
};

// Imágenes con las esquinas redondeadas de verdad (alfa, sin capas ni shaders): el recorte rectangular de «clip» dejaba
// ver las esquinas de la foto. Rellena el tamaño pedido (sourceSize) recortando lo que sobra.
//   image://redonda/halo/<t|b|l|r>/<fase 0…2>/<ancho>x<alto>: franja del resplandor del borde de la pantalla (Asistente)
//   image://redonda/encaja/<radio en % del lado mayor>/<ruta>: la imagen entera dentro del sourceSize (miniaturas del Dock)
//   image://redonda/trozo/<radio>/<x>_<y>_<ancho>_<alto>/<ruta>: ese trozo de la imagen, a su tamaño (Mission Control)
//   image://redonda/<radio>/<alineación vertical 0…100>/<ruta o :/recurso>   (radio en px del sourceSize; «radio@ancho»: para ese ancho de diseño)
class RoundProvider : public QQuickImageProvider {
public:
    RoundProvider() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &requested) override;
};
