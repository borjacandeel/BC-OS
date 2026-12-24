// Piezas comunes de los iconos de app que salen de un solo dibujo para el Dock (loseta de §7.8 y §7.10) y para el
// tema BC (cuerpo de §7.1). Las usan scripts/authoring/dock-install.mjs (§7.12) y dock-apps.mjs (§7.14).
import { squircle, f } from './geom.mjs';
import { lg, st, movePath } from './dock.mjs';

export const W = '#FFFFFF', K = '#000000', C = 512;
export const p = (d, attrs) => `<path d="${d}" ${attrs}/>`;
export const blk = (o) => `fill="${K}" fill-opacity="${o}"`;
export const wht = (o) => `fill="${W}" fill-opacity="${o}"`;
export const line = (c, w, o) => `fill="none" stroke="${c}"${o !== undefined ? ` stroke-opacity="${o}"` : ''} stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"`;
export const drop = (d, y, x = 0) => movePath(d, 1, x, y);

/** Polígono con esquinas de arco circular: pts = [[x, y, radio], …] en sentido horario. */
export function fillet(pts) {
  const n = pts.length;
  let d = '';
  for (let i = 0; i < n; i++) {
    const [x, y, r] = pts[i], a = pts[(i + n - 1) % n], b = pts[(i + 1) % n];
    const u = (q) => { const l = Math.hypot(q[0] - x, q[1] - y); return [(q[0] - x) / l, (q[1] - y) / l]; };
    const ua = u(a), ub = u(b);
    const half = Math.acos(ua[0] * ub[0] + ua[1] * ub[1]) / 2, t = r / Math.tan(half);
    const cw = ua[0] * ub[1] - ua[1] * ub[0] < 0 ? 1 : 0; // convexa = 1
    d += `${i ? 'L' : 'M'}${f(x + ua[0] * t)} ${f(y + ua[1] * t)}A${r} ${r} 0 0 ${cw} ${f(x + ub[0] * t)} ${f(y + ub[1] * t)}`;
  }
  return d + 'z';
}
export const oval = (cx, cy, rx, ry) => `M${f(cx - rx)} ${f(cy)}A${f(rx)} ${f(ry)} 0 1 1 ${f(cx + rx)} ${f(cy)}A${f(rx)} ${f(ry)} 0 1 1 ${f(cx - rx)} ${f(cy)}z`;

// ---------- cuerpo del tema BC (§7.1, §7.2) ----------
export const BODY = squircle(824, 185, 0.6, 100, 100);
export function app({ top, bottom, light = false, defs = '', glyph, shadows = true }) {
  return (
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs>` +
    lg('bg', C, 100, C, 924, st(0, top), st(1, bottom)) + lg('hl', C, 100, C, 560, st(0, W, '.22'), st(1, W, '0')) + defs + `</defs>` +
    (shadows
      ? p(squircle(824, 185, 0.6, 100, 128), `${blk('.07')} stroke="${K}" stroke-opacity=".05" stroke-width="36" stroke-linejoin="round"`) +
        p(squircle(824, 185, 0.6, 100, 112), blk('.26'))
      : '') +
    p(BODY, 'fill="url(#bg)"') + p(BODY, 'fill="url(#hl)"') + p(BODY, light ? `fill="none" stroke="${K}" stroke-opacity=".10" stroke-width="6"` : `fill="none" stroke="${W}" stroke-opacity=".14" stroke-width="3"`) +
    glyph + `</svg>\n`
  );
}
/** Pasa un glifo (o sus degradados) de la loseta del Dock (896) al cuerpo del tema (824): misma proporción, centrado en 512. */
export const S = 824 / 896, T0 = C * (1 - S);
export const small = (svg) => svg
  .replace(/ d="([^"]+)"/g, (_, d) => ` d="${movePath(d, S, T0, T0)}"`)
  .replace(/ (cx|cy|x1|x2|y1|y2)="([^"]+)"/g, (_, a, v) => ` ${a}="${f(v * S + T0)}"`)
  .replace(/ (r|stroke-width)="([^"]+)"/g, (_, a, v) => ` ${a}="${f(v * S)}"`);
/** El dibujo completo del Dock lleva trazos finos a propósito (cordón, surcos); @32 y @16 cumplen el mínimo de §7.3. */
export const allow = (svg, why) => svg.replace('<defs>', `<!-- lint-allow: stroke ${why} --><defs>`);
/** Sombra de apoyo suave: capas que bajan y se apagan (sin desenfoque). */
export const soft = (d, n = 9, step = 6, o = '.035') => Array.from({ length: n }, (_, i) => p(drop(d, (n - i) * step), blk(o))).join('');
