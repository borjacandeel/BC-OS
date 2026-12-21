// Volumen común de los iconos del Dock «MacOS-Like» (SPEC §7.8 y §7.10). Todo en un lienzo de 1024,
// sin filtros, máscaras ni recortes: solo degradados y anillos rellenos, para que Qt 6.4 (sin filtros),
// Qt ≥ 6.7 (con ellos) y resvg pinten exactamente lo mismo.
import { squircle, f } from './geom.mjs';

export const SIZE = 896, R = 232, SM = 0.4, X0 = 64;
export const BODY = squircle(SIZE, R, SM, X0, X0);
/** Loseta propia encogida «w» por lado. */
export const inset = (w) => squircle(SIZE - 2 * w, R - w, SM, X0 + w, X0 + w);

export const st = (o, c, op) => `<stop offset="${o}" stop-color="${c}"${op !== undefined ? ` stop-opacity="${op}"` : ''}/>`;
export const lg = (id, x1, y1, x2, y2, ...stops) =>
  `<linearGradient id="${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" gradientUnits="userSpaceOnUse">${stops.join('')}</linearGradient>`;
export const rg = (id, cx, cy, r, ...stops) =>
  `<radialGradient id="${id}" cx="${cx}" cy="${cy}" r="${r}" gradientUnits="userSpaceOnUse">${stops.join('')}</radialGradient>`;

/** Sombra difusa de las losetas propias: seis capas que crecen «e» y bajan 2 + 0.55·e. */
export const SHADOW = [[3, '.08'], [9, '.05'], [16, '.04'], [24, '.03'], [32, '.02'], [40, '.012']]
  .map(([e, o]) => `<path d="${squircle(SIZE + 2 * e, R + e, SM, X0 - e, X0 - e + Math.round(2 + 0.55 * e))}" fill="#000000" fill-opacity="${o}"/>`)
  .join('');

// ---------- transformación de paths (escala + traslación; admite absolutos y relativos) ----------
export function movePath(d, s, tx = 0, ty = 0) {
  const n = { m: 2, l: 2, h: 1, v: 1, c: 6, s: 4, q: 4, t: 2, a: 7, z: 0 };
  let out = '', first = true;
  for (const [, c, body] of d.matchAll(/([a-zA-Z])([^a-zA-Z]*)/g)) {
    const l = c.toLowerCase(), abs = c !== l || (first && l === 'm');
    const v = [];
    if (l === 'a') { // las banderas de arco pueden ir pegadas («0 01-1 1»)
      const re = /\s*,?\s*([-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)/iy, fl = /\s*,?\s*([01])/y; let i = 0, k = 0;
      while (i < body.trimEnd().length) { const r = k % 7 === 3 || k % 7 === 4 ? fl : re; r.lastIndex = i; const m = r.exec(body); v.push(+m[1]); i = r.lastIndex; k++; }
    } else v.push(...(body.match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?/gi) || []).map(Number));
    const o = v.map((x, i) => {
      const k = i % (n[l] || 1);
      if (l === 'a') return k < 2 ? x * s : k < 5 ? x : x * s + (abs ? (k === 5 ? tx : ty) : 0);
      if (l === 'h') return x * s + (abs ? tx : 0);
      if (l === 'v') return x * s + (abs ? ty : 0);
      return x * s + (abs ? (k % 2 ? ty : tx) : 0);
    });
    out += (first ? 'M' : c) + o.map(f).join(' '); first = false;
  }
  return out;
}

// ---------- volumen (SPEC §7.10) ----------
// Una sola luz, cenital. Cada tono fija: luz (arriba), penumbra (abajo), arista superior, su halo y rebote inferior.
export const TONES = {
  dark: { light: '.07', shade: '.2', edge: '.44', halo: '.12', bounce: '.15' },
  color: { light: '.12', shade: '.1', edge: '.62', halo: '.2', bounce: '.24' },
  paper: { light: '0', shade: '.05', edge: '.9', halo: '.4', bounce: '0', line: '.14' },
};
/**
 * @param tone   'dark' | 'color' | 'paper'
 * @param shape  (w) => path de la loseta encogida w por lado (en 1024)
 * @param metal  brillo metálico de las utilidades (banda diagonal y bisel)
 * Devuelve {defs, under, over, rim}: sombra de contacto · luz sobre la loseta · aristas (encima del glifo).
 */
export function volume(tone, shape, { metal = false, p = 'v' } = {}) {
  const T = TONES[tone], W = '#FFFFFF', K = '#000000', B = shape(0);
  const ring = (w, fill, w0 = 0) => `<path fill-rule="evenodd" d="${shape(w0)}${shape(w0 + w)}" fill="${fill}"/>`;
  const defs =
    lg(p + 'l', 512, 64, 512, 520, st(0, W, T.light), st(1, W, 0)) +
    lg(p + 's', 512, 620, 512, 960, st(0, K, 0), st(1, K, T.shade)) +
    lg(p + 'e', 512, 64, 512, 420, st(0, W, T.edge), st(0.3, W, String(+(T.edge * 0.45).toFixed(3))), st(1, W, 0)) +
    lg(p + 'h', 512, 64, 512, 300, st(0, W, T.halo), st(1, W, 0)) +
    (T.bounce !== '0' ? lg(p + 'b', 512, 700, 512, 960, st(0, W, 0), st(1, W, T.bounce)) : '') +
    lg(p + 'k', 512, 640, 512, 960, st(0, K, 0), st(1, K, T.line || '.3')) +
    (metal
      ? lg(p + 'm', 96, 160, 928, 864, st(0.08, W, 0), st(0.26, W, '.03'), st(0.34, W, '.095'), st(0.42, W, '.035'), st(0.52, W, 0), st(0.64, W, 0), st(0.73, W, '.045'), st(0.81, W, 0)) +
        lg(p + 'n', 96, 64, 928, 960, st(0, W, '.34'), st(0.2, W, '.08'), st(0.36, W, '.3'), st(0.52, W, '.05'), st(0.74, W, '.2'), st(0.86, W, '.05'), st(1, W, '.22'))
      : '');
  const under = [[15, '.06'], [9, '.09'], [4, '.13']].map(([y, o]) => `<path d="${movePath(B, 1, 0, y)}" fill="#000000" fill-opacity="${o}"/>`).join('');
  const over = (T.light !== '0' ? `<path d="${B}" fill="url(#${p}l)"/>` : '') + `<path d="${B}" fill="url(#${p}s)"/>` + (metal ? `<path d="${B}" fill="url(#${p}m)"/>` : '');
  const rim =
    (metal ? ring(15, `url(#${p}n)`) + `<path d="${shape(15)}" fill="none" stroke="#000000" stroke-opacity=".18" stroke-width="3"/>` : '') +
    ring(7, `url(#${p}k)`) + ring(20, `url(#${p}h)`) + ring(7, `url(#${p}e)`) +
    (T.bounce !== '0' ? ring(6, `url(#${p}b)`, 5) : '');
  return { defs, under, over, rim };
}

/** Loseta propia completa. `bg` = paradas del degradado del cuerpo. */
export function tile({ bg, tone = 'dark', metal = false, glyph = '', defs = '' }) {
  const v = volume(tone, inset, { metal });
  return (
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs>` + lg('bg', 512, 64, 512, 960, ...bg) + v.defs + defs + `</defs>` +
    SHADOW + v.under + `<path d="${BODY}" fill="url(#bg)"/>` + v.over + glyph + v.rim + `</svg>\n`
  );
}
export const DARK = [st(0, '#414144'), st(0.55, '#232326'), st(1, '#1C1C1E')];
