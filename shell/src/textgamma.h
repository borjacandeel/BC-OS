#pragma once
#include <QGuiApplication>
#include <dlfcn.h>

// Texto igual a cualquier opacidad con el dibujado por software: Qt mezcla el texto opaco con gamma 1,7 y el que se está
// fundiendo sin ella, así que cada fundido acababa con un golpe (las letras cambiaban de grosor de un fotograma a otro).
// Se deja sin gamma en los dos casos, que es como sale con tarjeta gráfica.
// Se buscan los símbolos al arrancar: si una versión de Qt no los tiene, no pasa nada (no se enlaza nada privado).
inline void plainText() {
    using Profile = const void *(*)(void *);
    using Gamma = void (*)(void *, float, int);
    auto *self = static_cast<void **>(dlsym(RTLD_DEFAULT, "_ZN22QGuiApplicationPrivate4selfE"));
    auto set = reinterpret_cast<Gamma>(dlsym(RTLD_DEFAULT, "_ZN12QColorTrcLut12setFromGammaEfNS_9DirectionE"));
    if (!self || !*self || !set) return;
    for (const char *n : {"_ZN22QGuiApplicationPrivate21colorProfileForA8TextEv", "_ZN22QGuiApplicationPrivate22colorProfileForA32TextEv"})
        if (auto get = reinterpret_cast<Profile>(dlsym(RTLD_DEFAULT, n)))
            if (void *lut = const_cast<void *>(get(*self))) set(lut, 1.f, 3);
}
