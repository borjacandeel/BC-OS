#!/usr/bin/env node
// Iconos del Dock «MacOS-Like» redibujados por BC con relieve (SPEC §7.8 y §7.10): Ajustes (engranajes
// con bisel) y Vista previa (lupa sobre fotografías apiladas). Geometría propia, escrita a mano; colores de
// loseta los del tema. Sin filtros, máscaras, recortes ni imágenes.
//   node scripts/authoring/dock-relief.mjs
import fs from 'node:fs';
import path from 'node:path';
import { f } from '../lib/geom.mjs';
import { ROOT } from '../lib/spec.mjs';
import { tile, lg, rg, st, movePath } from '../lib/dock.mjs';

const OUT = path.resolve(ROOT, '..', 'shell', 'assets', 'apps');
const rad = (d) => (d * Math.PI) / 180;
const pol = (cx, cy, r, a) => [cx + r * Math.sin(rad(a)), cy - r * Math.cos(rad(a))]; // ángulo «de reloj»
const pt = ([x, y]) => `${f(x)} ${f(y)}`;
const circ = (cx, cy, r) => `M${f(cx - r)} ${f(cy)}A${f(r)} ${f(r)} 0 1 1 ${f(cx + r)} ${f(cy)}A${f(r)} ${f(r)} 0 1 1 ${f(cx - r)} ${f(cy)}z`;
const p = (d, attrs) => `<path d="${d}" ${attrs}/>`;
const blk = (o) => `fill="#000000" fill-opacity="${o}"`;
const line = (c, o, w) => `fill="none" stroke="${c}" stroke-opacity="${o}" stroke-width="${w}"`;

// ================= Ajustes =================
/** Engranaje: n dientes trapezoidales de punta redondeada entre rr (raíz) y rt (punta). br/bt = medio ancho angular en raíz y punta. */
function gear(cx, cy, n, rr, rt, br, bt, q, phase = 0) {
  let d = '';
  for (let i = 0; i < n; i++) {
    const a = phase + (360 / n) * i, tq = (q / rt) * 57.3;
    const r0 = pol(cx, cy, rr, a - br), t0 = pol(cx, cy, rt, a - bt), t1 = pol(cx, cy, rt, a + bt), r1 = pol(cx, cy, rr, a + br);
    const L = Math.hypot(t0[0] - r0[0], t0[1] - r0[1]), k = (L - q) / L;
    const b0 = [r0[0] + (t0[0] - r0[0]) * k, r0[1] + (t0[1] - r0[1]) * k], b1 = [r1[0] + (t1[0] - r1[0]) * k, r1[1] + (t1[1] - r1[1]) * k];
    d += (i ? `A${rr} ${rr} 0 0 1 ` : 'M') + pt(r0) + `L${pt(b0)}Q${pt(t0)} ${pt(pol(cx, cy, rt, a - bt + tq))}A${rt} ${rt} 0 0 1 ${pt(pol(cx, cy, rt, a + bt - tq))}Q${pt(t1)} ${pt(b1)}L${pt(r1)}`;
  }
  return d + `A${rr} ${rr} 0 0 1 ${pt(pol(cx, cy, rr, phase - br))}z`;
}
/** Ventana entre dos radios (sector de corona con esquinas redondeadas): los huecos que dejan los radios de la rueda. */
function windowPath(cx, cy, r0, r1, a0, a1, q) {
  const o = (q / r1) * 57.3, i = (q / r0) * 57.3;
  return `M${pt(pol(cx, cy, r1, a0 + o))}A${r1} ${r1} 0 0 1 ${pt(pol(cx, cy, r1, a1 - o))}Q${pt(pol(cx, cy, r1, a1))} ${pt(pol(cx, cy, r1 - q, a1))}` +
    `L${pt(pol(cx, cy, r0 + q, a1))}Q${pt(pol(cx, cy, r0, a1))} ${pt(pol(cx, cy, r0, a1 - i))}A${r0} ${r0} 0 0 0 ${pt(pol(cx, cy, r0, a0 + i))}` +
    `Q${pt(pol(cx, cy, r0, a0))} ${pt(pol(cx, cy, r0 + q, a0))}L${pt(pol(cx, cy, r1 - q, a0))}Q${pt(pol(cx, cy, r1, a0))} ${pt(pol(cx, cy, r1, a0 + o))}z`;
}
const drop = (d, y) => movePath(d, 1, 0, y);
const EO = 'fill-rule="evenodd" ';
const C = 512;
/** Pieza metálica en relieve: sombra, canto (grosor), cara, bisel claro arriba y oscuro abajo. */
const relief = (outer, inner, { th, face, side }) =>
  p(drop(outer, th + 26) + drop(inner, th + 26), EO + blk('.08')) + p(drop(outer, th + 14) + drop(inner, th + 14), EO + blk('.16')) +
  p(drop(outer, th) + drop(inner, th), EO + `fill="url(#${side})"`) + p(drop(outer, th / 2) + drop(inner, th / 2), EO + `fill="url(#${side})"`) +
  p(outer + inner, EO + `fill="url(#${face})"`) + p(outer, 'fill="none" stroke="url(#gb)" stroke-width="5"');

const ringO = gear(C, C, 24, 318, 368, 4.7, 3.1, 12), ringI = circ(C, C, 240);
const coreO = gear(C, C, 14, 164, 200, 7.8, 5.2, 11, 360 / 28);
const wins = Array.from({ length: 6 }, (_, i) => windowPath(C, C, 76, 134, i * 60 + 11, i * 60 + 49, 12)).join('');
const hub = circ(C, C, 30);
const settings = tile({
  tone: 'color', metal: true,
  bg: [st(0, '#A9A9AF'), st(1, '#616065')],
  defs:
    lg('gf', C, 150, C, 874, st(0, '#FFFFFF'), st(0.45, '#E3E3E6'), st(1, '#B8B8BA')) +
    lg('gs', C, 150, C, 890, st(0, '#9A9A9F'), st(1, '#5B5B60')) +
    lg('gb', C, 150, C, 874, st(0, '#FFFFFF', '1'), st(0.45, '#FFFFFF', '.55'), st(0.62, '#000000', '0'), st(1, '#000000', '.2')) +
    lg('gw', C, 280, C, 744, st(0, '#3A3A3E'), st(1, '#66666B')) +
    lg('cf', C, 318, C, 706, st(0, '#D6D6DA'), st(1, '#96969B')) +
    lg('cs', C, 318, C, 720, st(0, '#77777C'), st(1, '#434347')) +
    lg('gi', C, 280, C, 744, st(0, '#000000', '.5'), st(0.35, '#000000', '.1'), st(0.6, '#FFFFFF', '0'), st(1, '#FFFFFF', '.75')),
  glyph:
    // fondo del rebaje: se ve por la corona interior
    p(ringI, 'fill="url(#gw)"') +
    // sombra interior: la corona la proyecta sobre el fondo (arriba)
    [[30, '.1'], [20, '.12'], [10, '.16']].map(([y, o]) => p(circ(C, C, 240) + circ(C, C + y / 2, 240 - y / 2), EO + blk(o))).join('') +
    relief(coreO, wins + hub, { th: 10, face: 'cf', side: 'cs' }) +
    p(circ(C, C, 52), 'fill="none" stroke="#FFFFFF" stroke-opacity=".5" stroke-width="5"') +
    relief(ringO, ringI, { th: 13, face: 'gf', side: 'gs' }) +
    // aristas de la corona: labio interior (oscuro arriba, claro abajo) y surco torneado
    p(ringI, 'fill="none" stroke="url(#gi)" stroke-width="7"') +
    p(circ(C, C, 290), line('#000000', '.1', 5)) + p(circ(C, C + 4, 290), line('#FFFFFF', '.7', 4)),
});

// ================= Vista previa =================
/** Rectángulo girado «a» grados alrededor de (cx, cy), esquinas r. Coordenadas finales, sin transform. */
function card(cx, cy, w, h, a, r) {
  const c = Math.cos(rad(a)), s = Math.sin(rad(a));
  const P = (x, y) => pt([cx + x * c - y * s, cy + x * s + y * c]);
  const X = w / 2, Y = h / 2, arc = `A${r} ${r} 0 0 1 `;
  return `M${P(-X + r, -Y)}L${P(X - r, -Y)}${arc}${P(X, -Y + r)}L${P(X, Y - r)}${arc}${P(X - r, Y)}L${P(-X + r, Y)}${arc}${P(-X, Y - r)}L${P(-X, -Y + r)}${arc}${P(-X + r, -Y)}z`;
}
const local = (cx, cy, a) => (x, y) => pt([cx + x * Math.cos(rad(a)) - y * Math.sin(rad(a)), cy + x * Math.sin(rad(a)) + y * Math.cos(rad(a))]);
const photo = (cx, cy, w, h, a, fill) =>
  p(card(cx, cy + 22, w + 12, h + 12, a, 30), blk('.07')) + p(card(cx, cy + 12, w + 4, h + 4, a, 27), blk('.13')) +
  p(card(cx, cy, w, h, a, 24), 'fill="url(#pp)"') + p(card(cx, cy, w - 44, h - 44, a, 10), `fill="${fill}"`);

// foto principal: cielo, sol y dos cordilleras (ventana 456×340 centrada en F)
const F = [452, 440], FA = -5, Fp = local(F[0], F[1], FA);
const front =
  photo(F[0], F[1], 500, 384, FA, 'url(#sk)') +
  p(circ(...Fp(-118, -76).split(' ').map(Number), 40), 'fill="#FFD27D"') +
  p(`M${Fp(-228, 60)}C${Fp(-170, 10)} ${Fp(-130, -20)} ${Fp(-96, -20)}C${Fp(-50, -20)} ${Fp(-20, 40)} ${Fp(20, 50)}C${Fp(80, 60)} ${Fp(120, -40)} ${Fp(228, -56)}L${Fp(228, 160)}A10 10 0 0 1 ${Fp(218, 170)}L${Fp(-218, 170)}A10 10 0 0 1 ${Fp(-228, 160)}z`, 'fill="url(#m1)"') +
  p(`M${Fp(-228, 118)}C${Fp(-150, 70)} ${Fp(-60, 70)} ${Fp(10, 104)}C${Fp(90, 140)} ${Fp(160, 110)} ${Fp(228, 80)}L${Fp(228, 160)}A10 10 0 0 1 ${Fp(218, 170)}L${Fp(-218, 170)}A10 10 0 0 1 ${Fp(-228, 160)}z`, 'fill="url(#m2)"');

// lupa: cristal de radio LR en (LX, LY), aro torneado y mango a 45°
const LX = 604, LY = 590, LR = 170, AR = 206;
const chord = (a) => pol(LX, LY, LR, a);
const Lp = (x, y) => pt([LX + x, LY + y]);
const along = (d0, d1, hw) => { // cápsula del mango entre dos distancias al centro, a 45° hacia abajo a la derecha
  const u = Math.SQRT1_2, q = (d, s) => pt([LX + d * u - s * u, LY + d * u + s * u]);
  return { bar: `M${q(d0, -hw)}L${q(d1 - hw, -hw)}A${hw} ${hw} 0 0 1 ${q(d1 - hw, hw)}L${q(d0, hw)}z`, box: `M${q(d0, -hw)}L${q(d1, -hw)}L${q(d1, hw)}L${q(d0, hw)}z` };
};
const handle = along(248, 402, 36), neck = along(196, 262, 24), collar = along(236, 268, 40);
const glass =
  // paisaje ampliado: mismas capas que la foto, cerradas con el arco del cristal
  p(circ(LX, LY, LR), 'fill="url(#ls)"') +
  p(circ(LX - 62, LY - 62, 46), 'fill="#FFD27D"') +
  p(`M${pt(chord(-106))}C${Lp(-110, 0)} ${Lp(-60, -8)} ${Lp(-20, 30)}C${Lp(20, 66)} ${Lp(80, -50)} ${pt(chord(76))}A${LR} ${LR} 0 0 1 ${pt(chord(-106))}z`, 'fill="url(#l1)"') +
  p(`M${pt(chord(-132))}C${Lp(-70, 66)} ${Lp(-10, 84)} ${Lp(40, 104)}C${Lp(84, 118)} ${Lp(110, 90)} ${pt(chord(118))}A${LR} ${LR} 0 0 1 ${pt(chord(-132))}z`, 'fill="url(#l2)"') +
  // cristal: oscurece hacia el borde, reflejo superior en media luna y destello bajo
  p(circ(LX, LY, LR), 'fill="url(#lv)"') +
  p(`M${pt(pol(LX, LY, 150, -78))}A150 150 0 0 1 ${pt(pol(LX, LY, 150, 52))}C${Lp(60, -96)} ${Lp(-60, -86)} ${pt(pol(LX, LY, 150, -78))}z`, 'fill="url(#lh)"') +
  p(`M${pt(pol(LX, LY, 146, 118))}A146 146 0 0 1 ${pt(pol(LX, LY, 146, 158))}`, 'fill="none" stroke="#FFFFFF" stroke-opacity=".55" stroke-width="10" stroke-linecap="round"');
const ringLens = circ(LX, LY, AR) + circ(LX, LY, LR);
const loupeShadow = [[34, '.07'], [22, '.1'], [12, '.14']].map(([y, o]) => p(circ(LX, LY + y, AR) + circ(LX, LY + y, LR), EO + blk(o)) + p(drop(handle.bar, y), blk(o))).join('');
const preview = tile({
  tone: 'color',
  bg: [st(0, '#ACCFFF'), st(1, '#457AFF')],
  defs:
    lg('pp', C, 240, C, 720, st(0, '#FFFFFF'), st(1, '#E4E9F2')) +
    lg('p1', C, 220, C, 640, st(0, '#FFA66B'), st(1, '#D6336C')) +
    lg('p2', C, 220, C, 640, st(0, '#5BE0C8'), st(1, '#16A085')) +
    lg('sk', C, 270, C, 520, st(0, '#5CB0FF'), st(1, '#E6EBF5')) +
    lg('m1', C, 380, C, 620, st(0, '#8E9BFF'), st(1, '#4F5BDB')) +
    lg('m2', C, 500, C, 640, st(0, '#30D158'), st(1, '#16A085')) +
    lg('ls', C, LY - LR, C, LY + 40, st(0, '#67D3FF'), st(1, '#F5F5F7')) +
    lg('l1', C, LY - 40, C, LY + LR, st(0, '#9BA6FF'), st(1, '#4F5BDB')) +
    lg('l2', C, LY + 60, C, LY + LR, st(0, '#62E487'), st(1, '#1FA84F')) +
    rg('lv', LX, LY, LR, st(0.72, '#0B1220', 0), st(0.92, '#0B1220', '.12'), st(1, '#0B1220', '.38')) +
    lg('lh', C, LY - 150, C, LY - 50, st(0, '#FFFFFF', '.75'), st(1, '#FFFFFF', '.12')) +
    lg('rf', C, LY - AR, C, LY + AR, st(0, '#FFFFFF'), st(0.35, '#C3CCDB'), st(0.55, '#F5F5F7'), st(0.8, '#A7B3CC'), st(1, '#E4E9F2')) +
    lg('hd', LX + 268, LY + 170, LX + 170, LY + 268, st(0, '#5E6A80'), st(0.35, '#3A4660'), st(1, '#0B1220')) +
    lg('cl', LX + 206, LY + 150, LX + 150, LY + 206, st(0, '#FFFFFF'), st(0.5, '#C3CCDB'), st(1, '#5E6A80')),
  glyph:
    photo(566, 400, 460, 356, 13, 'url(#p2)') + photo(424, 404, 470, 360, -15, 'url(#p1)') + front +
    loupeShadow +
    p(neck.box, 'fill="url(#cl)"') + p(handle.bar, 'fill="url(#hd)"') + p(collar.box, 'fill="url(#cl)" stroke="#5E6A80" stroke-opacity=".5" stroke-width="3" stroke-linejoin="round"') +
    p(`M${f(LX + 290 * Math.SQRT1_2 + 20 * Math.SQRT1_2)} ${f(LY + 290 * Math.SQRT1_2 - 20 * Math.SQRT1_2)}L${f(LX + 356 * Math.SQRT1_2 + 20 * Math.SQRT1_2)} ${f(LY + 356 * Math.SQRT1_2 - 20 * Math.SQRT1_2)}`, 'fill="none" stroke="#FFFFFF" stroke-opacity=".32" stroke-width="10" stroke-linecap="round"') +
    glass +
    p(ringLens, EO + 'fill="url(#rf)"') +
    p(circ(LX, LY, LR), line('#0B1220', '.45', 6)) + p(circ(LX, LY, AR - 2), line('#0B1220', '.22', 4)) + p(circ(LX, LY, 189), line('#FFFFFF', '.6', 6)),
});

for (const [n, s] of Object.entries({ 'preferences-system.svg': settings, 'multimedia-photo-viewer.svg': preview })) {
  fs.writeFileSync(path.join(OUT, n), s);
  console.log('escrito', path.relative(path.resolve(ROOT, '..'), path.join(OUT, n)));
}
