#!/usr/bin/env node
// Carpetas de color (src/color/places) con el símbolo grabado en relieve (SPEC §4): hueco azul oscuro con
// sombra interior arriba y filo de luz abajo. La geometría del símbolo está aquí; las variantes @16 no cambian.
//   node scripts/authoring/folder-relief.mjs   (después: npm run check y copiar dist/svg/<nombre>.svg a shell/assets/icons)
import fs from 'node:fs';
import path from 'node:path';
import { ROOT } from '../lib/spec.mjs';
import { movePath } from '../lib/dock.mjs';
import { f } from '../lib/geom.mjs';

const circ = (x, y, r) => `M${f(x - r)} ${y}a${r} ${r} 0 1 1 ${f(2 * r)} 0a${r} ${r} 0 1 1 ${f(-2 * r)} 0z`;
const box = (x, y, w, h, r) => `M${x + r} ${y}h${w - 2 * r}a${r} ${r} 0 0 1 ${r} ${r}v${h - 2 * r}a${r} ${r} 0 0 1 ${-r} ${r}h${-(w - 2 * r)}a${r} ${r} 0 0 1 ${-r} ${-r}v${-(h - 2 * r)}a${r} ${r} 0 0 1 ${r} ${-r}z`;
// [trazos, rellenos] en 48×48, centrados en la cara delantera (24, 28.75)
const GLYPH = {
  folder: null,
  'folder-documents': ['M20 21h5.5l4 4v10a1.5 1.5 0 0 1-1.5 1.5h-8a1.5 1.5 0 0 1-1.5-1.5V22.5A1.5 1.5 0 0 1 20 21z', ''],
  'folder-download': ['M24 21v10M19.5 26.75l4.5 4.5 4.5-4.5M19 36h10', ''],
  'folder-pictures': [box(15.5, 21, 17, 15.5, 3) + 'M17 34l4.75-5 3.5 3.5 2-2 4 4', circ(27.5, 25.75, 1.6)],
  'folder-music': ['M21.5 33.5V23.2l8-2v10.3', circ(19.25, 33.75, 3.2) + circ(27.25, 31.75, 3.2)],
  'folder-videos': [box(14.75, 21.5, 18.5, 14.5, 3), 'M22 25.5v6.5l5.4-3.25z'],
  'folder-remote': [circ(24, 28.75, 8) + 'M16 28.75h16M24 20.75c-4.4 4.4-4.4 11.6 0 16M24 20.75c4.4 4.4 4.4 11.6 0 16', ''],
  'folder-cloud': ['M19.75 34.5a4 4 0 0 1-.4-8 5.5 5.5 0 0 1 10.6 1.3 3.4 3.4 0 0 1-.45 6.7z', ''],
  'user-desktop': [box(15, 21, 18, 11.5, 2.5) + 'M20.5 36.5h7', ''],
  'user-home': [circ(24, 24.25, 3.25) + 'M17.25 36.25v-.5a5 5 0 0 1 5-5h3.5a5 5 0 0 1 5 5v.5', ''],
};
const st = (o, c, a) => `<stop offset="${o}" stop-color="${c}"${a !== undefined ? ` stop-opacity="${a}"` : ''}/>`;
const lg = (id, y1, y2, ...s) => `<linearGradient id="${id}" x1="24" y1="${y1}" x2="24" y2="${y2}" gradientUnits="userSpaceOnUse">${s.join('')}</linearGradient>`;
const BACK = 'M5 12a3 3 0 0 1 3-3h8.6a3 3 0 0 1 2.3 1.1L21.5 13H40a3 3 0 0 1 3 3v22a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3z';
const FRONT = 'M5 19.5a3 3 0 0 1 3-3h32a3 3 0 0 1 3 3V38a3 3 0 0 1-3 3H8a3 3 0 0 1-3-3z';

function engraved([line, fill]) {
  const layer = (dy, color, w, o) => {
    const c = (d, a) => (d ? `<path d="${movePath(d, 1, 0, dy)}" ${a}/>` : '');
    return `<g${o ? ` opacity="${o}"` : ''}>` + c(line, `fill="none" stroke="${color}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"`) + c(fill, `fill="${color}"`) + `</g>`;
  };
  return layer(0.8, '#FFFFFF', 2.4, '.55') + layer(0, '#1565D0', 2.4) + layer(0.45, '#1E7BF0', 1.9);
}

for (const [name, g] of Object.entries(GLYPH)) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><defs>` +
    lg('b', 9, 30, st(0, '#3B9BFF'), st(1, '#1E7BF0')) + lg('f', 16.5, 41, st(0, '#7CC0FF'), st(1, '#3B9BFF')) +
    lg('s', 32, 41, st(0, '#1565D0', '0'), st(1, '#1565D0', '.22')) +
    lg('e', 16.5, 41, st(0, '#FFFFFF', '.8'), st(0.12, '#FFFFFF', '.3'), st(0.6, '#FFFFFF', '.1'), st(1, '#1565D0', '.4')) + `</defs>` +
    `<ellipse cx="24" cy="41.8" rx="18.5" ry="2" fill="#000000" opacity=".07"/><ellipse cx="24" cy="41.4" rx="17.5" ry="1.4" fill="#000000" opacity=".12"/>` +
    `<path d="${BACK}" fill="url(#b)"/>` +
    // luz de la pestaña y sombra que la cara delantera deja en el fondo
    `<path d="M5.5 12A2.5 2.5 0 0 1 8 9.5h8.6a2.5 2.5 0 0 1 1.9.9l2.75 3.1H40a2.5 2.5 0 0 1 2.5 2.5" fill="none" stroke="#FFFFFF" stroke-opacity=".4" stroke-width="1"/>` +
    `<path d="${movePath(FRONT, 1, 0, -0.7)}" fill="#1565D0" fill-opacity=".45"/>` +
    `<path d="${FRONT}" fill="url(#f)"/><path d="${FRONT}" fill="url(#s)"/>` +
    `<path d="M5.5 19.5a2.5 2.5 0 0 1 2.5-2.5h32a2.5 2.5 0 0 1 2.5 2.5V38a2.5 2.5 0 0 1-2.5 2.5H8A2.5 2.5 0 0 1 5.5 38z" fill="none" stroke="url(#e)" stroke-width="1"/>` +
    (g ? engraved(g) : '') + `</svg>\n`;
  fs.writeFileSync(path.join(ROOT, 'src', 'color', 'places', name + '.svg'), svg);
  console.log('escrito', name);
}
