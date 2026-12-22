// bc-x11-area ALTO — sesión bspwm: anuncia el hueco que ocupa la barra flotante (_NET_WORKAREA) para que GTK no coloque
// los iconos del escritorio debajo. bspwm no lo publica y xprop no sabe añadir átomos a _NET_SUPPORTED.
// libX11 se abre en marcha: así no hace falta para compilar BC Shell.
#include <cstdio>
#include <cstdlib>
#include <dlfcn.h>
#include <vector>
using D = void;
using Atom = unsigned long;
int main(int argc, char **argv) {
    const int top = argc > 1 ? std::atoi(argv[1]) : 0;
    if (top < 0 || top > 1000) { std::fprintf(stderr, "Uso: bc-x11-area ALTO\n"); return 2; }
    void *l = dlopen("libX11.so.6", RTLD_NOW);
    if (!l) { std::fprintf(stderr, "%s\n", dlerror()); return 1; }
    auto open = reinterpret_cast<D *(*)(const char *)>(dlsym(l, "XOpenDisplay"));
    auto close = reinterpret_cast<int (*)(D *)>(dlsym(l, "XCloseDisplay"));
    auto root = reinterpret_cast<unsigned long (*)(D *)>(dlsym(l, "XDefaultRootWindow"));
    auto screen = reinterpret_cast<int (*)(D *)>(dlsym(l, "XDefaultScreen"));
    auto width = reinterpret_cast<int (*)(D *, int)>(dlsym(l, "XDisplayWidth"));
    auto height = reinterpret_cast<int (*)(D *, int)>(dlsym(l, "XDisplayHeight"));
    auto intern = reinterpret_cast<Atom (*)(D *, const char *, int)>(dlsym(l, "XInternAtom"));
    auto change = reinterpret_cast<int (*)(D *, unsigned long, Atom, Atom, int, int, const unsigned char *, int)>(dlsym(l, "XChangeProperty"));
    if (!open || !close || !root || !screen || !width || !height || !intern || !change) return 1;
    D *d = open(nullptr);
    if (!d) { std::fprintf(stderr, "Sin pantalla X11\n"); return 1; }
    const int s = screen(d);
    const Atom area = intern(d, "_NET_WORKAREA", 0), sup = intern(d, "_NET_SUPPORTED", 0);
    std::vector<long> v;
    for (int i = 0; i < 10; ++i) for (long x : {0L, long(top), long(width(d, s)), long(height(d, s) - top)}) v.push_back(x);   // una por escritorio
    constexpr Atom kAtom = 4, kCardinal = 6;   // XA_ATOM y XA_CARDINAL
    constexpr int kReplace = 0, kAppend = 2;
    change(d, root(d), area, kCardinal, 32, kReplace, reinterpret_cast<const unsigned char *>(v.data()), int(v.size()));
    const long a = long(area);
    change(d, root(d), sup, kAtom, 32, kAppend, reinterpret_cast<const unsigned char *>(&a), 1);
    close(d);
    return 0;
}
