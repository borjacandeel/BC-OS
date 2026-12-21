#!/usr/bin/env node
// Autoría de los iconos del Dock «MacOS-Like» propios de BC (SPEC §7.8): bases dinámicas de
// Calendario y Reloj, Reloj a las 10:10, Instantáneas (bc-restore) y Asistente (bc-assistant). Escribe SVG limpios en
// shell/assets/apps/. Coordenadas del glifo escritas a mano; la loseta y su volumen salen de lib/dock.mjs.
//   node scripts/authoring/dock-dynamic.mjs
import fs from 'node:fs';
import path from 'node:path';
import { f } from '../lib/geom.mjs';
import { tile as dockTile, DARK, lg, st } from '../lib/dock.mjs';
import { orb } from '../lib/orb.mjs';
import { ROOT } from '../lib/spec.mjs';

const OUT = path.resolve(ROOT, '..', 'shell', 'assets', 'apps');

// Loseta oscura neutra con el volumen común (SPEC §7.8 y §7.10). bc-restore es una utilidad: brillo metálico.
const tile = (glyph = '', defs = '', metal = false) => dockTile({ bg: DARK, glyph, defs, metal });

// ---------- utilidades ----------
const rad = (d) => (d * Math.PI) / 180;
/** Punto a distancia L del centro en el ángulo «de reloj» a (0 = 12 en punto, sentido horario). */
const P = (cx, cy, L, a) => [cx + L * Math.sin(rad(a)), cy - L * Math.cos(rad(a))];
const line = (cx, cy, a, l0, l1, attrs) => {
  const [x1, y1] = P(cx, cy, l0, a), [x2, y2] = P(cx, cy, l1, a);
  return `<path d="M${f(x1)} ${f(y1)}L${f(x2)} ${f(y2)}" ${attrs}/>`;
};
const circle = (cx, cy, r, attrs) => `<circle cx="${f(cx)}" cy="${f(cy)}" r="${f(r)}" ${attrs}/>`;
const rstroke = (c, w, op) => `fill="none" stroke="${c}"${op ? ` stroke-opacity="${op}"` : ''} stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"`;

function rpoly(pts, d) {
  const n = pts.length;
  const u = (p, q) => { const dx = q[0] - p[0], dy = q[1] - p[1], l = Math.hypot(dx, dy); return [dx / l, dy / l]; };
  let s = '';
  for (let i = 0; i < n; i++) {
    const p = pts[i], a = pts[(i + n - 1) % n], b = pts[(i + 1) % n];
    const ua = u(p, a), ub = u(p, b);
    s += (i ? 'L' : 'M') + f(p[0] + ua[0] * d) + ' ' + f(p[1] + ua[1] * d) + 'Q' + f(p[0]) + ' ' + f(p[1]) + ' ' + f(p[0] + ub[0] * d) + ' ' + f(p[1] + ub[1] * d);
  }
  return s + 'Z';
}

// ---------- 1. Calendario (base sin texto) ----------
// El escritorio rotula encima el día de la semana y el número (ver LEEME-dinamicos.md).
const calendarBase = tile();

// ---------- 2. Reloj ----------
// Esfera clara (papel BC) sin números, 12 marcas sobrias; la de las 12 en azul BC.
export const CLOCK = {
  c: [512, 512], r: 340,
  hour: { len: 178, tail: 0, w: 32, color: '#0B1220' },
  minute: { len: 262, tail: 0, w: 22, color: '#0B1220' },
  second: { len: 284, tail: 64, w: 9, color: '#2F7BFF' },
  hub: { r: 24, color: '#0B1220' },
  cap: { r: 13, color: '#2F7BFF', dot: 5, dotColor: '#F5F5F7' },
};
const [CX, CY] = CLOCK.c;
const faceDefs = lg('fc', 512, 172, 512, 852, st(0, '#FFFFFF'), st(1, '#E4E9F2'));
const marks = Array.from({ length: 12 }, (_, i) => {
  const a = i * 30;
  if (i === 0) return line(CX, CY, a, 292, 236, rstroke('#2F7BFF', 26));
  if (i % 3 === 0) return line(CX, CY, a, 292, 244, rstroke('#0B1220', 24));
  return line(CX, CY, a, 292, 266, rstroke('#0B1220', 14, '.45'));
}).join('');
const face =
  circle(CX, CY + 22, CLOCK.r + 6, 'fill="#000000" fill-opacity=".16"') +
  circle(CX, CY + 12, CLOCK.r, 'fill="#000000" fill-opacity=".34"') +
  circle(CX, CY, CLOCK.r, 'fill="url(#fc)"') +
  circle(CX, CY, CLOCK.r - 2, 'fill="none" stroke="#0B1220" stroke-opacity=".10" stroke-width="4"') +
  marks;

function hands(h, m, s) {
  const ha = (h % 12) * 30 + m * 0.5, ma = m * 6, sa = s * 6;
  const H = CLOCK.hour, M = CLOCK.minute, S = CLOCK.second;
  return (
    // sombra suave de las manecillas (+8 en Y)
    line(CX, CY + 8, ha, 0, H.len, rstroke('#000000', H.w, '.14')) +
    line(CX, CY + 8, ma, 0, M.len, rstroke('#000000', M.w, '.14')) +
    line(CX, CY, ha, 0, H.len, rstroke(H.color, H.w)) +
    line(CX, CY, ma, 0, M.len, rstroke(M.color, M.w)) +
    circle(CX, CY, CLOCK.hub.r, `fill="${CLOCK.hub.color}"`) +
    line(CX, CY, sa, -S.tail, S.len, rstroke(S.color, S.w)) +
    circle(CX, CY, CLOCK.cap.r, `fill="${CLOCK.cap.color}"`) +
    circle(CX, CY, CLOCK.cap.dot, `fill="${CLOCK.cap.dotColor}"`)
  );
}
const clockBase = tile(face, faceDefs);
const clock = tile(face + hands(10, 10, 35), faceDefs);

// ---------- 4. Instantáneas (bc-restore) ----------
// Tres capas isométricas (instantáneas): dos de vidrio y la actual en violeta; encima, una
// insignia blanca con flecha de «volver atrás» y manecillas (historial).
const plate = (cx, cy, a, b) => rpoly([[cx, cy - b], [cx + a, cy], [cx, cy + b], [cx - a, cy]], 46);
const PX = 458, PA = 272, PB = 157, TH = 28;
const layers = [
  // [centro Y, estilo de la cara, estilo del canto]
  [668, 'fill="#FFFFFF" fill-opacity=".12" stroke="#FFFFFF" stroke-opacity=".4" stroke-width="4"', null],
  [580, 'fill="#FFFFFF" fill-opacity=".2" stroke="#FFFFFF" stroke-opacity=".5" stroke-width="4"', null],
  [488, 'fill="url(#vt)"', 'fill="#4F5BDB"'],
];
const restoreGlyph =
  layers.map(([cy, face, edge]) =>
    (edge ? `<path d="${plate(PX, cy + 30, PA, PB)}" fill="#000000" fill-opacity=".3"/>` +
            `<path d="${plate(PX, cy + TH, PA, PB)}" ${edge}/>` : '') +
    `<path d="${plate(PX, cy, PA, PB)}" ${face}/>`).join('') +
  // brillo de la arista superior de la capa actual
  `<path d="${plate(PX, 488, PA, PB)}" fill="none" stroke="#FFFFFF" stroke-opacity=".35" stroke-width="4"/>`;

// Insignia: disco blanco con flecha antihoraria (de las 4 a las 8, pasando por arriba) y manecillas.
const BX = 704, BY = 316, BR = 146;
const AR = 84; // radio de la flecha
const a0 = 128, a1 = -112; // ángulos de reloj: inicio (4 h) y punta (8 h), recorrido antihorario
const [sx, sy] = P(BX, BY, AR, a0), [ex, ey] = P(BX, BY, AR, a1);
const arc = `M${f(sx)} ${f(sy)}A${AR} ${AR} 0 1 0 ${f(ex)} ${f(ey)}`;
// punta: dirección de avance antihorario en a1 = tangente (-cos, -sin) en coordenadas de pantalla
const tdx = -Math.cos(rad(a1)), tdy = -Math.sin(rad(a1));
const head = (rot) => { const c = Math.cos(rad(rot)), s = Math.sin(rad(rot)); return [-(tdx * c - tdy * s), -(tdx * s + tdy * c)]; };
const [h1x, h1y] = head(40), [h2x, h2y] = head(-40), HL = 54;
const arrowHead = `M${f(ex + h1x * HL)} ${f(ey + h1y * HL)}L${f(ex)} ${f(ey)}L${f(ex + h2x * HL)} ${f(ey + h2y * HL)}`;
const badge =
  circle(BX, BY + 16, BR, 'fill="#000000" fill-opacity=".3"') +
  circle(BX, BY, BR, 'fill="url(#gl)"') +
  `<path d="${arc}" ${rstroke('#6B4FE0', 26)}/>` +
  `<path d="${arrowHead}" ${rstroke('#6B4FE0', 26)}/>` +
  `<path d="M${BX} ${BY - 46}L${BX} ${BY}L${BX + 34} ${BY + 22}" ${rstroke('#0B1220', 22)}/>`;
const restoreDefs =
  lg('vt', 512, 331, 512, 645, st(0, '#B49CFF'), st(1, '#6B4FE0')) +
  lg('gl', 512, BY - BR, 512, BY + BR, st(0, '#FFFFFF'), st(1, '#E4E9F2'));
const restore = tile(restoreGlyph + badge, restoreDefs, true);

// ---------- 5. Asistente (bc-assistant) ----------
// Núcleo esférico frío, órbita abierta y destello blanco en la abertura (SPEC §7.11).
const O = orb(490, 534, 296);
const assistantGlyph =
  `<circle cx="490" cy="534" r="${f(296 * 1.12)}" fill="url(#oa)"/>` +
  `<path d="${O.path(12)}" fill="#000000" fill-opacity=".3"/><path d="${O.path()}" fill="url(#od)"/>` +
  O.disc('fill="#000000" fill-opacity=".16"', 22, 1.02) + O.disc('fill="#000000" fill-opacity=".3"', 12) +
  O.disc('fill="url(#ob)"') + O.disc('fill="url(#oc)"') + O.disc('fill="url(#ot)"') +
  `<path d="${O.star(12)}" fill="#000000" fill-opacity=".3"/><path d="${O.star()}" fill="url(#os)"/>`;
const assistant = tile(assistantGlyph, O.defs);

// ---------- escritura ----------
const files = {
  'bc-calendar-base.svg': calendarBase,
  'bc-clock-base.svg': clockBase,
  'bc-clock.svg': clock,
  'bc-restore.svg': restore,
  'bc-assistant.svg': assistant,
};
for (const [n, s] of Object.entries(files)) {
  fs.writeFileSync(path.join(OUT, n), s);
  console.log('escrito', path.relative(path.resolve(ROOT, '..'), path.join(OUT, n)));
}
