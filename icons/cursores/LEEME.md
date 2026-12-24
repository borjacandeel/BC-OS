# BC-cursors

Punteros propios de BC OS, dibujados desde cero: negros, con contorno blanco y todas las esquinas redondeadas.
Reglas y medidas en `icons/SPEC.md` §7.13.

- `<nombre>.svg`: un puntero por archivo. Lienzo de 32×32, que equivale al tamaño nominal Xcursor **24** (imagen = nominal × 4/3).
- `progreso/progreso-01.svg` … `progreso-24.svg`: la flecha con el anillo de espera (15° por fotograma, **40 ms** cada uno).
  El puntero `wait` sigue siendo el de `icons/mcmojave/espera`.
- `puntos.json`: punto caliente `[x, y]` de cada puntero en el lienzo de 32. Para otro tamaño, multiplicar por `px / 32`.

No se editan a mano. Se cambian en `icons/scripts/authoring/cursores.mjs` (dibujo) y `icons/scripts/lib/spec.mjs` (medidas), y después:

```
cd icons
node scripts/authoring/cursores.mjs
npm run lint
```

## Recolorear

`#000000` es siempre el relleno y `#FFFFFF` siempre el contorno (en las manos, al revés), sin opacidad. Basta con sustituir
esos dos colores en los SVG. La sombra (`#04111F`), el halo de las manos, los glifos de las insignias (`#F5F5F7`) y los
colores de las insignias no cambian.

## Nombres propios de BC

| Archivo | Uso |
|---|---|
| `desaparecer` | lo que se arrastra se quita al soltarlo |
| `captura`, `camara` | captura de una zona y de una ventana |
| `w-only`, `e-only`, `n-only`, `s-only` | redimensionar cuando solo queda sitio hacia ese lado |

Los demás siguen los nombres habituales de Xcursor. Los enlaces (`left_ptr`, `hand2`, `ew-resize`…) se crean al empaquetar.
