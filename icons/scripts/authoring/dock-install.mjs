#!/usr/bin/env node
// Tienda (gnome-software) e Instalador (bc-installer), SPEC §7.12. Dibujo propio de BC, escrito a mano:
//   · Dock:    shell/assets/apps/<nombre>.svg (loseta de §7.8 con el volumen de §7.10)
//   · Tema BC: icons/src/app/apps/<nombre>{,@32,@16}.svg (cuerpo de §7.1; @32 y @16 simplificados)
// Sin filtros, máscaras, recortes, transform ni imágenes.
//   node scripts/authoring/dock-install.mjs
import fs from 'node:fs';
import path from 'node:path';
import { ROOT } from '../lib/spec.mjs';
import { tile, lg, st } from '../lib/dock.mjs';
import { W, K, C, p, blk, line, drop, fillet, oval, app, small, allow, soft } from '../lib/appkit.mjs';

const DOCK = path.resolve(ROOT, '..', 'shell', 'assets', 'apps');
const APPS = path.join(ROOT, 'src', 'app', 'apps');
const dock = {}, src = {};

// ================= Tienda: bolsa de papel con asas de cordón y flecha de descarga grabada =================
const TEAL = ['#5BE0C8', '#16A085'];
{
  const face = fillet([[290, 396, 24], [734, 396, 24], [766, 824, 64], [258, 824, 64]]);
  const back = fillet([[316, 362, 22], [708, 362, 22], [724, 470, 10], [300, 470, 10]]);
  const cord = (dy = 0) => `M406 ${474 + dy}V${314 + dy}A106 106 0 0 1 618 ${314 + dy}V${474 + dy}`;
  const arrow = (dy = 0) => `M512 ${548 + dy}V${724 + dy}M420 ${636 + dy}L512 ${728 + dy}L604 ${636 + dy}`;
  const defs =
    lg('f1', C, 396, C, 824, st(0, W), st(0.5, '#F5F5F7'), st(1, '#C3CCDB')) +
    lg('f2', C, 362, C, 396, st(0, '#C3CCDB'), st(1, '#A7B3CC')) +
    lg('f3', C, 220, C, 474, st(0, W), st(0.6, W), st(1, '#E4E9F2')) +
    lg('f4', C, 526, C, 756, st(0, '#16A085'), st(1, '#5BE0C8')) +
    lg('f5', C, 396, C, 824, st(0, W), st(0.6, W, '0'), st(1, W, '.7'));
  const glyph =
    soft(face) + p(back, 'fill="url(#f2)"') +
    p(face, 'fill="url(#f1)"') + p(face, 'fill="none" stroke="url(#f5)" stroke-width="5"') +
    // ojales y cordón delantero, con su sombra sobre el papel
    `<circle cx="406" cy="474" r="27" fill="#A7B3CC"/><circle cx="618" cy="474" r="27" fill="#A7B3CC"/>` +
    p(cord(14), line(K, 38, '.05')) + p(cord(9), line(K, 36, '.07')) + p(cord(5), line(K, 35, '.1')) + p(cord(), line('url(#f3)', 34)) +
    // flecha hundida: filo claro abajo, pared en sombra y fondo
    p(arrow(6), line(W, 58)) + p(arrow(), line('#16A085', 58)) + p(arrow(), line(K, 58, '.24')) + p(arrow(5), line('url(#f4)', 50));
  dock['gnome-software'] = tile({ tone: 'color', bg: [st(0, TEAL[0]), st(1, TEAL[1])], defs, glyph });
  const base = { top: TEAL[0], bottom: TEAL[1] };
  src['gnome-software'] = allow(app({ ...base, defs: small(defs), glyph: small(glyph) }), 'cordón de la bolsa');
  // Que no se lea como un candado: asa a .7, boca más estrecha que la base y ojales. @32 conserva la flecha; @16, solo los ojales.
  const eyes = (x, y, r) => `<circle cx="${C - x}" cy="${y}" r="${r}" fill="#16A085"/><circle cx="${C + x}" cy="${y}" r="${r}" fill="#16A085"/>`;
  src['gnome-software@32'] = app({ ...base, shadows: false, glyph:
    p('M416 448V304A96 96 0 0 1 608 304V448', line(W, 56, '.7')) + p(fillet([[304, 384, 28], [720, 384, 28], [768, 816, 60], [256, 816, 60]]), `fill="${W}"`) +
    eyes(96, 448, 28) + p('M512 544V724M428 644L512 728L596 644', line('#16A085', 64)) });
  src['gnome-software@16'] = app({ ...base, shadows: false, glyph:
    p('M416 448V320A96 96 0 0 1 608 320V448', line(W, 80, '.7')) + p(fillet([[296, 384, 40], [728, 384, 40], [784, 816, 72], [240, 816, 72]]), `fill="${W}"`) +
    eyes(104, 472, 36) });
}

// ================= Instalador: disco interno plateado y flecha que entra en el plato =================
{
  const top = fillet([[306, 508, 40], [718, 508, 40], [820, 730, 40], [204, 730, 40]]);
  const slab = fillet([[306, 508, 40], [718, 508, 40], [820, 730, 60], [820, 838, 50], [204, 838, 50], [204, 730, 60]]);
  const well = fillet([[336, 530, 30], [688, 530, 30], [764, 702, 30], [260, 702, 30]]);
  const arrow = fillet([[454, 172, 32], [570, 172, 32], [570, 414, 20], [674, 414, 30], [512, 618, 28], [350, 414, 30], [454, 414, 20]]);
  const PX = 492, PY = 616;
  // brazo lector: cuña que gira en la esquina del hueco y apunta al plato
  const arm = 'M584 634C580 628 586 624 594 626L706 638C736 641 746 654 744 668C742 686 716 694 690 688C676 685 668 680 660 674Z';
  const defs =
    lg('d1', C, 508, C, 730, st(0, '#C3CCDB'), st(1, W)) +
    lg('d2', C, 716, C, 838, st(0, '#E4E9F2'), st(0.2, '#C3CCDB'), st(1, '#A7B3CC')) +
    lg('d3', C, 530, C, 702, st(0, '#0B1220'), st(1, '#3A4660')) +
    lg('d5', 290, 560, 690, 680, st(0, '#5E6A80'), st(0.22, '#C3CCDB'), st(0.42, '#5E6A80'), st(0.62, '#5E6A80'), st(0.82, '#C3CCDB'), st(1, '#5E6A80')) +
    lg('d6', 600, 620, 730, 690, st(0, W), st(1, '#C3CCDB')) +
    lg('d4', C, 172, C, 618, st(0, W), st(0.6, W), st(1, '#E4E9F2'));
  const glyph =
    soft(slab) + p(slab, 'fill="url(#d2)"') + p(top, 'fill="url(#d1)"') + p(top, line(W, 4, '.7')) +
    p(well, 'fill="url(#d3)"') +
    p(oval(PX, PY + 6, 196, 72), blk('.4')) + p(oval(PX, PY, 196, 72), 'fill="url(#d5)"') +
    p(oval(PX, PY, 160, 58), line(W, 3, '.25')) + p(oval(PX, PY, 124, 45), line(W, 3, '.25')) +
    // brazo lector
    p(drop(arm, 9), blk('.35')) + p(arm, 'fill="url(#d6)"') + p(oval(700, 667, 17, 11), 'fill="#5E6A80"') +
    soft(arrow, 6, 5, '.05') + p(arrow, 'fill="url(#d4)"') +
    `<circle cx="752" cy="786" r="14" fill="#30D158"/>` + p('M272 786H412', line('#5E6A80', 14, '.6'));
  const base = { top: '#5CB0FF', bottom: '#1B6FF0' };
  dock['bc-installer'] = tile({ tone: 'color', bg: [st(0, base.top), st(1, base.bottom)], defs, glyph });
  src['bc-installer'] = allow(app({ ...base, defs: small(defs), glyph: small(glyph) }), 'surcos del plato y ranura del disco');
  // @32: caja, hueco y flecha; @16: solo caja y flecha
  src['bc-installer@32'] = app({ ...base, shadows: false, glyph:
    p(fillet([[320, 512, 36], [704, 512, 36], [800, 712, 48], [800, 816, 48], [224, 816, 48], [224, 712, 48]]), 'fill="#C3CCDB"') +
    p(fillet([[320, 512, 36], [704, 512, 36], [800, 720, 36], [224, 720, 36]]), `fill="${W}"`) +
    p(fillet([[356, 544, 24], [668, 544, 24], [732, 688, 24], [292, 688, 24]]), 'fill="#1B2742"') +
    p(fillet([[448, 192, 32], [576, 192, 32], [576, 416, 12], [688, 416, 28], [512, 640, 24], [336, 416, 28], [448, 416, 12]]), `fill="${W}"`) });
  src['bc-installer@16'] = app({ ...base, shadows: false, glyph:
    p(fillet([[256, 640, 32], [768, 640, 32], [816, 832, 48], [208, 832, 48]]), 'fill="#E4E9F2"') +
    p(fillet([[256, 640, 32], [768, 640, 32], [784, 704, 16], [240, 704, 16]]), 'fill="#1B2742"') +
    p(fillet([[448, 192, 24], [576, 192, 24], [576, 384, 8], [720, 384, 24], [512, 640, 20], [304, 384, 24], [448, 384, 8]]), `fill="${W}"`) });
}

const write = (dir, set) => { for (const [n, svg] of Object.entries(set)) { fs.writeFileSync(path.join(dir, n + '.svg'), svg); console.log('escrito', n); } };
write(DOCK, dock);
write(APPS, src);
