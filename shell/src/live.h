#pragma once
#include <QFile>

// ¿Es la sesión de prueba de la ISO? Por cómo arrancó: la carpeta /run/archiso se queda en el arranque y no llega hasta aquí
inline bool sesionLive() {
    static const bool si = [] { QFile f(QStringLiteral("/proc/cmdline")); return f.open(QIODevice::ReadOnly) && f.readAll().contains("archisolabel="); }();
    return si;
}
