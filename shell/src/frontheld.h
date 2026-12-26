#pragma once
#include <QCoreApplication>
#include <QFile>
// Con un menú de la barra, Spotlight o un panel abierto, el teclado lo tiene el panel y Qt da por inactiva la ventana de
// delante: se quedaba gris, con el semáforo apagado, como si se hubiera pasado a otra app. El panel apunta aquí qué proceso
// sigue delante antes de pedir el teclado, y la app lo mira al perderlo (AppWindow.awake y la Terminal).
namespace FrontHeld {
inline QString path() { const QString d = qEnvironmentVariable("XDG_RUNTIME_DIR"); return d.isEmpty() ? QString() : d + QStringLiteral("/bc-delante"); }
inline void set(qint64 pid) {
    if (path().isEmpty()) return;
    if (pid <= 0) { QFile::remove(path()); return; }
    if (QFile f(path()); f.open(QIODevice::WriteOnly | QIODevice::Truncate)) f.write(QByteArray::number(pid));
}
inline bool mine() { QFile f(path()); return !f.fileName().isEmpty() && f.open(QIODevice::ReadOnly) && f.read(20).toLongLong() == QCoreApplication::applicationPid(); }
}
