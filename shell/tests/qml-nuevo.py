#!/usr/bin/env python3
"""Lo que el Qt nuevo (Arch) no admite y el de compilar aquí sí: que no llegue al repositorio [bc].
  qml-nuevo.py            nombres «id:» que tapan los globales de JavaScript, animaciones que al abrir usarían la
                          duración de cerrar, motas a escala 0 y lo que cambiaría antes de apagarse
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
# Un Behavior lee su duración y su curva antes de que cambie el estado: «duration: abierto ? 300 : 150» abre con 150 y
# cierra con 300. Se elige con el valor al que va: «id: b; … duration: b.targetValue === 1 ? 300 : 150».
VALE = ('targetValue', 'Theme.gg', 'ghost.opacity', 'dock.mag')
for f in sorted((S / 'qml').glob('*.qml')):
    s = f.read_text()
    for m in re.finditer(r'Behavior on ([\w.]+) \{', s):
        d, i = 1, m.end()
        while d: d += {'{': 1, '}': -1}.get(s[i], 0); i += 1
        for c in re.findall(r'(?:duration|easing(?:\.type)?):\s*(?:Theme\.\w+\()?([^?;{}]+?)\s*\?', s[m.start():i]):
            if not any(v in c for v in VALE): mal.append(f"{f.name}:{s[:m.start()].count(chr(10)) + 1}: la animación de «{m[1]}» elige con «{c}», que aún no ha cambiado: usar targetValue")
# Una lista escrita en «model:» con estado dentro se rehace entera cada vez que ese estado cambia: sus botones y barras nacen de
# nuevo (de golpe, sin animar y con el puntero perdido). El estado, en el delegado; la lista, fija (o por número: «model: l.length»)
for f in sorted((S / 'qml').glob('*.qml')):
    s = f.read_text()
    if f.name == 'InstallerApp.qml': continue                    # el resumen final, que ya no cambia
    for m in re.finditer(r'\bRepeater \{[^{}]*?\bmodel: *\[', s):
        i, d = m.end(), 1
        while d: d += {'[': 1, ']': -1}.get(s[i], 0); i += 1
        t = re.sub(r'"(?:[^"\\]|\\.)*"|\b(?:Theme|Icons|Qt)\.\w+|//.*', '', s[m.end():i - 1])
        if '{' in t and (v := re.search(r'\b(?:[A-Z]\w*|win)\.[\w.]+', t)): mal.append(f"{f.name}:{s[:m.start()].count(chr(10)) + 1}: la lista de «model:» lleva dentro «{v[0]}»: se rehace entera cada vez que cambia")
# El inicio de sesión lleva sus propias piezas: si una usa otra que no está en BC_GREETER_QML, no arranca y nadie puede entrar
Q = {f.stem for f in (S / 'qml').glob('*.qml')}
tiene = set(re.findall(r'qml/(\w+)\.qml', re.search(r'set\(BC_GREETER_QML ([^)]*)\)', (S / 'CMakeLists.txt').read_text())[1]))
cola, vistas = [('Greeter', '')], set()
while cola:
    n, por = cola.pop()
    if n in vistas: continue
    vistas.add(n)
    if n not in tiene: mal.append(f'{por}.qml usa {n}.qml, que falta en BC_GREETER_QML (CMakeLists.txt): el inicio de sesión no arrancaría')
    t = re.sub(r'//[^\n]*|/\*.*?\*/|"(?:[^"\\\n]|\\.)*"', '', (S / 'qml' / f'{n}.qml').read_text(), flags=re.S)
    cola += [(x, n) for x in set(re.findall(r'\b([A-Z]\w*)\b', t)) & Q]
# Qt 6.12: una animación en marcha cuya duración pasa a 0 muere sin avisar (Reloj y Música se quedaron en blanco): mínimo, 1 ms
for f in sorted((S / 'qml').glob('*.qml')):
    for n, l in enumerate(f.read_text().split('\n'), 1):
        if f.name != 'Theme.qml' and re.search(r'ColorAnimation \{[^{}]*Theme\.t(?:Press|Fast|Base|Slow)\b', l): mal.append(f'{f.name}:{n}: color con Theme.tX: se queda parado al cambiar de claro a oscuro; usar Theme.cX')
        if (m := re.search(r'\bRectangle \{[^}]*width: (?!parent\b)(\w+)\.paintedWidth', l)) and not re.search(r'opacity: ' + m[1] + r'\.opacity', l): mal.append(f'{f.name}:{n}: el marco de una imagen que aún no ha llegado queda en un punto: «opacity: {m[1]}.opacity»')
        if re.search(r'Theme\.(?:d|dur)\(Theme\.c[A-Z]', l): mal.append(f'{f.name}:{n}: Theme.cX ya va medida: envuelta en Theme.d() no llega a 0 al cambiar de tema')
        if re.search(r'\bduration: (?:0\b(?!\.)|[^;{}]*[?:] ?0\b(?![.\d]))', l) or re.search(r'property int (?:dur|t)[A-Z]\w*: [^;/]*[?:] ?0\b', l): mal.append(f'{f.name}:{n}: duración 0: usar 1 (o Theme.d)')
# «abierto || temporizador.running»: si el enlace se recalcula antes de que el temporizador arranque, da falso un instante (la
# ventana de los menús se ocultaba y volvía al cerrar, y el teclado se perdía)
for f in sorted((S / 'qml').glob('*.qml')):
    s = f.read_text(); relojes = set(re.findall(r'\bTimer \{\s*id: (\w+)', s))
    for n, l in enumerate(s.split('\n'), 1):
        if (m := re.search(r'\b(?:shown|active|visible|opacity|on): [^;]*\|\| (\w+)\.running', l)) and m[1] in relojes: mal.append(f'{f.name}:{n}: «|| {m[1]}.running» da falso un instante al cerrar: usar Linger')
def bloque(s, i):
    """el nivel propio del objeto que contiene la posición i, sin lo de sus hijos"""
    d, a = 0, i
    while a > 0:
        a -= 1
        if s[a] == '}': d += 1
        elif s[a] == '{':
            if d == 0: break
            d -= 1
    own, d = '', 0
    for c in s[a + 1:]:
        if c == '}':
            if d == 0: break
            d -= 1
        elif c == '{': d += 1
        elif d == 0: own += c
    return own
for f in sorted((S / 'qml').glob('*.qml')):
    s = f.read_text(); linea = lambda i: s[:i].count(chr(10)) + 1
    # A escala 0, el dibujo por software deja una mota de 1 px: hay que esconderlo («visible: scale > 0») o fundirlo
    for m in re.finditer(r'\bscale: [^;\n{}]*\? *(?:0|[^:;\n{}]+: *0)(?![.\d])', s):
        if not re.search(r'visible:[^;\n]*(?:scale|opacity)|\bopacity:', bloque(s, m.start())): mal.append(f'{f.name}:{linea(m.start())}: llega a escala 0 sin esconderse: añadir «visible: scale > 0»')
    # Keyed con «linger»: la fila que se va espera a plegarse; si el delegado no recibe «out», desaparece de golpe
    for m in re.finditer(r'\bKeyed\s*\{([^{}]*\blinger:[^{}]*)\}', s):
        o = re.search(r'\bid:\s*(\w+)', m[1])
        for u in re.finditer(r'\bmodel:[^\n;]*\b' + o[1] + r'\.model\b', s) if o else ():
            if not re.search(r'required (?:property bool )?out\b', s[u.end():u.end() + 1500]): mal.append(f'{f.name}:{linea(u.start())}: {o[1]} espera a que la fila se pliegue y la fila no recibe «out»')
    # Lo que un Swap cambia a su tiempo no puede estar atado a lo nuevo: cambiaría de golpe, antes de apagarse
    for m in re.finditer(r'\bSwap \{', s):
        d, i = 1, m.end()
        while d: d += {'{': 1, '}': -1}.get(s[i], 0); i += 1
        fuera = s[:m.start()] + s[i:]
        for o, v in set(re.findall(r'(\w+)\.(\w+) = ', s[m.start():i])):
            de = re.search(r'\bid: ' + o + r'\b', s); q = de and re.search(r'property \w+ ' + v + r': ([a-zA-Z_][^;\n]*)', bloque(s, de.start()))
            if not q or re.match(r'(true|false|null|undefined|qsTr)\b', q[1]) or re.search(r'(?<![\w.=!<>])(?:' + o + r'\.)?' + v + r' = ', fuera): continue
            mal.append(f'{f.name}: «{o}.{v}» lo cambia un Swap y está atado a «{q[1].split("//")[0].strip()}»: darle el valor al crear, no una atadura')
# Ni una app ni ninguna pieza puede llamar a algo suyo como algo del componente que usa: lo tapa sin avisar y el de dentro deja
# de hacer lo suyo (el menú de Ayuda no crecía con lo encontrado: el panel le había puesto otro «all»)
DECL = re.compile(r'(?:(?:default |readonly |required )*property\s+[\w<>.]+\s+(\w+)|function\s+(\w+)|signal\s+(\w+))')
def propios(t, i):   # lo que declara el objeto cuya llave está en i, sin contar lo de sus hijos
    fuera, n, k = [], 0, i
    while k < len(t):
        c = t[k]
        if c in '"\'':
            m = re.compile(c + r'(?:\\.|[^\\\n' + c + r'])*' + c).match(t, k)
            if m: k = m.end(); continue
        elif t.startswith('//', k): k = (t.find('\n', k) + 1 or len(t)) - 1; continue
        if c in '{[(': n += 1; fuera.append(' ')
        elif c in '}])':
            n -= 1
            if not n: break
        elif n == 1: fuera.append(c)
        k += 1
    return {next(x for x in m.groups() if x) for m in DECL.finditer(''.join(fuera))}
textos = {f.stem: f.read_text() for f in sorted((S / 'qml').glob('*.qml'))}
raiz = {n: m for n, t in textos.items() if (m := re.search(r'^([A-Z][\w.]*) \{', t, re.M))}
def tiene(n, visto=()):   # lo que declara el componente n y aquello en lo que se basa
    m = raiz.get(n)
    return set() if not m or n in visto else propios(textos[n], m.end() - 1) | tiene(m[1], (*visto, n))
piezas = {n: tiene(n) for n in raiz}
for n, t in textos.items():
    for m in re.finditer(r'(?<![\w.])([A-Z]\w*) \{', t):
        if m[1] in piezas and piezas[m[1]]:
            mal += [f'{n}.qml:{t.count(chr(10), 0, m.start()) + 1}: «{x}» ya es de {m[1]}: otro nombre' for x in sorted(propios(t, m.end() - 1) & piezas[m[1]])]
gen = os.environ.get('BC_QMLCACHEGEN')
if gen:
    with tempfile.TemporaryDirectory() as t:
        for f in sorted((S / 'qml').glob('*.qml')):
            r = subprocess.run([gen, '--only-bytecode', '-o', t + '/x.qmlc', str(f)], capture_output=True, text=True)
            if r.returncode: mal.append((r.stderr + r.stdout).strip())
# Los decimales, con la coma o el punto del idioma: Theme.dec(). toFixed con decimales, solo en direcciones y órdenes
for f in sorted((S / 'qml').glob('*.qml')):
    for n, l in enumerate(f.read_text().splitlines(), 1):
        if re.search(r'toFixed\([1-9]', l) and 'image://' not in l and 'scale2' not in l and 'opacity ' not in l: mal.append(f'{f.name}:{n}: los decimales, con Theme.dec()')
# La hora se escribe siempre con el formato elegido (12 o 24 h): bcHour() en C++, Theme.hour() en QML
for f in sorted((S / 'src').glob('*.cpp')):
    for n, l in enumerate(f.read_text().splitlines(), 1):
        if re.search(r'[tT]ime\(\), *QLocale::ShortFormat|toString\([^)]*"[^"]*\b[Hh]:mm', l): mal.append(f'{f.name}:{n}: la hora, con bcHour()')
for f in sorted((S / 'qml').glob('*.qml')):
    for n, l in enumerate(f.read_text().splitlines(), 1):
        if re.search(r'toLocale(Time)?String\([^;]*\b[Hh]{1,2}:mm(?! ?(ap|AP))', l) and 'Theme.hour(' not in l: mal.append(f'{f.name}:{n}: la hora, con Theme.hour()')
print(*mal, sep='\n'); sys.exit(1 if mal else 0)
