#!/usr/bin/env node
// Fotos, Copias de seguridad, Contraseñas, Cámara, Correo, Contactos, Tiempo de uso y opencode (SPEC §7.14).
// Un símbolo grande de vidrio por loseta, trazado a mano y propio de BC. Un solo dibujo para los dos sitios:
//   · Dock:    shell/assets/apps/<nombre>.svg (loseta de §7.8 con el volumen de §7.10)
//   · Tema BC: icons/src/app/apps/<nombre>{,@32,@16}.svg (cuerpo de §7.1; @32 y @16 simplificados)
// Sin filtros, máscaras, recortes, transform ni imágenes.
//   node scripts/authoring/dock-apps.mjs
import fs from 'node:fs';
import path from 'node:path';
import { f } from '../lib/geom.mjs';
import { ROOT } from '../lib/spec.mjs';
import { tile, lg, rg, st } from '../lib/dock.mjs';
import { W, K, C, p, blk, wht, line, drop, fillet, oval, app, small, allow } from '../lib/appkit.mjs';

const DOCK = path.resolve(ROOT, '..', 'shell', 'assets', 'apps');
const APPS = path.join(ROOT, 'src', 'app', 'apps');
const dock = {}, src = {};
const NIGHT = '#0B1220', INK = '#1B2742', DUSK = '#3A4660';

const rr = (x, y, w, h, r) => fillet([[x, y, r], [x + w, y, r], [x + w, y + h, r], [x, y + h, r]]);
const disc = (x, y, r) => oval(x, y, r, r);
const rad = (d) => (d * Math.PI) / 180;
const polar = (cx, cy, r, a) => [cx + r * Math.sin(rad(a)), cy - r * Math.cos(rad(a))]; // 0° = arriba, horario
const xy = ([x, y]) => `${f(x)} ${f(y)}`;
/** Tramo abierto con esquinas redondeadas: pts = [[x, y, radio], …]; el primero y el último van sin redondear. */
function tramo(pts) {
  let d = '';
  pts.forEach(([x, y, r], i) => {
    if (i === 0 || i === pts.length - 1) { d += `L${f(x)} ${f(y)}`; return; }
    const u = (q) => { const l = Math.hypot(q[0] - x, q[1] - y); return [(q[0] - x) / l, (q[1] - y) / l]; };
    const a = u(pts[i - 1]), b = u(pts[i + 1]), t = r / Math.tan(Math.acos(a[0] * b[0] + a[1] * b[1]) / 2);
    d += `L${f(x + a[0] * t)} ${f(y + a[1] * t)}A${r} ${r} 0 0 ${a[0] * b[1] - a[1] * b[0] < 0 ? 1 : 0} ${f(x + b[0] * t)} ${f(y + b[1] * t)}`;
  });
  return d;
}
/** Gira un path absoluto (M L C Q A z) alrededor de (cx, cy) y luego lo desplaza. */
function girar(d, deg, cx, cy, tx = 0, ty = 0) {
  const c = Math.cos(rad(deg)), s = Math.sin(rad(deg));
  const g = (x, y) => `${f(cx + tx + (x - cx) * c - (y - cy) * s)} ${f(cy + ty + (x - cx) * s + (y - cy) * c)}`;
  return d.replace(/([MLCQAz])([^MLCQAz]*)/g, (_, o, b) => {
    const v = (b.match(/-?\d+(?:\.\d+)?/g) || []).map(Number);
    if (o === 'z') return 'z';
    if (o === 'A') { let out = ''; for (let i = 0; i < v.length; i += 7) out += `A${v[i]} ${v[i + 1]} ${v[i + 2]} ${v[i + 3]} ${v[i + 4]} ${g(v[i + 5], v[i + 6])}`; return out; }
    const out = []; for (let i = 0; i < v.length; i += 2) out.push(g(v[i], v[i + 1])); return o + out.join(' ');
  });
}

// ---------- vidrio (SPEC §7.14): sombra corta, cuerpo que se aclara hacia abajo y canto luminoso ----------
const EO = ' fill-rule="evenodd"';
/** Sombra corta y nítida, como la de Música: baja 22 y se va 8 a la derecha. */
const sombra = (d, o = '.12', y = 22) => p(drop(d, y + 10, 6), blk('.04') + EO) + p(drop(d, y, 8), blk(o) + EO);
/** Pieza de vidrio: relleno `fill` y canto blanco de 6. */
const vidrio = (d, fill, canto = '.85') => p(d, `fill="${fill}"` + EO) + p(d, line(W, 6, canto));

/** Publica el dibujo completo en los dos sitios y las variantes pequeñas en el tema (g32 en medidas del Dock; s32 y s16, ya en las del tema). */
function publica(nombre, { par: [top, bottom], tono = 'color', light = false, cima = top, defs, glyph, g32, s32 = small(g32), s16 }) {
  dock[nombre] = tile({ tone: tono, bg: [st(0, cima), st(1, bottom)], defs, glyph });
  src[nombre] = allow(app({ top, bottom, light, defs: small(defs), glyph: small(glyph) }), 'canto luminoso del vidrio');
  src[nombre + '@32'] = app({ top, bottom, light, shadows: false, glyph: s32 });
  src[nombre + '@16'] = app({ top, bottom, light, shadows: false, glyph: s16 });
}

// ================= Fotos: diafragma de láminas de color =================
{
  const N = 6, R = 312, r0 = 84, Q = 300, SOL = 26;
  const col = [['#FF8D85', '#FF5F57'], ['#FFCB72', '#FFB340'], ['#62E487', '#30D158'], ['#67D3FF', '#1A8CF2'], ['#B49CFF', '#6B4FE0'], ['#FF8FC2', '#D6336C']];
  // canto de una lámina: arco de radio Q que nace tangente al hueco (r0) y sale hasta el borde (R)
  const sale = (() => { // ángulo recorrido hasta el borde
    // centro del arco: sobre el radio del punto de tangencia, a (Q - r0) al otro lado del centro
    const d = Q - r0, c = (R * R - Q * Q + d * d) / (2 * d); // proyección sobre el eje opuesto
    return 180 - (Math.acos(c / R) * 180) / Math.PI;
  })();
  const T = (a) => polar(C, C, r0, a), B = (a) => polar(C, C, R, a + sale);
  const lamina = (a, b, big = 0) => `M${xy(T(a))}A${Q} ${Q} 0 0 1 ${xy(B(a))}A${R} ${R} 0 ${big} 1 ${xy(B(b))}A${Q} ${Q} 0 0 0 ${xy(T(b))}A${r0} ${r0} 0 0 0 ${xy(T(a))}z`;
  /** Esquina exterior redondeada (radio q) de la lámina que empieza en `a`: puntos de tangencia con el canto y con el borde. */
  const esquina = (a, q = 120, RR = R) => {
    const O = [C, C], D = polar(C, C, r0 - Q, a), d = Q - r0, r1 = RR - q, r2 = Q - q; // círculos concéntricos con borde y canto
    const u = [(D[0] - C) / d, (D[1] - C) / d], m = (r1 * r1 - r2 * r2 + d * d) / (2 * d), h = Math.sqrt(r1 * r1 - m * m);
    const c = [C + u[0] * m + u[1] * h, C + u[1] * m - u[0] * h], b = B(a);
    const c2 = [C + u[0] * m - u[1] * h, C + u[1] * m + u[0] * h], z = Math.hypot(c[0] - b[0], c[1] - b[1]) < Math.hypot(c2[0] - b[0], c2[1] - b[1]) ? c : c2;
    const hacia = (o, rr2) => { const l = Math.hypot(z[0] - o[0], z[1] - o[1]); return [o[0] + ((z[0] - o[0]) * rr2) / l, o[1] + ((z[1] - o[1]) * rr2) / l]; };
    return { q, enCanto: hacia(D, Q), enBorde: hacia(O, RR) };
  };
  const canto = (a) => { const e = esquina(a, 120, R - 5); return `M${xy(T(a))}A${Q} ${Q} 0 0 1 ${xy(e.enCanto)}A${e.q} ${e.q} 0 0 1 ${xy(e.enBorde)}`; };
  const hueco = (a) => { const e = esquina(a); return `M${xy(e.enCanto)}A${Q} ${Q} 0 0 1 ${xy(B(a))}A${R} ${R} 0 0 1 ${xy(e.enBorde)}A${e.q} ${e.q} 0 0 0 ${xy(e.enCanto)}z`; };
  const P = 360 / N, ang = Array.from({ length: N }, (_, i) => i * P - 60);
  const defs = col.map(([a, b], i) => { const [x1, y1] = polar(C, C, r0, ang[i] + sale), [x2, y2] = polar(C, C, R, ang[i] + sale + P / 2); return lg('p' + i, f(x1), f(y1), f(x2), f(y2), st(0, b), st(1, a)); }).join('');
  const anillo = disc(C, C, R) + disc(C, C, r0);
  const glyph = sombra(anillo, '.1', 18) +
    ang.map((a, i) => p(lamina(a, a + P), `fill="url(#p${i})"`)).join('') +
    // cada lámina asoma, translúcida, por debajo de la siguiente
    ang.map((a, i) => p(lamina(a, a + SOL), `fill="${col[(i + N - 1) % N][1]}" fill-opacity=".5"`)).join('') +
    ang.map((a, i) => p(hueco(a), `fill="${col[(i + N - 1) % N][0]}"`)).join('') +
    ang.map((a) => p(canto(a), line(W, 8, '.85'))).join('') + p(disc(C, C, R - 3), line(W, 6, '.55')) + p(disc(C, C, r0), line(W, 6, '.6'));
  const plano = ang.map((a, i) => p(lamina(a, a + P + 0.6), `fill="${col[i][1]}"`)).join('') + ang.map((a, i) => p(hueco(a), `fill="${col[(i + N - 1) % N][1]}"`)).join('');
  publica('bc-photos', { par: ['#F5F5F7', '#E4E9F2'], cima: W, tono: 'paper', light: true, defs, glyph, g32: plano, s16: small(plano) });
}

// ================= Correo: sobre cerrado con la solapa de vidrio =================
{
  const [x0, x1, y0, y1, r] = [192, 832, 298, 734, 92];
  const sobre = rr(x0, y0, x1 - x0, y1 - y0, r);
  // solapa en uve abierta de punta muy redonda; comparte las esquinas superiores del sobre
  const tapa = fillet([[x0, y0, r], [x1, y0, r], [x1, y0 + 130, 36], [C, y0 + 336, 104], [x0, y0 + 130, 36]]);
  const defs = lg('m1', C, y0, C, y1, st(0, W, '.7'), st(1, W, '.86')) + lg('m2', C, y0, C, y0 + 316, st(0, W), st(1, W, '.9'));
  const glyph = sombra(sobre) + vidrio(sobre, 'url(#m1)') + p(drop(tapa, 26), 'fill="#1B6FF0" fill-opacity=".1"') + p(drop(tapa, 14), 'fill="#1B6FF0" fill-opacity=".22"') + vidrio(tapa, 'url(#m2)', '.95');
  publica('bc-mail', { par: ['#5CB0FF', '#1B6FF0'], defs, glyph,
    g32: p(sobre, `fill="${W}"`) + p('M' + tramo([[x0 + 74, y0 + 112], [C, y0 + 318, 90], [x1 - 74, y0 + 112]]).slice(1), line('#1B6FF0', 62)),
    s16: p(rr(192, 256, 640, 512, 96), `fill="${W}"`) + p('M272 368L452 532Q512 584 572 532L752 368', line('#1B6FF0', 88)) });
}

// ================= Cámara: cuerpo oscuro y objetivo grande =================
{
  const cuerpo = fillet([[186, 344, 100], [352, 344, 46], [402, 258, 52], [622, 258, 52], [672, 344, 46], [838, 344, 100], [838, 764, 112], [186, 764, 112]]);
  const [ox, oy] = [C, 548];
  const defs =
    lg('c1', C, 258, C, 764, st(0, '#5E6A80'), st(0.4, DUSK), st(1, NIGHT)) +
    lg('c2', C, oy - 184, C, oy + 184, st(0, W, '.42'), st(1, W, '.1')) +
    rg('c3', ox - 34, oy - 46, 190, st(0, '#67D3FF'), st(0.42, '#2F7BFF'), st(0.8, '#3A45C4'), st(1, INK)) +
    lg('c4', C, oy - 100, C, oy + 20, st(0, W, '.7'), st(1, W, '.04'));
  const luna = `M${ox - 101} ${oy - 14}A102 102 0 0 1 ${ox + 101} ${oy - 14}A150 150 0 0 0 ${ox - 101} ${oy - 14}z`;
  const glyph = sombra(cuerpo, '.14') + vidrio(cuerpo, 'url(#c1)', '.34') +
    p(disc(ox, oy, 184), 'fill="url(#c2)"') + p(disc(ox, oy, 184), line(W, 6, '.6')) + p(disc(ox, oy, 140), `fill="${NIGHT}"`) +
    p(disc(ox, oy, 120), 'fill="url(#c3)"') + p(luna, 'fill="url(#c4)"');
  publica('bc-camera', { par: ['#F5F5F7', '#C3CCDB'], tono: 'paper', light: true, defs, glyph,
    g32: p(cuerpo, `fill="${INK}"`) + p(disc(ox, oy, 172), `fill="${W}"`) + p(disc(ox, oy, 112), 'fill="#2F7BFF"'),
    s16: p(fillet([[192, 320, 72], [336, 320, 10], [368, 240, 32], [656, 240, 32], [688, 320, 10], [832, 320, 72], [832, 768, 80], [192, 768, 80]]), `fill="${INK}"`) + p(disc(C, 544, 144), `fill="${W}"`) });
}

// ================= Contactos: persona de vidrio y pestañas de agenda =================
{
  const X = 478, cabeza = disc(X, 372, 146);
  const torso = `M${X - 282} 764C${X - 282} 590 ${X - 160} 484 ${X} 484C${X + 160} 484 ${X + 282} 590 ${X + 282} 764Q${X + 282} 820 ${X + 226} 820L${X - 226} 820Q${X - 282} 820 ${X - 282} 764z`;
  // tres pestañas que salen del canto derecho de la loseta (lado recto: de 320 a 704)
  const pest = [[300, '#FFB340'], [452, '#F29A1F'], [604, '#EB5B1E']].map(([y, c]) => [`M960 ${y}L904 ${y}A40 40 0 0 0 864 ${y + 40}L864 ${y + 80}A40 40 0 0 0 904 ${y + 120}L960 ${y + 120}z`, c]);
  const defs = lg('t1', C, 484, C, 820, st(0, '#F29A1F'), st(1, '#EB5B1E')) + lg('t2', C, 226, C, 518, st(0, '#FFCB72'), st(1, '#FFB340', '.72'));
  const glyph = pest.map(([d, c]) => p(d, `fill="${c}" fill-opacity=".8"`)).join('') + sombra(torso, '.1') + vidrio(torso, 'url(#t1)', '.75') + sombra(cabeza, '.1') + vidrio(cabeza, 'url(#t2)', '.9');
  publica('bc-contacts', { par: ['#FFF1D6', '#F2CF96'], tono: 'paper', light: true, defs, glyph,
    g32: pest.map(([d, c]) => p(d, `fill="${c}"`)).join('') + p(torso, 'fill="#EB5B1E"') + p(cabeza, 'fill="#FFB340"'),
    s16: p('M224 768A288 240 0 0 1 800 768z', 'fill="#EB5B1E"') + p(disc(C, 384, 128), 'fill="#F29A1F"') });
}

// ================= Contraseñas: una llave grande de vidrio =================
{
  /** Llave vertical con el ojo en (0,0): cabeza R, cuello con encuentro redondeado q, asta 2w y uno o dos dientes a la derecha. */
  const llave = ({ R, w, L, q, t1, t2, rt }) => {
    const y = Math.sqrt((R + q) ** 2 - (w + q) ** 2), k = R / (R + q); // centro del encuentro y punto de tangencia
    const [jx, jy] = [(w + q) * k, y * k];
    return `M${f(jx)} ${f(jy)}A${q} ${q} 0 0 0 ${w} ${f(y)}` +
      tramo([[w, y], [w, t1[0], 14], [t1[2], t1[0], rt], [t1[2], t1[1], rt], [w, t1[1], 14], ...(t2 ? [[w, t2[0], 14], [t2[2], t2[0], rt], [t2[2], t2[1], rt], [w, t2[1], 14]] : []), [w, L, w - 4], [-w, L, w - 4], [-w, y]]).replace(/^L[^LA]*/, '') +
      `A${q} ${q} 0 0 0 ${f(-jx)} ${f(jy)}A${R} ${R} 0 1 1 ${f(jx)} ${f(jy)}z`;
  };
  const LL = llave({ R: 168, w: 48, L: 568, q: 40, t1: [282, 366, 160], t2: [418, 502, 132], rt: 22 });
  const G = 45, TX = 653, TY = 371;
  const cuerpo = girar(LL, G, 0, 0, TX, TY), ojo = girar(disc(0, -52, 56), G, 0, 0, TX, TY);
  const defs = lg('k1', C, 210, C, 800, st(0, W), st(0.45, W, '.96'), st(1, W, '.6'));
  const glyph = sombra(cuerpo + ojo) + vidrio(cuerpo + ojo, 'url(#k1)');
  const L16 = llave({ R: 192, w: 60, L: 548, q: 16, t1: [340, 452, 200], rt: 12 });
  publica('bc-passwords', { par: ['#B4BDCC', '#5E6A80'], defs, glyph,
    g32: p(cuerpo + ojo, `fill="${W}"` + EO),
    s16: p(girar(L16, G, 0, 0, 640, 384) + girar(disc(0, -20, 76), G, 0, 0, 640, 384), `fill="${W}"` + EO) });
}

// ================= Copias de seguridad: reloj con flecha que gira hacia atrás =================
{
  /** Aro abierto con punta de flecha hacia atrás: extremo redondo en `a1`; la punta nace en `a0` y avanza `av` grados. */
  const flecha = (r, h, a0, a1, b, av) => {
    const E = (q, a = a0) => polar(C, C, q, a);
    return `M${xy(E(r - h, a1))}A${h} ${h} 0 0 0 ${xy(E(r + h, a1))}A${r + h} ${r + h} 0 1 0 ${xy(E(r + h))}` +
      tramo([E(r + h), [...E(r + b), 24], [...E(r + 10, a0 - av), 26], [...E(r - b), 24], E(r - h)]).replace(/^L[^LA]*/, '') + `A${r - h} ${r - h} 0 1 1 ${xy(E(r - h, a1))}z`;
  };
  const F = flecha(256, 42, 324, 250, 112, 40);
  const esfera = disc(C, C, 190);
  const agujas = 'M512 384V520L604 574';
  const defs = lg('b1', C, 200, C, 830, st(0, W), st(0.5, W, '.96'), st(1, W, '.62')) + lg('b2', C, 322, C, 702, st(0, W, '.3'), st(1, W, '.12'));
  const glyph = p(esfera, 'fill="url(#b2)"') + p(esfera, line(W, 5, '.4')) + sombra(F) + vidrio(F, 'url(#b1)') + p(drop(agujas, 18, 6), line(K, 60, '.12')) + p(agujas, line(W, 60));
  publica('bc-backup', { par: ['#4FD8D8', '#0B8A94'], defs, glyph, g32: p(F, `fill="${W}"`) + p(agujas, line(W, 64)), s16: small(p(flecha(262, 46, 326, 236, 128, 46), `fill="${W}"`)) + p('M448 384L512 384L512 512L640 512L640 576L448 576z', `fill="${W}"`) });
}

// ================= Tiempo de uso: reloj de arena =================
{
  const tapaA = rr(292, 196, 440, 84, 42), tapaB = rr(292, 744, 440, 84, 42);
  const panza = 'M344 262L344 332C344 432 462 448 462 512C462 576 344 592 344 692L344 762L680 762L680 692C680 592 562 576 562 512C562 448 680 432 680 332L680 262z';
  const arenaB = 'M384 744L384 722C384 640 440 604 512 604C584 604 640 640 640 722L640 744z';
  const arenaA = 'M396 372L628 372C612 424 540 440 526 494Q512 514 498 494C484 440 412 424 396 372z';
  const defs = lg('u1', C, 262, C, 762, st(0, W, '.42'), st(1, W, '.24')) + lg('u2', C, 196, C, 280, st(0, W), st(1, W, '.94')) + lg('u3', C, 604, C, 744, st(0, W), st(1, W, '.8'));
  const glyph = sombra(tapaB) + sombra(panza, '.08') + vidrio(panza, 'url(#u1)', '.8') + p(arenaA, `fill="${W}" fill-opacity=".92"`) + p(arenaB, 'fill="url(#u3)"') + vidrio(tapaA, 'url(#u2)') + vidrio(tapaB, 'url(#u2)');
  publica('bc-screentime', { par: ['#B49CFF', '#6B4FE0'], defs, glyph,
    g32: p(panza, wht('.45')) + p(arenaA, `fill="${W}"`) + p(arenaB, `fill="${W}"`) + p(tapaA + tapaB, `fill="${W}"`),
    s16: p('M320 192L704 192L704 256L640 256L640 352L544 512L640 672L640 768L704 768L704 832L320 832L320 768L384 768L384 672L480 512L384 352L384 256L320 256z', `fill="${W}"`) });
}

// ================= opencode: llaves de vidrio y cursor de bloque encendido =================
{
  /** Llave de apertura de grosor 2h: asta en `xs`, brazos hasta `xa`, esquinas de radio r; nariz más fina (2n) que nace con curva m; por dentro, vientre q y seno g. */
  const llave = ({ xs, xa, alto, h, r, n, m, q, g }) => {
    const y0 = C - alto / 2 + h, y1 = C + alto / 2 - h, xq = xs - q, xn = xs - h - m;
    const xc = xq + Math.sqrt((q + h + g) ** 2 - q ** 2), k = (q + h) / (q + h + g); // centro del seno y puntos de tangencia
    const px = xq + (xc - xq) * k, py = q - q * k;
    return `M${xa} ${y0 - h}L${xs + r} ${y0 - h}A${r + h} ${r + h} 0 0 0 ${xs - h} ${y0 + r}L${xs - h} ${C - n - m}A${m} ${m} 0 0 1 ${xn} ${C - n}` +
      `A${n} ${n} 0 0 0 ${xn} ${C + n}A${m} ${m} 0 0 1 ${xs - h} ${C + n + m}L${xs - h} ${y1 - r}A${r + h} ${r + h} 0 0 0 ${xs + r} ${y1 + h}L${xa} ${y1 + h}` +
      `A${h} ${h} 0 0 0 ${xa} ${y1 - h}L${xs + r} ${y1 - h}A${r - h} ${r - h} 0 0 1 ${xs + h} ${y1 - r}L${xs + h} ${C + q}A${q + h} ${q + h} 0 0 0 ${f(px)} ${f(C + py)}` +
      `A${g} ${g} 0 0 1 ${f(px)} ${f(C - py)}A${q + h} ${q + h} 0 0 0 ${xs + h} ${C - q}L${xs + h} ${y0 + r}A${r - h} ${r - h} 0 0 1 ${xs + r} ${y0 + h}L${xa} ${y0 + h}A${h} ${h} 0 0 0 ${xa} ${y0 - h}z`;
  };
  /** La misma pieza reflejada respecto al eje x = 512 (invierte el sentido de los arcos). */
  const espejo = (d) => d.replace(/([MLA])([^MLAz]*)/g, (_, o, b) => {
    const v = b.trim().split(/\s+/).map(Number);
    return o === 'A' ? `A${v[0]} ${v[1]} 0 ${v[3]} ${1 - v[4]} ${f(1024 - v[5])} ${v[6]}` : `${o}${f(1024 - v[0])} ${v[1]}`;
  });
  const par = (o) => { const d = llave(o); return d + espejo(d); };
  const llaves = par({ xs: 326, xa: 408, alto: 560, h: 43, r: 82, n: 32, m: 56, q: 90, g: 44 });
  const cursor = rr(446, 368, 132, 288, 38);
  const defs = lg('o1', C, 232, C, 792, st(0, W), st(0.45, W, '.96'), st(1, W, '.74')) + lg('o2', C, 368, C, 656, st(0, '#FFD27D'), st(0.42, '#FFB340'), st(1, '#EB5B1E')) +
    rg('o3', C, C, 340, st(0, '#F29A1F', '.5'), st(0.3, '#EB5B1E', '.24'), st(0.65, '#EB5B1E', '.07'), st(1, '#EB5B1E', '0')) + rg('o4', C, C, 250, st(0.4, '#FFB340', '.36'), st(1, '#FFB340', '0')) + rg('o5', C, 456, 150, st(0, '#FFF1D6', '.65'), st(1, '#FFF1D6', '0'));
  const glyph = p(disc(C, C, 340), 'fill="url(#o3)"') + sombra(llaves, '.3') + vidrio(llaves, 'url(#o1)', '.8') + p(llaves, 'fill="url(#o4)"') + sombra(cursor, '.18') + p(cursor, 'fill="url(#o2)"') + p(cursor, 'fill="url(#o5)"') + p(cursor, line('#FFD27D', 6, '.9'));
  const L32 = 'M384 256L336 256A80 80 0 0 0 256 336L256 448A32 32 0 0 1 224 480A32 32 0 0 0 224 544A32 32 0 0 1 256 576L256 688A80 80 0 0 0 336 768L384 768A32 32 0 0 0 384 704L336 704A16 16 0 0 1 320 688L320 336A16 16 0 0 1 336 320L384 320A32 32 0 0 0 384 256z';
  const L16 = 'M384 256L320 256L256 320L256 448L192 448L192 576L256 576L256 704L320 768L384 768L384 704L320 704L320 320L384 320z';
  publica('bc-opencode', { par: ['#2B2D34', '#07080A'], tono: 'dark', defs, glyph,
    s32: p(L32 + espejo(L32), `fill="${W}"`) + p(rr(448, 384, 128, 256, 28), 'fill="#FFB340"'),
    s16: p(L16 + espejo(L16), `fill="${W}"`) + p('M448 384L576 384L576 640L448 640z', 'fill="#FFB340"') });
}

const write = (dir, set) => { for (const [n, s] of Object.entries(set)) { fs.writeFileSync(path.join(dir, n + '.svg'), s); console.log('escrito', n); } };
write(process.env.BC_PRUEBA || DOCK, dock);
write(process.env.BC_PRUEBA_SRC || APPS, src);
