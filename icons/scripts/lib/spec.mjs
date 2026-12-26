// Fuente de verdad ejecutable de icons/SPEC.md. Si cambias algo aquí, cambia SPEC.md.
import { fileURLToPath } from 'node:url';
import path from 'node:path';

export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', '..');

export const THEME_NAME = 'BC';
export const STROKE = 1.5;

// kind: symbolic (24, currentColor, trazo) | color (48, paleta fija) | app (1024, squircle)
export const KINDS = {
  symbolic: { viewBox: '0 0 24 24', size: 24, live: [2, 22], suffix: '-symbolic', sizes: [16, 20, 24, 32, 48] },
  color: { viewBox: '0 0 48 48', size: 48, live: [3, 45], suffix: '', sizes: [16, 24, 32, 48, 64, 128, 256] },
  app: { viewBox: '0 0 1024 1024', size: 1024, live: [100, 924], suffix: '', sizes: [16, 32, 64, 128, 256, 512, 1024] },
};

// categoría -> contexto Freedesktop y etiqueta. Cada categoría puede existir en varios kinds
// (src/<kind>/<categoría>/): p.ej. dialogs tiene symbolic y color. Lote: A, B o C.
export const CATEGORIES = {
  navigation: { context: 'Actions', label: 'Navegación', lote: 'A' },
  actions: { context: 'Actions', label: 'Acciones', lote: 'A' },
  status: { context: 'Status', label: 'Barra de menús y estado', lote: 'A' },
  dialogs: { context: 'Status', label: 'Diálogos', lote: 'A' },
  apps: { context: 'Apps', label: 'Apps del sistema', lote: 'B' },
  places: { context: 'Places', label: 'Lugares y carpetas', lote: 'C' },
  mimetypes: { context: 'MimeTypes', label: 'Archivos y MIME', lote: 'C' },
  devices: { context: 'Devices', label: 'Dispositivos', lote: 'C' },
  emblems: { context: 'Emblems', label: 'Emblemas', lote: 'C' },
};

// Colores permitidos en kind color/app (hex en mayúsculas). Ver SPEC.md §6.
export const PALETTE = {
  neutral: ['#FFFFFF', '#000000', '#04111F', '#F5F5F7', '#0B1220', '#1B2742'],
  info: ['#6AA8FF', '#2F7BFF', '#1F63D6'],
  success: ['#62E487', '#30D158', '#1FA84F'],
  warning: ['#FFCB72', '#FFB340', '#F29A1F'],
  danger: ['#FF8D85', '#FF5F57', '#E8453C'],
  question: ['#9BA6FF', '#6B77F0', '#4F5BDB'],
  folder: ['#3B9BFF', '#1E7BF0', '#7CC0FF', '#1565D0'],
  apps: [
    // familias de apps (arriba, abajo). Lotes B/C pueden usar solo estos.
    '#5CB0FF', '#1B6FF0', // azul   Archivos, Navegador
    '#B4BDCC', '#5E6A80', // grafito Configuración
    '#6BE591', '#1FA84F', // verde  Monitor, Calculadora(?)
    '#3A4660', '#0B1220', // noche  Terminal
    '#67D3FF', '#1A8CF2', // cian   Tienda
    '#FF8F87', '#E8453C', // rojo   Música, Calendario
    '#FFD27D', '#F29A1F', // ámbar  Notas
    '#B49CFF', '#6B4FE0', // violeta Fotos
    '#FFFFFF', '#E4E9F2', // papel
    '#F5F5F7', '#C3CCDB', // plata
    '#5BE0C8', '#16A085', // teal   Tienda
    '#FFA66B', '#EB5B1E', // naranja Calculadora
    '#8E9BFF', '#3A45C4', // índigo Editor
    '#FF8FC2', '#D6336C', // magenta Mission Control
    '#4FD8D8', '#0B8A94', // turquesa Copias de seguridad
    '#FFF1D6', '#F2CF96', // arena   Contactos, fondo claro
    '#E6EBF5', '#A7B3CC', // niebla  Aplicaciones (view-app-grid), fondo claro
    '#2B2D34', '#07080A', // carbón  opencode
  ],
};
/** SPEC §7.4: apps que pueden compartir pareja de fondo. Son 3 para que Correo, Cámara y Contraseñas lleven el color que se espera. */
export const MAX_FAMILIA = 3;
export const ALLOWED_COLORS = new Set(Object.values(PALETTE).flat().map((c) => c.toUpperCase()));

export const NAME_RE = /^[a-z][a-z0-9]*(-[a-z0-9]+)*$/;

// SPEC §7.8: iconos propios del Dock «MacOS-Like» (shell/assets/apps), escritos por
// scripts/authoring/dock-dynamic.mjs (loseta oscura neutra), dock-relief.mjs (Ajustes y Vista previa) y
// dock-install.mjs (Tienda e Instalador, §7.12) y dock-apps.mjs (las apps de §7.14).
export const DOCK_OWN = ['bc-calendar-base', 'bc-clock-base', 'bc-clock', 'bc-restore', 'bc-assistant', 'preferences-system', 'multimedia-photo-viewer', 'gnome-software', 'bc-installer', 'application-default',
  'bc-photos', 'bc-backup', 'bc-passwords', 'bc-camera', 'bc-mail', 'bc-contacts', 'bc-screentime', 'bc-opencode'];
// SPEC §7.10: iconos del tema MacOS-Like a los que scripts/authoring/dock-volume.mjs añade el volumen común.
// tone: dark | color | paper; metal: brillo metálico de las utilidades; shape: silueta del tema o radio (en 1024).
export const DOCK_VOLUME = {
  'accessories-calculator': { tone: 'dark', metal: true },
  'utilities-system-monitor': { tone: 'dark', metal: true },
  'utilities-terminal': { tone: 'dark', metal: true },
  'accessories-notes': { tone: 'paper' },
  'bc-notes': { tone: 'paper' },
  'bc-reminders': { tone: 'paper', shape: 208 },
  'bc-calendar': { tone: 'dark' },
  'x-office-calendar': { tone: 'dark' },
  'bc-music': { tone: 'color' },
  'multimedia-audio-player': { tone: 'color' },
  'system-file-manager': { tone: 'dark' },
  'view-app-grid': { tone: 'dark' },
  firefox: { tone: 'dark', shape: 224 },
};
export const DOCK = { viewBox: '0 0 1024 1024', size: 1024, body: [64, 960] };
export const DOCK_COLORS = new Set(['#414144', '#232326', '#1C1C1E',
  // losetas del tema (Ajustes, Vista previa) y metales de los engranajes
  '#A9A9AF', '#616065', '#ACCFFF', '#457AFF', '#E3E3E6', '#B8B8BA', '#9A9A9F', '#5B5B60', '#3A3A3E', '#66666B', '#D6D6DA', '#96969B', '#77777C', '#434347']);
// SPEC §7.9: cursor de espera (icons/mcmojave/espera, progreso), scripts/authoring/cursor-espera.mjs.
// #151515 y #FDFDFD son el negro y el blanco de la flecha de McMojave (para que no salte al cambiar).
export const CURSOR = { viewBox: '0 0 32 32', size: 32, dirs: ['espera', 'progreso'] };
export const CURSOR_COLORS = new Set(['#151515', '#FDFDFD']);

// SPEC §7.13: BC-cursors, tema de punteros propio (icons/cursores), scripts/authoring/cursores.mjs.
// Medidas en unidades del lienzo de 32 (nominal Xcursor 24, imagen = nominal × 4/3).
export const CURSORES = {
  dir: 'cursores', viewBox: '0 0 32 32', size: 32, frames: 24,
  nombres: ['default', 'right_ptr', 'center_ptr', 'alias', 'copy', 'context-menu', 'help', 'no-drop', 'not-allowed', 'desaparecer',
    'pointer', 'openhand', 'dnd-move', 'dnd-no-drop', 'text', 'vertical-text', 'crosshair', 'captura', 'camara', 'cell',
    'size_hor', 'size_ver', 'size_bdiag', 'size_fdiag', 'col-resize', 'row-resize', 'w-only', 'e-only', 'n-only', 's-only',
    'fleur', 'all-scroll', 'zoom-in', 'zoom-out', 'color-picker', 'pencil', 'up-arrow', 'down-arrow', 'left-arrow', 'right-arrow'],
  contorno: 1.4,                 // blanco alrededor de toda figura negra e insignia
  radio: 1.2,                    // esquinas del negro (el blanco sale con radio + contorno = 2.6)
  sombra: [[1.5, 0.9, 0.05], [1.1, 0.5, 0.07], [0.8, 0.2, 0.09], [0.5, 0, 0.12]], // [bajada, crecida, opacidad]
  // negro y blanco son SOLO relleno y contorno (en las manos, al revés): así el tema se puede recolorear.
  // Sombra, halo de las manos y glifos de insignia usan tonos propios para no cambiar con ellos.
  colores: { negro: '#000000', blanco: '#FFFFFF', sombra: '#04111F', claro: '#F5F5F7', verde: '#1FA84F', azul: '#2F7BFF', gris: '#5E6A80', rojo: '#E8453C' },
  flecha: { punta: [4.2, 4], ala: 17.68, largo: 20.05, cola: 1.75, axila: 1.68, fin: 1.4 },
  doble: { largo: 9.7, ala: 5.4, rAla: 0.85, asta: 1, axila: 1.5, barra: 2, barraLargo: 7, conBarra: { largo: 10.6, ala: 5 }, cruz: { largo: 10.3, ala: 4.6 } },
  mano: {
    contorno: 1.3, halo: 0.6, haloOp: 0.85, costura: 1.1,
    x: [13.5, 17, 20, 23], r: [1.5, 1.05, 1.05, 1], rPulgar: 1.5,
    palma: [[12, 14.6, 0.5], [24, 14.6, 0.5], [24, 19.2, 4], [21.4, 22.6, 1.2], [21.4, 24, 0.9], [15, 24, 0.9], [15, 21.6, 0.5], [12, 18.6, 0.5]],
    abierta: [[13.3, 17.5, 11.6, 8.6, 1.35], [16.7, 17, 15.7, 6.8, 1.3], [19.9, 17, 19.9, 7.3, 1.25], [22.75, 18, 23.9, 10.2, 1.15]], // base x y, punta x y, radio
    costuras: [[15.5, 17.2, 19.6], [18.5, 17.2, 19.6], [21.5, 17.2, 19.6]],
  },
  insignia: { x: 22, y: 22, r: 4.7, medio: 22.5 },
  lupa: { x: 14, y: 14, r: 6.4, aro: 1.9, mango: 3.4 },
  fino: 1.1,                     // contorno de los punteros de línea fina (text, vertical-text, crosshair)
  texto: { c: 16.5, t: 1.2, alto: 8, curva: 2, remate: 3.2, raya: [3, 1.9] },
};
// Únicos colores admitidos en icons/cursores; el anillo de progreso añade los suyos (SPEC §7.9).
export const CURSORES_COLORS = new Set(Object.values(CURSORES.colores));
export const CURSORES_ANILLO = new Set(['#E4E9F2', '#67D3FF', '#1F63D6']);
