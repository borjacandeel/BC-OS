#pragma once
#include <QImage>
#include <QString>

// Relevo entre compositores sin pantalla en negro: ver shell/telon/bc-telon.c
namespace Telon {
// Pide a bc-telon que mantenga en pantalla lo que se ve en cuanto este compositor se cierre. «wallpaper»: el fondo que hay
// puesto, para que el siguiente empiece por él (con gráfica no se puede leer de la pantalla); vacío, lo copia de la pantalla
bool hold(const QString &wallpaper);
QString prepare(const QString &wallpaper);                  // la imagen, en un archivo; vacío si no hace falta o no se puede
QString tool();
QImage cover(const QString &path, int w, int h);            // el fondo a esa medida, recortado como lo pone el escritorio
bool write(const QString &path, const QString &wallpaper);  // la imagen, a la medida de cada pantalla
}
