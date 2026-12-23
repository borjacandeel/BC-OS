#!/usr/bin/env node
// Volumen común sobre los iconos del tema MacOS-Like (GPL-3.0) de shell/assets/apps (SPEC §7.10).
// No redibuja nada: quita los filtros (Qt ≥ 6.7 los pinta con dientes de sierra en piezas giradas y
// Qt 6.4 los ignora), cambia el canto desenfocado por aristas de degradado y añade luz, penumbra y
// sombra de contacto. Se puede ejecutar las veces que haga falta: sustituye sus propias capas (id «bc-vol-*»).
//   node scripts/authoring/dock-volume.mjs
import fs from 'node:fs';
import path from 'node:path';
import { ROOT, DOCK_VOLUME } from '../lib/spec.mjs';
import { movePath, volume } from '../lib/dock.mjs';

const OUT = path.resolve(ROOT, '..', 'shell', 'assets', 'apps');

// Silueta de la loseta del tema (lienzo 64) llevada a 1024.
const T64 = 'M20.26 4c-5.782 0-9.743 1.725-12.321 4.535C5.374 11.331 4 15.34 4 19.876v24.248c0 4.538 1.374 8.545 3.939 11.341C10.517 58.275 14.479 60 20.26 60h23.549c5.782 0 9.743-1.724 12.321-4.535C58.695 52.67 60 49.03 60 44.125V20.786c0-5.935-1.305-9.456-3.87-12.252C53.552 5.725 49.59 4 43.809 4H25.494z';
const T = movePath(T64, 16);
const theme = (w) => { const s = (896 - 2 * w) / 896; return movePath(T, s, 512 * (1 - s), 512 * (1 - s)); };
const round = (r) => (w) => { const a = 64 + w, b = 960 - w, q = r - w; return `M${a + q} ${a}H${b - q}A${q} ${q} 0 0 1 ${b} ${a + q}V${b - q}A${q} ${q} 0 0 1 ${b - q} ${b}H${a + q}A${q} ${q} 0 0 1 ${a} ${b - q}V${a + q}A${q} ${q} 0 0 1 ${a + q} ${a}z`; };

const isBody = (el) => /tahoe(Tile|Brand|Glass)/.test(el);

// ---------- retoques por icono (todo en 1024) ----------
// Latido del monitor: línea central del trazo, para un resplandor hecho con trazos anchos y transparentes.
const PULSE = movePath('M1.4 9.74C2 9.98 2.3 10.05 2.6 10.4C2.8 10.6 3 10.6 3.08 10.1C3.25 7.8 3.35 5 3.6 3.6Q3.72 3.1 3.82 3.7C4.1 6.5 4.25 10 4.55 12.6Q4.64 13.1 4.72 12.6C4.9 11.4 5.1 9.7 5.6 9.6C6.1 9.55 6.4 10.05 6.9 10.03C7.7 9.95 7.9 7.8 8.9 7.72C9.8 7.75 9.9 9.98 10.9 10C11.5 9.95 11.6 9.05 12.1 9.04C12.6 9.05 12.5 10.1 13.6 10.02', 1024 / 16.933);
const glow = [[70, '.05'], [46, '.07'], [26, '.1']].map(([w, o]) => `<path d="${PULSE}" fill="none" stroke="#5dcc93" stroke-opacity="${o}" stroke-width="${w}" stroke-linejoin="round"/>`).join('');
// Calculadora: sombra de apoyo del aparato y arista superior del cuerpo (288,176 448×672, r 64).
const rr = (x, y, w, h, r) => `M${x + r} ${y}H${x + w - r}A${r} ${r} 0 0 1 ${x + w} ${y + r}V${y + h - r}A${r} ${r} 0 0 1 ${x + w - r} ${y + h}H${x + r}A${r} ${r} 0 0 1 ${x} ${y + h - r}V${y + r}A${r} ${r} 0 0 1 ${x + r} ${y}z`;
const calcShadow = [[6, 8, '.16'], [14, 14, '.1'], [24, 22, '.07'], [36, 30, '.04']].map(([e, y, o]) => `<path d="${rr(288 - e, 176 - e + y, 448 + 2 * e, 672 + 2 * e, 64 + e)}" fill="#000" fill-opacity="${o}"/>`).join('');

const FIX = {
  'utilities-system-monitor': (s, k) => s.replace(/(<path fill="url\(#c\)" d="M3\.736 3\.059[^>]*?>)/, `<g id="bc-vol-glow" transform="scale(${k})">${glow}</g>$1`),
  'accessories-calculator': (s, k) => s
    .replace(/<rect width="7\.408" height="11\.112" x="4\.944" y="3\.043"[^>]*\/>/, '')
    .replace(/(<rect width="7\.408" height="11\.112" x="4\.762" y="2\.91")/, `<g id="bc-vol-body" transform="scale(${k})">${calcShadow}</g>$1`),
};

function process(name, { tone, metal = false, shape = 'theme' }) {
  const file = path.join(OUT, name + '.svg');
  let s = fs.readFileSync(file, 'utf8');
  const k = /viewBox="0 0 16\.933 16\.933"/.test(s) ? '.0165361' : '.0625';
  const own = shape === 'theme' ? theme : round(shape);

  // 1. fuera capas propias anteriores, cantos desenfocados, filtros y modos de fusión
  s = s.replace(/<defs id="bc-vol-defs">.*?<\/defs>/gs, '').replace(/<g id="bc-vol-[^>]*>.*?<\/g>/gs, '');
  const RIM = /<defs><linearGradient id="tahoeRimTL".*?<\/defs><g filter="url\(#tahoeRimBlur\)".*?<\/g>/s;
  s = s.replace(new RegExp(`<g transform="translate\\(0 0\\) scale\\(0\\.264578 0\\.264578\\)">${RIM.source}</g>`, 's'), '').replace(RIM, '');
  const ringPath = '<path[^>]*?d="M5\\.36 1\\.058[^"]*?zm0 \\.264[^"]*"[^>]*?/>';
  s = s.replace(new RegExp(`<g filter="[^"]*"[^>]*>\\s*(?:${ringPath}\\s*){2}</g>`, 'g'), '').replace(new RegExp(ringPath, 'g'), '');
  s = s.replace(/<filter\b.*?<\/filter>/gs, '').replace(/\s*filter="url\([^"]*\)"/g, '');
  s = s.replace(/mix-blend-mode:[a-z-]+;?/g, '').replace(/ style=""/g, '');
  if (FIX[name]) s = FIX[name](s, k);

  // 2. capas de volumen
  const v = volume(tone, own, { metal, p: 'bcv' });
  const g = (id, c) => (c ? `<g id="bc-vol-${id}" transform="scale(${k})">${c}</g>` : '');
  const els = [...s.matchAll(/<(?:path|rect)\b[^>]*?\/>/gs)];
  const bodies = els.filter((m) => isBody(m[0]));
  if (bodies.length) {
    // losetas de un solo cuerpo: la luz va justo encima de él y debajo del glifo
    const last = bodies.at(-1), first = bodies[0], end = last.index + last[0].length;
    // Firefox lleva dos rectángulos (fondo + vidrio): la sombra va antes del primero
    const start = name === 'firefox' ? els[els.indexOf(first) - 1].index : first.index;
    s = s.slice(0, start) + g('under', v.under) + s.slice(start, end) + g('over', v.over) + s.slice(end);
    s = s.replace(/<\/svg>\s*$/, g('rim', v.rim) + '</svg>');
  } else {
    // Notas y Recordatorios: cuerpo en dos piezas (papel + cabecera); la luz va encima de todo
    s = s.slice(0, els[0].index) + g('under', v.under) + s.slice(els[0].index);
    s = s.replace(/<\/svg>\s*$/, g('over', v.over) + g('rim', v.rim) + '</svg>');
  }
  s = s.replace(/<svg\b[^>]*>/, (m) => m + `<defs id="bc-vol-defs">${v.defs}</defs>`);
  fs.writeFileSync(file, s.trimEnd() + '\n');
  console.log('volumen', name, `(${tone}${metal ? ', metal' : ''})`);
}

for (const [name, o] of Object.entries(DOCK_VOLUME)) process(name, o);

// ---------- papelera del Dock (lienzo 64) ----------
// Vidrio con volumen: brillo en los costados y sombra de contacto. Los desenfoques del tema se sustituyen por degradados.
const BIN = 'M8.008 10A4 4 0 0 0 8 11l5 43c.32 2.752 3.23 5 6 5h26c2.77 0 5.68-2.248 6-5l5-43a4 4 0 0 0-.008-1h-.033q.04.245.041.5c0 2.493-3.002 4.5-6.732 4.5H14.733C11.003 15 8 12.993 8 10.5q0-.255.041-.5z';
const g64 = (id, x1, y1, x2, y2, stops) => `<linearGradient id="${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" gradientUnits="userSpaceOnUse">${stops.map(([o, c, a]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</linearGradient>`;
for (const name of ['user-trash', 'user-trash-full']) {
  const file = path.join(OUT, name + '.svg');
  let s = fs.readFileSync(file, 'utf8');
  s = s.replace(/<defs id="bc-vol-defs">.*?<\/defs>/gs, '').replace(/<g id="bc-vol-[^>]*>.*?<\/g>/gs, '');
  s = s.replace(/<path[^>]*filter="url\(#[cd]\)"[^>]*\/>/g, '').replace(/<filter\b.*?<\/filter>/gs, '').replace(/\s*filter="url\([^"]*\)"/g, '');
  const defs = `<defs id="bc-vol-defs">` +
    g64('bcts', 9, 40, 55, 40, [[0.04, '#fff', '.3'], [0.13, '#fff', '.06'], [0.24, '#fff', '.13'], [0.32, '#fff', 0], [0.8, '#fff', 0], [0.9, '#fff', '.05'], [0.97, '#fff', '.2']]) +
    g64('bctd', 32, 14, 32, 59, [[0, '#000', '.22'], [0.2, '#000', 0], [0.75, '#000', 0], [1, '#000', '.2']]) + `</defs>`;
  const under = `<g id="bc-vol-under">` + [[23, 2.6, '.05'], [21, 2, '.08'], [18.5, 1.4, '.14']].map(([rx, ry, o]) => `<ellipse cx="32" cy="59.2" rx="${rx}" ry="${ry}" fill="#000" fill-opacity="${o}"/>`).join('') + `</g>`;
  const over = `<g id="bc-vol-over"><path d="${BIN}" fill="url(#bctd)"/><path d="${BIN}" fill="url(#bcts)"/><path d="M14.6 55.4C15.6 57.4 17.4 58.5 19 58.5H45C46.6 58.5 48.4 57.4 49.4 55.4" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width=".5" stroke-linecap="round"/></g>`;
  s = s.replace(/<svg\b[^>]*>/, (m) => m + defs + under).replace(/<\/svg>\s*$/, over + '</svg>\n');
  fs.writeFileSync(file, s);
  console.log('volumen', name);
}

// ---------- carpeta azul genérica (lienzo 16.933) ----------
// Misma silueta y azules del tema, para que case con las carpetas especiales que vienen de él; el relieve es nuevo.
{
  const back = 'M1.945 2.381H4.91c.75 0 .904.084 1.27.63.297.441.84.429 1.756.429h7.05a1.146 1.146 0 0 1 1.152 1.152v6.956a1.15 1.15 0 0 1-1.152 1.152H1.944a1.15 1.15 0 0 1-1.15-1.152V3.533a1.15 1.15 0 0 1 1.15-1.152z';
  const lip = 'M1.944 2.381a1.15 1.15 0 0 0-1.15 1.152v.13a1.15 1.15 0 0 1 1.15-1.15h2.967c.75 0 .904.083 1.27.63.297.44.84.428 1.756.428h7.05a1.146 1.146 0 0 1 1.152 1.14v-.12a1.146 1.146 0 0 0-1.152-1.151h-7.05c-.916 0-1.459.012-1.755-.429-.367-.546-.52-.63-1.27-.63z';
  const front = (e = 0, y = 0) => `<rect x="${+(0.794 - e).toFixed(3)}" y="${+(4.498 - e + y).toFixed(3)}" width="${+(15.346 + 2 * e).toFixed(3)}" height="${+(10.054 + 2 * e).toFixed(3)}" rx="${+(1.058 + e).toFixed(3)}"`;
  const l = (id, y1, y2, ...x) => `<linearGradient id="${id}" x1="8.466" x2="8.466" y1="${y1}" y2="${y2}" gradientUnits="userSpaceOnUse">${x.map(([o, c, a]) => `<stop offset="${o}" stop-color="${c}"${a !== undefined ? ` stop-opacity="${a}"` : ''}/>`).join('')}</linearGradient>`;
  // Hoja girada «g» grados alrededor de (cx, cy); coordenadas finales, sin transform. «e» la agranda (sombras).
  const sheet = (cx, cy, w, h, g, r, e = 0, dy = 0) => {
    const c = Math.cos((g * Math.PI) / 180), n = Math.sin((g * Math.PI) / 180), X = w / 2 + e, Y = h / 2 + e, R = r + e;
    const P = (x, y) => `${+(cx + x * c - y * n).toFixed(3)} ${+(cy + dy + x * n + y * c).toFixed(3)}`, A = `A${+R.toFixed(3)} ${+R.toFixed(3)} 0 0 1 `;
    return `M${P(-X + R, -Y)}L${P(X - R, -Y)}${A}${P(X, -Y + R)}L${P(X, Y - R)}${A}${P(X - R, Y)}L${P(-X + R, Y)}${A}${P(-X, Y - R)}L${P(-X, -Y + R)}${A}${P(-X + R, -Y)}z`;
  };
  // La hoja y su sombra sobre lo que tiene detrás; el filo azul noche la separa de un fondo blanco.
  const paper = (fill, ...q) =>
    `<path d="${sheet(...q, 0.3, 0.1)}" fill="#0b3a5c" fill-opacity=".05"/><path d="${sheet(...q, 0.16, 0.06)}" fill="#0b3a5c" fill-opacity=".1"/>` +
    `<path d="${sheet(...q, 0.08)}" fill="#0b3a5c" fill-opacity=".34"/><path d="${sheet(...q)}" fill="url(#${fill})"/>`;
  const papers = paper('q', 9.75, 6.75, 9.7, 10, 5, 0.45) + paper('s', 8.1, 6.95, 9.9, 10, -4, 0.45);
  // folder-full: la misma carpeta, con dos hojas entre el respaldo y el frontal (SPEC §7.12).
  const folder = (full) => `<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 16.933 16.933"><defs>` +
    l('a', 2.381, 5.684, [0, '#7cc1ea'], [1, '#56a1d3']) + l('c', 4.498, 14.552, [0, '#8dcff4'], [1, '#64afdd']) +
    l('p', 3.969, 4.6, [0, '#ffffff'], [1, '#d5e0ea']) +
    (full ? l('q', 1.4, 4.6, [0, '#edf3f8'], [1, '#c9d6e2']) + l('s', 1.6, 4.6, [0, '#ffffff'], [0.55, '#fafcfe'], [1, '#d5e0ea']) : '') +
    l('h', 4.498, 7.6, [0, '#fff', '.2'], [1, '#fff', 0]) + l('d', 11.4, 14.552, [0, '#0b3a5c', 0], [1, '#0b3a5c', '.16']) +
    l('e', 4.498, 14.552, [0, '#fff', '.85'], [0.1, '#fff', '.28'], [0.5, '#fff', '.06'], [0.88, '#0b3a5c', '.04'], [1, '#0b3a5c', '.34']) + `</defs>` +
    front(0.36, 0.3) + ` fill="#000" fill-opacity=".04"/>` + front(0.2, 0.26) + ` fill="#000" fill-opacity=".06"/>` + front(0.05, 0.17) + ` fill="#000" fill-opacity=".14"/>` +
    `<path fill="url(#a)" d="${back}"/><path fill="#fff" fill-opacity=".45" d="${lip}"/>` +
    `<rect width="14.287" height="6" x="1.323" y="3.969" fill="url(#p)" rx=".529"/>` + (full ? papers : '') +
    front(0, -0.13) + ` fill="#0b3a5c" fill-opacity=".14"/>` + front() + ` fill="url(#c)"/>` + front() + ` fill="url(#h)"/>` + front() + ` fill="url(#d)"/>` +
    front(-0.06) + ` fill="none" stroke="url(#e)" stroke-width=".12"/></svg>\n`;
  fs.writeFileSync(path.join(OUT, 'folder.svg'), folder(false));
  fs.writeFileSync(path.join(OUT, 'folder-full.svg'), folder(true));
  console.log('relieve folder y folder-full');
}
