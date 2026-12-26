#pragma once
#include <QColor>
#include <QImage>

// Iconos de apps con la misma silueta que los de BC, y versión tintada (Ajustes ▸ Aspecto).
//  · plate(): un icono ajeno (Flatpak, hicolor) con forma libre va sobre una placa redondeada, algo más pequeño; si ya
//    trae su propia placa (cuadrada o redondeada) se ajusta y se recorta a la nuestra.
//  · edge(): los documentos casi blancos llevan un filo gris fino: sin él, en las filas del tema claro no se veían.
//  · tint(): fondo casi negro y dibujo en el color elegido, con la claridad según lo que se separe del fondo original.
namespace IconShape {
QImage plate(const QImage &icon, int side);
QImage tint(const QImage &icon, const QColor &color);
QImage edge(const QImage &icon);
}
