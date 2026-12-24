#!/usr/bin/env node
// Autoría del cursor de espera propio de BC (SPEC §7.9): anillo con cometa azul que gira.
//   espera   (wait/watch):            anillo grande centrado, punto caliente (16,16).
//   progreso (progress/left_ptr_watch): flecha (misma silueta y posición que la de McMojave) con
//                                      el anillo pequeño abajo a la derecha, punto caliente (4,4).
// Lienzo 32×32 (tamaño nominal Xcursor 24). Sin filtros ni transform: cada fotograma lleva sus
// coordenadas finales. Escribe icons/mcmojave/espera/espera-NN.svg y icons/mcmojave/progreso/progreso-NN.svg.
//   node scripts/authoring/cursor-espera.mjs
// Al importarlo no escribe nada: cursores.mjs (BC-cursors, SPEC §7.13) reutiliza el anillo.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { f } from '../lib/geom.mjs';
import { ROOT } from '../lib/spec.mjs';

export const FRAMES = 24;        // 15° por fotograma
export const STEP = 360 / FRAMES;
const rad = (d) => (d * Math.PI) / 180;
const P = (cx, cy, r, a) => [cx + r * Math.sin(rad(a)), cy - r * Math.cos(rad(a))]; // a: 0 = arriba, horario

const NIGHT = '#04111F', TRACK = '#E4E9F2', BLUE = '#2F7BFF', CYAN = '#67D3FF', HEAD = '#1F63D6';

/** Arco de a0 a a1 (horario) en radio r como path abierto. */
function arc(cx, cy, r, a0, a1) {
  const [x0, y0] = P(cx, cy, r, a0), [x1, y1] = P(cx, cy, r, a1);
  return `M${f(x0)} ${f(y0)}A${f(r)} ${f(r)} 0 ${a1 - a0 > 180 ? 1 : 0} 1 ${f(x1)} ${f(y1)}`;
}
/** Corona circular (anillo) con hueco real. */
const annulus = (cx, cy, ro, ri) =>
  `M${f(cx)} ${f(cy - ro)}A${f(ro)} ${f(ro)} 0 1 1 ${f(cx)} ${f(cy + ro)}A${f(ro)} ${f(ro)} 0 1 1 ${f(cx)} ${f(cy - ro)}Z` +
  `M${f(cx)} ${f(cy - ri)}A${f(ri)} ${f(ri)} 0 1 0 ${f(cx)} ${f(cy + ri)}A${f(ri)} ${f(ri)} 0 1 0 ${f(cx)} ${f(cy - ri)}Z`;

/**
 * Anillo con cometa. s = escala respecto al anillo grande (radio exterior del contorno 12.75, interior 5.75).
 * head = ángulo de la cabeza del cometa. La cola (210°) se construye con arcos superpuestos que
 * empiezan todos en la cabeza: la opacidad se acumula hacia la cabeza sin costuras.
 */
export function spinner(cx, cy, s, head) {
  const ro = 12.75 * s, ri = 5.75 * s;            // contorno oscuro
  const to = 12 * s, ti = 6.5 * s;                 // pista
  const rc = (to + ti) / 2, w = to - ti;          // eje y grosor del cometa
  let out =
    `<circle cx="${f(cx)}" cy="${f(cy + 1 * s)}" r="${f(ro + 0.9 * s)}" fill="none" stroke="#000000" stroke-opacity=".1" stroke-width="${f(1.6 * s)}"/>` +
    `<path d="${annulus(cx, cy, ro, ri)}" fill="${NIGHT}" fill-rule="evenodd"/>` +
    `<path d="${annulus(cx, cy, to, ti)}" fill="${TRACK}" fill-rule="evenodd"/>`;
  const tail = 210, layers = 14;
  for (let k = layers; k >= 1; k--) {
    const len = (tail * k) / layers;
    out += `<path d="${arc(cx, cy, rc, head - len, head)}" fill="none" stroke="${k > layers / 2 ? CYAN : BLUE}" stroke-opacity=".16" stroke-width="${f(w)}"/>`;
  }
  out += `<path d="${arc(cx, cy, rc, head - 30, head)}" fill="none" stroke="${HEAD}" stroke-width="${f(w)}" stroke-linecap="round"/>`;
  return out;
}

// Flecha: misma silueta y posición que la de McMojave a 32 px (punta en (6,5), punto caliente (4,4)).
const ARROW = 'M6 5L15 14L11.2 14L13.05 18.6Q13.35 19.4 12.6 19.75L12.05 20Q11.3 20.3 11 19.55L9.25 15.25L6 18.5Z';
const shiftPath = (d, dx, dy) => d.replace(/(-?\d+(?:\.\d+)?) (-?\d+(?:\.\d+)?)/g, (_, x, y) => `${f(+x + dx)} ${f(+y + dy)}`);
const ARROW_SVG =
  `<path d="${shiftPath(ARROW, 0.3, 1.1)}" fill="#000000" fill-opacity=".1" stroke="#000000" stroke-opacity=".1" stroke-width="3.6" stroke-linejoin="round"/>` +
  `<path d="${shiftPath(ARROW, 0.2, 0.7)}" fill="none" stroke="#000000" stroke-opacity=".12" stroke-width="2.6" stroke-linejoin="round"/>` +
  `<path d="${ARROW}" fill="#151515" stroke="#FDFDFD" stroke-width="2" stroke-linejoin="round"/>` +
  `<path d="${ARROW}" fill="#151515"/>`;

export const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">${body}</svg>\n`;

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const DIR_W = path.join(ROOT, 'mcmojave', 'espera');
  const DIR_P = path.join(ROOT, 'mcmojave', 'progreso');
  fs.mkdirSync(DIR_W, { recursive: true });
  fs.mkdirSync(DIR_P, { recursive: true });
  for (let i = 0; i < FRAMES; i++) {
    const n = String(i + 1).padStart(2, '0');
    const head = i * STEP;
    fs.writeFileSync(path.join(DIR_W, `espera-${n}.svg`), svg(spinner(16, 16, 1, head)));
    fs.writeFileSync(path.join(DIR_P, `progreso-${n}.svg`), svg(ARROW_SVG + spinner(23, 23, 0.55, head)));
  }
  console.log(`escritos ${FRAMES} fotogramas en mcmojave/espera y mcmojave/progreso`);
}
