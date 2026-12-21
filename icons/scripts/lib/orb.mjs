// Orbe del Asistente (SPEC §7.11), común a la app del tema BC (golden-gate.mjs) y a la del Dock (dock-dynamic.mjs).
// Núcleo esférico frío, una órbita abierta que se afina y un destello de cuatro puntas en la abertura.
// Misma metáfora que assistant-symbolic (§3.11). Sin filtros ni recortes: solo paths y degradados.
import { f } from './geom.mjs';
import { st, lg, rg } from './dock.mjs';

const RAD = Math.PI / 180;
/** Destello de cuatro puntas romas: radio r, cintura w, redondeo de punta t. */
export function spark(x, y, r, w, t) {
  const p = [[0, -1], [1, 0], [0, 1], [-1, 0]], L = r - t, h = t * 0.62;
  let d = '';
  for (let i = 0; i < 4; i++) {
    const [ax, ay] = p[i], [bx, by] = p[(i + 1) % 4];
    d += (i ? '' : `M${f(x + ax * L - bx * h)} ${f(y + ay * L - by * h)}`) +
      `Q${f(x + ax * (r + t * 0.35))} ${f(y + ay * (r + t * 0.35))} ${f(x + ax * L + bx * h)} ${f(y + ay * L + by * h)}` +
      `Q${f(x + (ax + bx) * w)} ${f(y + (ay + by) * w)} ${f(x + bx * L + ax * h)} ${f(y + by * L + ay * h)}`;
  }
  return d + 'Z';
}
/** Órbita de a0 a a1 (grados de reloj): borde exterior R y borde interior desplazado hacia el destello, de g0 (junto a él) a g1. */
export function orbit(cx, cy, R, a0, a1, g0, g1) {
  const r = R - (g0 + g1) / 2, s = ((g1 - g0) / 2) * Math.SQRT1_2, ix = cx + s, iy = cy - s;
  const out = (a) => [cx + R * Math.sin(a * RAD), cy - R * Math.cos(a * RAD)];
  // corte del radio con el borde interior
  const inn = (a) => {
    const ux = Math.sin(a * RAD), uy = -Math.cos(a * RAD), b = ux * (cx - ix) + uy * (cy - iy);
    const t = -b + Math.sqrt(b * b - ((cx - ix) ** 2 + (cy - iy) ** 2 - r * r));
    return [cx + ux * t, cy + uy * t, R - t];
  };
  const P = (p) => `${f(p[0])} ${f(p[1])}`, i0 = inn(a0), i1 = inn(a1), c0 = f(i0[2] / 2), c1 = f(i1[2] / 2);
  return `M${P(out(a0))}A${f(R)} ${f(R)} 0 1 1 ${P(out(a1))}A${c1} ${c1} 0 0 1 ${P(i1)}A${f(r)} ${f(r)} 0 1 0 ${P(i0)}A${c0} ${c0} 0 0 1 ${P(out(a0))}Z`;
}
/** Todo en proporción a R (radio exterior de la órbita). g0/g1 = grosor mínimo y máximo de la órbita. */
export function orb(cx, cy, R, { core = 0.58, s = 0.46, w = 0.075, a = [84, 366], g0 = 0.05, g1 = 0.15 } = {}) {
  const sx = cx + R * 0.76, sy = cy - R * 0.76, r = R * core;
  return {
    sx, sy, r,
    path: (dy = 0) => orbit(cx, cy + dy, R, a[0], a[1], R * g0, R * g1),
    star: (dy = 0) => spark(sx, sy + dy, R * s, R * w, R * 0.05),
    disc: (attrs, dy = 0, k = 1) => `<circle cx="${f(cx)}" cy="${f(cy + dy)}" r="${f(r * k)}" ${attrs}/>`,
    defs:
      rg('oa', cx, cy, R * 1.12, st(0.3, '#2F7BFF', '.42'), st(0.72, '#2F7BFF', '.12'), st(1, '#2F7BFF', '0')) +
      rg('ob', cx - r * 0.28, cy - r * 0.5, r * 1.6, st(0, '#67D3FF'), st(0.42, '#2F7BFF'), st(0.8, '#3A45C4'), st(1, '#1B2742')) +
      rg('oc', cx + r * 0.1, cy + r * 1.15, r * 1.05, st(0, '#5BE0C8', '.75'), st(0.45, '#5BE0C8', '.28'), st(1, '#5BE0C8', '0')) +
      lg('od', cx - R * 0.7, cy + R * 0.7, cx + R * 0.7, cy - R * 0.7, st(0, '#6B77F0'), st(0.45, '#6AA8FF'), st(1, '#67D3FF')) +
      rg('ot', cx - r * 0.12, cy - r * 0.62, r * 0.72, st(0, '#FFFFFF', '.62'), st(0.45, '#FFFFFF', '.2'), st(1, '#FFFFFF', '0')) +
      lg('os', sx, sy - R * s, sx, sy + R * s, st(0, '#FFFFFF'), st(1, '#E4E9F2')),
  };
}
