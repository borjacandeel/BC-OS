#pragma once
#include <QString>

// Pedir una app que ya está abierta trae su ventana, con lo que se pida, en vez de abrir otra igual (como en macOS).
//  · Apps de una sola ventana (Ajustes, Calendario, Contactos…): lo pedido les llega por D-Bus (org.bcos.App.<nombre>.Open).
//  · Archivos y Vista previa tienen tantas como haga falta: solo se trae la que ya enseña esa carpeta o ese archivo.
class AppLink {
public:
    static qint64 reuse(const QString &app, const QString &open);    // proceso que lo atiende, o 0: hay que abrirla
    static void show(const QString &app, const QString &what);       // lo que enseña esta ventana («» = nada)
    static qint64 showing(const QString &app, const QString &what);  // qué proceso lo enseña ya
    static QString dir();
};
