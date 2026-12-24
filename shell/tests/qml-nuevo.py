#!/usr/bin/env python3
"""Lo que el Qt nuevo (Arch) no admite y el de compilar aquí sí: que no llegue al repositorio [bc].
  qml-nuevo.py            nombres «id:» que tapan los globales de JavaScript
Con BC_QMLCACHEGEN=<ruta> (el de Qt 6.10 o posterior) además compila cada .qml con él."""
import os, pathlib, re, subprocess, sys, tempfile
S = pathlib.Path(__file__).resolve().parent.parent
G = """gc print escape unescape eval console parseInt parseFloat isNaN isFinite undefined NaN Infinity decodeURI encodeURI decodeURIComponent encodeURIComponent
globalThis qsTr qsTrId qsTranslate QT_TR_NOOP QT_TRID_NOOP QT_TRANSLATE_NOOP Qt JSON Math Date Map Set WeakMap WeakSet URL URLSearchParams Number String Array Object Symbol Proxy Reflect Promise
Atomics Function Boolean Error EvalError RangeError ReferenceError SyntaxError TypeError URIError RegExp ArrayBuffer SharedArrayBuffer DataView XMLHttpRequest DOMException""".split()
mal = []
for f in sorted((S / 'qml').glob('*.qml')):
    for n, l in enumerate(f.read_text().split('\n'), 1):
        if (m := re.search(r'(?:^|[{;])\s*id:\s*(\w+)\s*(?:$|[;}/])', l)) and m[1] in G: mal.append(f'{f.name}:{n}: «id: {m[1]}» tapa un global de JavaScript')
gen = os.environ.get('BC_QMLCACHEGEN')
if gen:
    with tempfile.TemporaryDirectory() as t:
        for f in sorted((S / 'qml').glob('*.qml')):
            r = subprocess.run([gen, '--only-bytecode', '-o', t + '/x.qmlc', str(f)], capture_output=True, text=True)
            if r.returncode: mal.append((r.stderr + r.stdout).strip())
print(*mal, sep='\n'); sys.exit(1 if mal else 0)
