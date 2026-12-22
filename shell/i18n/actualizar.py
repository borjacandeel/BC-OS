#!/usr/bin/env python3
"""Pone al día las traducciones de BC OS.
  actualizar.py            regenera los .ts con lupdate y enseña lo que falta en inglés
  actualizar.py --comprobar  solo comprueba (no toca nada); falla si falta algo: lo usa ctest
  actualizar.py nuevo.json además rellena el inglés con {"texto en español": "texto en inglés"}"""
import json, pathlib, re, shutil, subprocess, sys, tempfile
import xml.etree.ElementTree as E
S = pathlib.Path(__file__).resolve().parent.parent
en, es = S / 'i18n/bcshell_en.ts', S / 'i18n/bcshell_es_ES.ts'
solo = '--comprobar' in sys.argv; args = [a for a in sys.argv[1:] if a != '--comprobar']
if solo:
    tmp = pathlib.Path(tempfile.mkdtemp())
    en, es = (pathlib.Path(shutil.copy(x, tmp)) for x in (en, es))
lup = shutil.which('lupdate6') or shutil.which('lupdate') or '/usr/lib/qt6/bin/lupdate'
subprocess.run([lup, 'qml', 'src', '-no-obsolete', '-locations', 'none', '-disable-heuristic', 'sametext', '-ts', str(en), str(es)], cwd=S, check=True, stdout=subprocess.DEVNULL)
new = json.load(open(args[0])) if args else {}
t = E.parse(en); r = t.getroot(); falta = []; mal = []
# Lo que ya está traducido en otra parte se reutiliza
for m in r.iter('message'):
    q = m.find('translation')
    if q.get('type') != 'unfinished' and (q.text or '').strip() and not m.get('numerus'): new.setdefault(m.find('source').text, q.text)
for m in r.iter('message'):
    s = m.find('source').text or ''; q = m.find('translation')
    nf = q.findall('numerusform')
    if s in new and q.get('type') == 'unfinished' or s in new and not nf and not (q.text or '').strip():
        if nf or m.get('numerus'):
            for x in nf: q.remove(x)
            q.text = None
            for f in (new[s] if isinstance(new[s], list) else [new[s]] * 2): E.SubElement(q, 'numerusform').text = f
        else: q.text = new[s]
        q.attrib.pop('type', None)
    nf = q.findall('numerusform'); tx = ''.join(x.text or '' for x in nf) if nf else q.text or ''
    if q.get('type') == 'unfinished' or not tx.strip(): falta.append(s)
    elif set(re.findall(r'%\d', s)) != set(re.findall(r'%\d', tx)): mal.append((s, tx))
def save(tree, p): p.write_text('<?xml version="1.0" encoding="utf-8"?>\n<!DOCTYPE TS>\n' + E.tostring(tree.getroot(), encoding='unicode') + '\n')
if solo: shutil.rmtree(tmp)
else: save(t, en)
print(len(set(falta)), 'textos sin traducir'); [print(' ', x) for x in sorted(set(falta))]
if mal: print('Marcadores %n distintos:', *mal, sep='\n  ')
sys.exit(1 if falta or mal else 0)
