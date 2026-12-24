// Baldosa genérica de las apps sin icono propio: node icons/scripts/authoring/app-default.mjs
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { tile, lg, st, movePath } from '../lib/dock.mjs';
const W='#FFFFFF',K='#000000';
const p=(d,a)=>`<path d="${d}" ${a}/>`;
// ventana 640x512 centrada en 512 y ajustada a la rejilla de 64 (1 px a 16): x 192-832, y 256-768, esquinas de 88
const win='M280 256H744A88 88 0 0 1 832 344V680A88 88 0 0 1 744 768H280A88 88 0 0 1 192 680V344A88 88 0 0 1 280 256z';
const bar='M280 256H744A88 88 0 0 1 832 344V384H192V344A88 88 0 0 1 280 256z';
const side='M192 384H384V768H280A88 88 0 0 1 192 680z';
const line=(c,w,o)=>`fill="none" stroke="${c}"${o?` stroke-opacity="${o}"`:''} stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"`;
const defs=
  lg('w1',512,384,512,768,st(0,'#E6EBF5'),st(1,'#C3CCDB'))+
  lg('w2',512,256,512,384,st(0,'#C3CCDB'),st(1,'#A7B3CC'))+
  lg('w3',512,256,512,768,st(0,W,'.8'),st(0.5,W,'.2'),st(1,W,'.5'));
const soft=[30,24,18,12,6].map(y=>p(movePath(win,1,0,y),`fill="${K}" fill-opacity=".022"`)).join('');
const glyph=soft+p(win,'fill="url(#w1)"')+p(side,'fill="#A7B3CC" fill-opacity=".42"')+p(bar,'fill="url(#w2)"')+
  p('M192 387H832',`fill="none" stroke="${W}" stroke-opacity=".6" stroke-width="6"`)+
  p('M387 390V768',`fill="none" stroke="${W}" stroke-opacity=".5" stroke-width="6"`)+
  p('M276 320H364',line(W,40,'.92'))+
  p('M264 480H312M264 560H312',line(W,32,'.6'))+
  p('M280 259H744A85 85 0 0 1 829 344V680A85 85 0 0 1 744 765H280A85 85 0 0 1 195 680V344A85 85 0 0 1 280 259z','fill="none" stroke="url(#w3)" stroke-width="6"');
fs.writeFileSync(fileURLToPath(new URL('../../../shell/assets/apps/application-default.svg', import.meta.url)),
  tile({tone:'paper',bg:[st(0,W),st(1,'#E4E9F2')],defs,glyph}));
