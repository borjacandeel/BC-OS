# Iconos dinámicos del Dock (Calendario y Reloj)

Bases vectoriales propias de BC (SPEC de iconos §7.8), generadas con `node icons/scripts/authoring/dock-dynamic.mjs`.
Todas las medidas van en **unidades del viewBox 1024**. Para un icono dibujado a `S` píxeles, multiplica por `k = S / 1024`
(con el Dock a 70 px lógicos, `k ≈ 0,068`; recuerda el `devicePixelRatio` si rasterizas a mano).

Loseta común: squircle de 64 a 960 (896 de lado), centro (512, 512). Ángulos de reloj: 0° = las 12, sentido horario;
un punto a distancia `L` y ángulo `a` es `(cx + L·sin a, cy − L·cos a)`.

## Calendario — `bc-calendar-base.svg`

Loseta oscura sin texto. `bc-calendar.svg` sigue siendo el icono fijo de reserva.

| Texto | Centro (x, y) | Altura de mayúsculas | Línea base | Fuente (Inter) | `font.pixelSize` | Color |
|---|---|---|---|---|---|---|
| Día de la semana | (512, 272) | 128 (de y 208 a 336) | y 336 | SemiBold (600) | 176 | `#FF5F57` |
| Número del día | (512, 615) | 370 (de y 430 a 800) | y 800 | Light (300) | 508, `letterSpacing` −10 | `#F5F5F7` |

- Día de la semana: abreviatura de tres letras con mayúscula inicial y sin punto (`Lun`, `Mar`, `Mié`, `Jue`, `Vie`, `Sáb`, `Dom`). Ancho útil máximo 560.
- Número: sin cero a la izquierda (1–31), cifras tabulares (`font.features: { "tnum": 1 }`). Con dos cifras ocupa unos 560 de ancho.
- Centrado horizontal en x = 512. En QML, colocar por línea base: `y = base·k − baselineOffset` (Inter: altura de mayúsculas = 0,727 em).
- Opcional: una sombra muy suave del número (`#000000` al 25 %, +6 en Y) le da el mismo relieve que el resto del Dock.

## Reloj — `bc-clock-base.svg` (esfera sin manecillas) y `bc-clock.svg` (10:10:35, icono fijo)

Esfera: centro **(512, 512)**, radio **340**, degradado vertical `#FFFFFF` (y 172) → `#E4E9F2` (y 852). Marcas de 292 a 236–266 del centro (la de las 12 en `#2F7BFF`).

Manecillas (salen del centro; extremos redondeados):

| Pieza | Longitud desde el centro | Cola (hacia atrás) | Grosor | Color |
|---|---|---|---|---|
| Horaria | 178 | 0 | 32 | `#0B1220` |
| Minutero | 262 | 0 | 22 | `#0B1220` |
| Segundero | 284 | 64 | 9 | `#2F7BFF` |
| Buje (círculo) | r 24 | — | — | `#0B1220` |
| Tapa central (círculo) | r 13 | — | — | `#2F7BFF` |
| Punto de la tapa (círculo) | r 5 | — | — | `#F5F5F7` |

- Ángulos: horaria `(h mod 12)·30 + m·0,5`, minutero `m·6 + s·0,1`, segundero `s·6`.
- Orden de dibujo: sombras → horaria → minutero → buje → segundero → tapa → punto.
- Sombra de horaria y minutero: la misma línea desplazada **+8 en Y**, `#000000` al 14 %.
- El segundero puede omitirse en tamaños pequeños o para ahorrar repintados (con el Dock en reposo basta actualizar cada minuto).
