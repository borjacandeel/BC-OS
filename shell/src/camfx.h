#pragma once
#include <QImage>
#include <QString>
#include <QStringList>
#include <functional>

// Efectos de Cámara sobre cada fotograma (RGB32), rápidos y repartidos entre los núcleos.
// De color: una tabla de 64×64×64 hecha una vez (los filtros de Fotos, sepia, térmica, rayos X, pop) y un tramado que evita
// las franjas. De forma: un mapa de dónde sale cada punto, también hecho una vez por tamaño, con interpolación.
namespace CamFx {
    QStringList all();                                   // "" es sin efecto
    bool bends(const QString &id);                       // cambia la forma (no solo el color)
    QImage apply(const QImage &src, const QString &id);
    QImage mix(const QImage &a, const QImage &b, int t); // fundido, t de 0 a 256
    void rows(int height, const std::function<void(int from, int to)> &work);   // reparte filas entre los núcleos
}
