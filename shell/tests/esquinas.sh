#!/bin/sh
# esquinas.sh <bc-esquinas.c> — el recorte de las esquinas se pone antes de cargar el módulo de los menús: ese módulo crea
# clases de ventana al cargarse, y las que ya existen se quedan sin recorte (Mousepad salía con las de abajo en ángulo recto)
awk '/G_MODULE_EXPORT void gtk_module_init/ { d = 1 } d && /esquinas_redondas\(\);/ { a = NR } d && /menus_en_la_barra\(/ { b = NR } END { exit !(a && b && a < b) }' "$1" ||
  { echo "Las esquinas tienen que ir antes que los menús"; exit 1; }
