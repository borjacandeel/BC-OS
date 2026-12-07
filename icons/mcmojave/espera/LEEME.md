# Cursor de espera de BC

Cursor animado propio (SPEC de iconos §7.9): un anillo azul noche con una cola de cometa azul BC que gira en sentido
horario. No es un disco de colores. Lo escribe `node icons/scripts/authoring/cursor-espera.mjs`.

| Carpeta | Sustituye en McMojave | Fotogramas | Punto caliente (32×32) |
|---|---|---|---|
| `espera/espera-01.svg` … `espera-24.svg` | `wait` (y el enlace `watch`) | 24 | **(16, 16)**, centro del anillo |
| `../progreso/progreso-01.svg` … `progreso-24.svg` | `progress` (y el enlace `left_ptr_watch`) | 24 | **(4, 4)**, igual que `left_ptr` de McMojave |

- Lienzo 32×32 = tamaño nominal Xcursor **24** (como McMojave). Para los demás tamaños se rasteriza el mismo SVG y se
  escala el punto caliente: nominal 30 → 40 px (espera 20,20; progreso 5,5), 36 → 48 px (24,24; 6,6), 48 → 64 px (32,32; 8,8).
- Tiempo por fotograma: **40 ms** (24 × 15° = una vuelta en 0,96 s). Mínimo razonable 33 ms; con 50 ms va más tranquilo.
- La flecha de `progreso` es la de McMojave redibujada en vector en la misma posición, así que no salta al pasar de
  `left_ptr` a `progress`. El anillo pequeño (escala 0,55) está centrado en (23, 23).
- Se ve sobre blanco (contorno `#04111F`) y sobre negro (pista `#E4E9F2`); el centro del anillo es transparente.

Ejemplo de `xcursorgen` (PNG previos con `rsvg-convert -w N -h N`):

```
# espera.cfg — tamaño_nominal x_caliente y_caliente archivo ms
24 16 16 png/32/espera-01.png 40
30 20 20 png/40/espera-01.png 40
36 24 24 png/48/espera-01.png 40
48 32 32 png/64/espera-01.png 40
...  (una línea por tamaño y fotograma, de 01 a 24)
```

Para `progress` igual con el punto caliente 4,4 / 5,5 / 6,6 / 8,8.
