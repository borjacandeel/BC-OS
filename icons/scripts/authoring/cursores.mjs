#!/usr/bin/env node
// Autoría de BC-cursors, el tema de punteros propio de BC OS (SPEC §7.13). Dibujo original, escrito a mano.
//   icons/cursores/<nombre>.svg              un puntero por archivo, lienzo 32×32 (nominal Xcursor 24)
//   icons/cursores/progreso/progreso-NN.svg  flecha + anillo de espera (el de cursor-espera.mjs), 24 × 15°
//   icons/cursores/puntos.json               punto caliente de cada uno, en coordenadas del lienzo
// Sin filtros ni transform: las piezas se definen una vez y se escriben ya colocadas.
//   node scripts/authoring/cursores.mjs
import fs from 'node:fs';
import path from 'node:path';
import { f } from '../lib/geom.mjs';
import { ROOT, CURSORES } from '../lib/spec.mjs';
import { FRAMES, STEP, spinner, svg } from './cursor-espera.mjs';

const { contorno: W, radio: R, colores: C } = CURSORES;
const rad = (d) => (d * Math.PI) / 180;

/* ───────── Geometría: un trazado es una lista de órdenes absolutas [orden, ...números] ───────── */

/** Polígono cerrado de vértices [x, y, r] con esquinas de arco real (r = radio; 0 = viva). */
function poli(pts) {
  const n = pts.length, out = [], used = new Array(n).fill(0);
  const v = pts.map((p, i) => {
    const a = pts[(i + n - 1) % n], b = pts[(i + 1) % n];
    const la = Math.hypot(a[0] - p[0], a[1] - p[1]), lb = Math.hypot(b[0] - p[0], b[1] - p[1]);
    const ua = [(a[0] - p[0]) / la, (a[1] - p[1]) / la], ub = [(b[0] - p[0]) / lb, (b[1] - p[1]) / lb];
    const ang = Math.acos(Math.max(-1, Math.min(1, ua[0] * ub[0] + ua[1] * ub[1])));
    const t = p[2] / Math.tan(ang / 2);
    used[i] = t;
    return { p1: [p[0] + ua[0] * t, p[1] + ua[1] * t], p2: [p[0] + ub[0] * t, p[1] + ub[1] * t], r: p[2], sw: ua[0] * ub[1] - ua[1] * ub[0] < 0 ? 1 : 0, lb };
  });
  v.forEach((q, i) => {
    if (used[i] + used[(i + 1) % n] > q.lb + 0.02) throw new Error(`radios demasiado grandes entre los vértices ${i} y ${(i + 1) % n}: ${f(used[i] + used[(i + 1) % n])} > ${f(q.lb)}`);
    out.push([i ? 'L' : 'M', ...q.p1]);
    if (q.r) out.push(['A', q.r, 0, q.sw, ...q.p2]);
  });
  return [...out, ['Z']];
}
const linea = (...p) => p.map((q, i) => [i ? 'L' : 'M', ...q]);
const circulo = (x, y, r) => [['M', x, y - r], ['A', r, 1, 1, x, y + r], ['A', r, 1, 1, x, y - r], ['Z']];
/** Aplica a cada punto fn(x, y); espejo = true si fn invierte el sentido de giro (cambia los arcos). */
const mover = (d, fn, espejo = false) => d.map(([o, ...n]) => {
  if (o === 'Z') return [o];
  if (o === 'A') return ['A', n[0], n[1], espejo ? 1 - n[2] : n[2], ...fn(n[3], n[4])];
  const r = []; for (let i = 0; i < n.length; i += 2) r.push(...fn(n[i], n[i + 1])); return [o, ...r];
});
const giro = (deg, cx = 0, cy = 0, dx = 0, dy = 0) => (x, y) => {
  const a = rad(deg), c = Math.cos(a), s = Math.sin(a), u = x - cx, v = y - cy;
  return [cx + u * c - v * s + dx, cy + u * s + v * c + dy];
};
const txt = (d, dx = 0, dy = 0) => d.map(([o, ...n]) => {
  if (o === 'Z') return 'Z';
  if (o === 'A') return `A${f(n[0])} ${f(n[0])} 0 ${n[1]} ${n[2]} ${f(n[3] + dx)} ${f(n[4] + dy)}`;
  return o + n.map((v, i) => f(v + (i % 2 ? dy : dx))).join(' ');
}).join('');

/* ───────── Capas ───────── */

// Una pieza es { d, t }: t = 0 para un área cerrada, t > 0 para un trazo de extremos redondos de grosor t.
const area = (d) => ({ d, t: 0 });
const trazo = (t, ...p) => ({ d: Array.isArray(p[0][0]) ? p[0] : linea(...p), t });
const todas = (piezas, fn, espejo) => piezas.map((p) => ({ ...p, d: mover(p.d, fn, espejo) }));

/** Dibuja las piezas crecidas `extra` por cada lado, de un color. Con opacidad, el grupo se funde como una sola silueta. */
function capa(piezas, extra, color, { op = 1, dy = 0 } = {}) {
  const uno = piezas.length === 1, o = op < 1 ? ` opacity="${String(op).replace(/^0/, '')}"` : '';
  const out = piezas.map(({ d, t }) => {
    const g = t + 2 * extra;
    const s = g > 0 ? ` stroke="${color}" stroke-width="${f(g)}" stroke-linejoin="round"${t ? ' stroke-linecap="round"' : ''}` : '';
    return `<path d="${txt(d, 0, dy)}" fill="${t ? 'none' : color}"${s}${uno ? o : ''}/>`;
  }).join('');
  return uno || !o ? out : `<g${o}>${out}</g>`;
}
/** Sombra común: cuatro siluetas negras, cada vez más bajas y más anchas. `borde` = lo que ya crece el contorno. */
const sombra = (piezas, borde = W) => CURSORES.sombra.map(([dy, extra, op]) => capa(piezas, borde + extra, C.sombra, { op, dy })).join('');
/** Figura negra de la familia: sombra, contorno blanco uniforme y relleno negro. */
const figura = (piezas, w = W) => sombra(piezas, w) + capa(piezas, w, C.blanco) + capa(piezas, 0, C.negro);

/* ───────── Flecha ───────── */

// Ejes propios: punta (sin redondear) en (0,0), eje vertical. Alas a ±22,5°: al girarla queda el borde izquierdo
// vertical, el derecho a 45° y la base del ala horizontal, los tres nítidos.
const A = CURSORES.flecha;
const FLECHA = (() => {
  const x = A.ala * Math.sin(rad(22.5)), y = A.ala * Math.cos(rad(22.5));
  const yb = y + (A.cola - x) * Math.tan(rad(22.5));            // donde la cola sale de la base de las alas
  return [area(poli([[0, 0, R], [x, y, R], [A.cola, yb, A.axila], [A.cola, A.largo, A.fin], [-A.cola, A.largo, A.fin], [-A.cola, yb, A.axila], [-x, y, R]]))];
})();
// Centro del arco de la punta, en el eje: R / sen 22,5°. La punta visible (blanco) queda W + R por delante.
const PUNTA = R / Math.sin(rad(22.5)) - R - W;
/** Flecha girada `deg` con la punta visible en (x, y). */
const flecha = (deg, x, y) => todas(FLECHA, (u, v) => giro(deg)(u, v - PUNTA).map((n, i) => n + (i ? y : x)));
const [HX, HY] = A.punta;
const DEFECTO = flecha(-22.5, HX, HY);
const espejo = (piezas) => todas(piezas, (x, y) => [32 - x, y], true);

/* ───────── Dobles flechas ───────── */

const D = CURSORES.doble;
/** Mitad derecha de una cabeza que apunta a -y con el vértice (sin redondear) en (0, -l); */
const lado = (l, a) => [[a, a - l, D.rAla], [D.asta, a - l, D.axila]];
const inv = (pts, sx, sy) => pts.map(([x, y, q]) => [x * sx, y * sy, q]);
const enCentro = (pts, deg) => todas([area(poli(pts))], giro(deg, 0, 0, 16, 16));
/** Flecha doble centrada en (16, 16). */
const doble = (deg, { largo: l, ala: a } = D) => enCentro([
  [0, -l, R], ...lado(l, a), ...inv(lado(l, a), 1, -1).reverse(), [0, l, R], ...inv(lado(l, a), -1, -1), ...inv(lado(l, a), -1, 1).reverse(),
], deg);
/** Media flecha: del centro hacia un solo lado. */
const media = (deg, { largo: l, ala: a } = D.conBarra) => enCentro([
  [0, -l, R], ...lado(l, a), [D.asta, 0, 0], [-D.asta, 0, 0], ...inv(lado(l, a), -1, 1).reverse(),
], deg);
const barra = (deg) => todas([trazo(D.barra, [0, -D.barraLargo], [0, D.barraLargo])], giro(deg, 0, 0, 16, 16));

/* ───────── Manos ───────── */

const M = CURSORES.mano;
const dedo = (i, y) => trazo(2 * M.r[i], [M.x[i], 17], [M.x[i], y]);
const PALMA = area(poli(M.palma));
const COSTURAS = M.costuras.map(([x, y0, y1]) => trazo(M.costura, [x, y0], [x, y1]));
/** Guante: sombra, halo claro (para fondos oscuros), contorno negro, blanco y costuras. */
const mano = (dedos) => {
  const p = [PALMA, ...dedos];
  return sombra(p, M.contorno) + capa(p, M.contorno + M.halo, C.claro, { op: M.haloOp }) + capa(p, M.contorno, C.negro) + capa(p, 0, C.blanco) + capa(COSTURAS, 0, C.negro);
};
const pulgar = trazo(2 * M.rPulgar, [16.2, 22.3], [9.3, 16.6]);
const ABIERTA = mano([pulgar, ...M.abierta.map(([x0, y0, x1, y1, q]) => trazo(2 * q, [x0, y0], [x1, y1]))]);
const nudillos = [dedo(1, 12.6), dedo(2, 13), dedo(3, 14)];
const PUNO = mano([trazo(2 * M.rPulgar, [16.2, 22.3], [11, 17.4]), dedo(0, 13), ...nudillos]);
const SENALA = mano([pulgar, dedo(0, 4 + M.contorno + M.r[0]), ...nudillos]);

/* ───────── Insignias y prohibido ───────── */

const I = CURSORES.insignia;
// El centro va en píxel entero (glifos de 2 px) o en medio píxel (glifos de 1 px: líneas e interrogación).
function insignia(color, glifo, c = I.x) {
  const disco = [area(circulo(c, c, I.r))];
  return sombra(disco) + capa(disco, W, C.blanco) + capa(disco, 0, color) + capa(todas(glifo, (x, y) => [c + x, c + y]), 0, C.claro);
}
/** Prohibido: disco blanco, aro rojo y barra a 45° (de arriba a la izquierda a abajo a la derecha). */
function prohibido(cx, cy, r, g) {
  const k = r * Math.SQRT1_2, disco = [area(circulo(cx, cy, r + g / 2))];
  return sombra(disco) + capa(disco, W, C.blanco) + capa(disco, 0, C.claro) +
    capa([{ d: circulo(cx, cy, r), t: g }, trazo(g, [cx - k, cy - k], [cx + k, cy + k])], 0, C.rojo);
}

/* ───────── Lupa, cuentagotas y lápiz ───────── */

const L = CURSORES.lupa;
function lupa(mas) {
  const s = Math.SQRT1_2, en = (t) => [L.x + t * s, L.y + t * s];
  const p = [{ d: circulo(L.x, L.y, L.r), t: L.aro }, trazo(L.mango, en(L.r + 3.1), en(L.r + 6.6)), trazo(L.aro, en(L.r), en(L.r + 3.1))];
  const signo = [trazo(2, [L.x - 2.2, L.y], [L.x + 2.2, L.y])];
  if (mas) signo.push(trazo(2, [L.x, L.y - 2.2], [L.x, L.y + 2.2]));
  return sombra(p) + capa(p, W, C.blanco) + capa([area(circulo(L.x, L.y, L.r))], 0, C.blanco) + capa(p, 0, C.negro) + capa(signo, 0, C.negro);
}
// Útiles a 45° con la punta visible (el blanco) en (4, 28). Ejes propios: el útil hacia -y; `s` lo adelanta hasta la punta.
const util = (piezas, s) => todas(piezas, (x, y) => giro(45, 0, 0, 4, 28)(x, y + s));
const LAPIZ = util([area(poli([[0, -1.1, 0.7], [2.1, -7, 1.6], [2.1, -22, 1.5], [-2.1, -22, 1.5], [-2.1, -7, 1.6]]))], 1.1);
const LAPIZ_LUZ = util([trazo(1.1, [-2.1, -18.3], [2.1, -18.3])], 1.1);
const GOTAS = util([
  area(poli([[0.95, -1.9, 0.9], [1.6, -5, 1], [1.6, -14, 0], [-1.6, -14, 0], [-1.6, -5, 1], [-0.95, -1.9, 0.9]])),
  trazo(2.4, [-2.9, -14], [2.9, -14]),
  trazo(5, [0, -16.9], [0, -20.6]),
], 0.5);
const GOTAS_LUZ = util([trazo(1.2, [0, -6], [0, -11])], 0.5);

/* ───────── Barra de texto ───────── */

const T = CURSORES.texto;
const cuerno = (sx, sy) => [['M', T.c, T.c + sy * (T.alto - T.curva)], ['Q', T.c, T.c + sy * T.alto, T.c + sx * T.remate, T.c + sy * T.alto]];
const TEXTO = [trazo(T.t, [T.c, T.c - (T.alto - T.curva)], [T.c, T.c + (T.alto - T.curva)]), ...[[-1, -1], [1, -1], [-1, 1], [1, 1]].map(([x, y]) => trazo(T.t, cuerno(x, y))), trazo(T.t, [T.c - T.raya[1], T.c + T.raya[0]], [T.c + T.raya[1], T.c + T.raya[0]])];
const girado = (piezas) => todas(piezas, giro(90, T.c, T.c));

const cruz = (c, t, l) => [trazo(t, [c, c - l], [c, c + l]), trazo(t, [c - l, c], [c + l, c])];

/* ───────── Alias, humo, captura y cámara ───────── */

/** Flecha curva: sube desde abajo a la izquierda y apunta a 45°, con la punta visible en (x, y). */
function curva(x, y) {
  const a = 6.2, h = 1.4, y0 = R * Math.SQRT2 - R - W;       // cabeza de 90°: sus bordes quedan horizontal y vertical
  const punta = poli([[0, -y0, R], [a, a - y0, D.rAla], [h, a - y0, D.axila], [h, a - y0 + 2.2, 0], [-h, a - y0 + 2.2, 0], [-h, a - y0, D.axila], [-a, a - y0, D.rAla]]);
  const [bx, by] = giro(45, 0, 0, x, y)(0, a - y0 + 0.8), k = Math.SQRT1_2;
  return [area(mover(punta, giro(45, 0, 0, x, y))), trazo(2 * h, [['M', bx, by], ['C', bx - 5 * k, by + 5 * k, x - 13.2, y + 11.4, x - 13.2, y + 17.6]])];
}
/** Nubecilla de humo: círculos fundidos, clara con filo gris. */
function humo() {
  const p = [[19, 24.3, 1.9], [21.5, 21.4, 2.6], [25.1, 21.5, 2], [26.6, 24.3, 1.8], [22.9, 25.1, 2.1], [23.5, 23.2, 2], [21, 23.9, 1.7]].map((c) => area(circulo(...c)));
  return sombra(p, 1) + capa(p, 1, C.gris) + capa(p, 0, C.claro);
}
function captura() {
  const c = 16.5, disco = [area(circulo(c, c, 4))], x = cruz(c, 1, 9), w = CURSORES.fino;
  return sombra(x, w) + capa(x, w, C.blanco) + capa(disco, 1, C.claro, { op: 0.45 }) + capa(disco, 0, C.sombra, { op: 0.28 }) + capa(x, 0, C.negro);
}
function camara() {
  const cuerpo = [area(poli([[7, 11, 2], [9.6, 11, 0.8], [10.8, 8, 1], [16.2, 8, 1], [17.4, 11, 0.8], [19.2, 11, 0.3], [19.2, 9.6, 0.7], [22.4, 9.6, 0.7], [22.4, 11, 0.3], [25, 11, 2], [25, 23, 2.2], [7, 23, 2.2]]))];
  return figura(cuerpo) + capa([area(circulo(16, 16.8, 4.2))], 0, C.blanco) + capa([area(circulo(16, 16.8, 2.8))], 0, C.negro) + capa([area(circulo(22.5, 13.5, 0.9))], 0, C.blanco);
}

/* ───────── Punteros ───────── */


// Más grueso de esquinas redondas (cell).
const MAS = area(poli([[2, -7], [2, -2], [7, -2], [7, 2], [2, 2], [2, 7], [-2, 7], [-2, 2], [-7, 2], [-7, -2], [-2, -2], [-2, -7]].map(([x, y]) => [x, y, Math.abs(x) === Math.abs(y) ? 0.8 : R])));
const cuatro = (fn) => [0, 90, 180, 270].map(fn);
const triangulo = area(poli([[0, -11.3, R], [4.3, -7, D.rAla], [-4.3, -7, D.rAla]]));
/** Cuatro flechas: el hueco entre cabezas se rellena de blanco para que no queden agujeros minúsculos. */
function mover4() {
  const p = [...doble(0, D.cruz), ...doble(90, D.cruz)], fondo = [...p, ...enCentro([[0, -8.6, 1], [8.6, 0, 1], [0, 8.6, 1], [-8.6, 0, 1]], 0)];
  return sombra(fondo) + capa(fondo, W, C.blanco) + capa(p, 0, C.negro);
}
// Flecha suelta (arriba): la cabeza de la familia con asta larga y final redondo; punta visible en (0, 0).
const SUELTA = (() => { const y = R * Math.SQRT2 - R - W, a = 5.9; return [area(poli([[0, -y, R], [a, a - y, D.rAla], [D.asta + 0.1, a - y, D.axila], [D.asta + 0.1, 16.4, 1], [-D.asta - 0.1, 16.4, 1], [-D.asta - 0.1, a - y, D.axila], [-a, a - y, D.rAla]]))]; })();
const suelta = (deg, x, y) => figura(todas(SUELTA, giro(deg, 0, 0, x, y)));

const BASE = figura(DEFECTO);
const PUNTEROS = {
  default: [[4, 4], BASE],
  right_ptr: [[28, 4], figura(espejo(DEFECTO))],
  center_ptr: [[16, 4], figura(flecha(0, 16, 4))],
  alias: [[24, 6], figura(curva(23.64, 6.36))],
  copy: [[4, 4], BASE + insignia(C.verde, [trazo(1.8, [-2.1, 0], [2.1, 0]), trazo(1.8, [0, -2.1], [0, 2.1])])],
  'context-menu': [[4, 4], BASE + insignia(C.gris, [-2, 0, 2].map((y) => trazo(1, [-2, y], [2, y])), I.medio)],
  help: [[4, 4], BASE + insignia(C.azul, [trazo(1.3, [['M', -1.75, -1.35], ['A', 1.75, 1, 1, 0.65, 0.28], ['Q', 0, 0.6, 0, 1.2]]), trazo(1.4, [0, 3], [0, 3])], I.medio)],
  'no-drop': [[4, 4], BASE + prohibido(I.x, I.y, 4, 1.5)],
  'not-allowed': [[16, 16], prohibido(16, 16, 7.4, 2.6)],
  pointer: [[13, 4], SENALA],
  desaparecer: [[4, 4], BASE + humo()],
  openhand: [[16, 16], ABIERTA],
  'dnd-move': [[16, 16], PUNO],
  'dnd-no-drop': [[16, 16], PUNO + prohibido(23, 23, 4, 1.5)],
  text: [[16, 16], figura(TEXTO, CURSORES.fino)],
  'vertical-text': [[16, 16], figura(girado(TEXTO), CURSORES.fino)],
  crosshair: [[16, 16], figura(cruz(16.5, 1, 8.5), CURSORES.fino)],
  captura: [[16, 16], captura()],
  camara: [[16, 16], camara()],
  cell: [[16, 16], figura(todas([MAS], (x, y) => [16 + x, 16 + y]))],
  size_hor: [[16, 16], figura(doble(90))],
  size_ver: [[16, 16], figura(doble(0))],
  size_bdiag: [[16, 16], figura(doble(45))],
  size_fdiag: [[16, 16], figura(doble(-45))],
  'col-resize': [[16, 16], figura([...doble(90, D.conBarra), ...barra(0)])],
  'row-resize': [[16, 16], figura([...doble(0, D.conBarra), ...barra(90)])],
  'w-only': [[16, 16], figura([...media(-90), ...barra(0)])],
  'e-only': [[16, 16], figura([...media(90), ...barra(0)])],
  'n-only': [[16, 16], figura([...media(0), ...barra(90)])],
  's-only': [[16, 16], figura([...media(180), ...barra(90)])],
  fleur: [[16, 16], mover4()],
  'all-scroll': [[16, 16], figura([...cuatro((g) => todas([triangulo], giro(g, 0, 0, 16, 16))[0]), area(circulo(16, 16, 2.2))])],
  'zoom-in': [[L.x, L.y], lupa(true)],
  'zoom-out': [[L.x, L.y], lupa(false)],
  'color-picker': [[4, 28], figura(GOTAS) + capa(GOTAS_LUZ, 0, C.blanco)],
  pencil: [[4, 28], figura(LAPIZ) + capa(LAPIZ_LUZ, 0, C.blanco)],
  'up-arrow': [[16, 4], suelta(0, 16, 4)],
  'down-arrow': [[16, 28], suelta(180, 16, 28)],
  'left-arrow': [[4, 16], suelta(-90, 4, 16)],
  'right-arrow': [[28, 16], suelta(90, 28, 16)],
};

{
  const DIR = path.join(ROOT, CURSORES.dir), DIR_P = path.join(DIR, 'progreso');
  fs.mkdirSync(DIR_P, { recursive: true });
  const puntos = {};
  for (const [n, [punto, cuerpo]] of Object.entries(PUNTEROS)) {
    fs.writeFileSync(path.join(DIR, n + '.svg'), svg(cuerpo));
    puntos[n] = punto;
  }
  for (let i = 0; i < FRAMES; i++) fs.writeFileSync(path.join(DIR_P, `progreso-${String(i + 1).padStart(2, '0')}.svg`), svg(BASE + spinner(23, 23, 0.55, i * STEP)));
  puntos.progreso = PUNTEROS.default[0];
  fs.writeFileSync(path.join(DIR, 'puntos.json'), '{\n' + Object.entries(puntos).map(([k, v]) => `  ${JSON.stringify(k)}: [${v.join(', ')}]`).join(',\n') + '\n}\n');
  console.log(`escritos ${Object.keys(PUNTEROS).length} punteros y ${FRAMES} fotogramas de progreso en ${path.relative(process.cwd(), DIR) || '.'}`);
}
