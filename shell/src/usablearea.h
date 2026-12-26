#pragma once
#include <QJsonArray>
#include <QJsonObject>
#include <QRect>
#include <utility>

// El sitio que dejan libre la barra de menús y el Dock (sus zonas exclusivas), contado por el compositor. Ahí amplía el botón verde

// Un monitor de `hyprctl -j monitors`; `mon`: el monitor entero
inline QRect monitorArea(const QJsonObject &m, QRect *mon = nullptr) {
    const double sc = m.value("scale").toDouble(1) > 0 ? m.value("scale").toDouble(1) : 1;
    int w = qRound(m.value("width").toInt() / sc), h = qRound(m.value("height").toInt() / sc);
    if (m.value("transform").toInt() % 2) std::swap(w, h);
    const QRect all(m.value("x").toInt(), m.value("y").toInt(), w, h);
    if (mon) *mon = all;
    const QJsonArray r = m.value("reserved").toArray();      // izquierda, arriba, derecha, abajo
    return r.size() < 4 ? all : all.adjusted(r[0].toInt(), r[1].toInt(), -r[2].toInt(), -r[3].toInt());
}
inline QRect jsonRect(const QJsonValue &v) {
    const QJsonObject r = v.toObject();
    return {r.value("x").toInt(), r.value("y").toInt(), r.value("width").toInt(), r.value("height").toInt()};
}
// Sitio útil del monitor con el foco: `hyprctl -j monitors` o los escritorios de sway (que ya vienen sin barra ni Dock)
inline QRect focusedArea(const QJsonArray &a, bool hypr) {
    for (const QJsonValue &v : a) if (v.toObject().value("focused").toBool()) return hypr ? monitorArea(v.toObject()) : jsonRect(v.toObject().value("rect"));
    return {};
}
// Ventana del proceso `pid` en el árbol de sway y el sitio útil de su escritorio (el escritorio ya viene sin barra ni Dock)
inline bool findWindow(const QJsonObject &n, qint64 pid, QRect *win, QRect *area) {
    if (n.value("pid").toInteger() == pid) { *win = jsonRect(n.value("rect")); return true; }
    for (const char *k : {"nodes", "floating_nodes"})
        for (const QJsonValue &c : n.value(k).toArray())
            if (findWindow(c.toObject(), pid, win, area)) {
                if (n.value("type").toString() == "workspace" && n.value("name").toString() != "__i3_scratch") *area = jsonRect(n.value("rect"));
                return true;
            }
    return false;
}
