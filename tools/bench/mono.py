#!/usr/bin/env python3
"""Un «mono» que usa las apps sin parar: pulsa, arrastra, gira la rueda y teclea al azar, y apunta cada aviso de QML y cada caída.

    BC=<bc-shell> tools/bench/mono.py [app[:página]|panel[:js] …] [-s segundos] [-n semillas] [-p primera semilla]

La misma semilla hace lo mismo: para repetir un fallo, la app y su semilla. Cada una corre en su propia caja (sistema de archivos de
solo lectura, sin red, carpeta de inicio desechable): nada de lo que pulse sale de ahí.
    CASA=<carpeta>   datos de muestra (se copian)      BC_BURST_SIN=Nombre|…   lo que no toca"""
import argparse, os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor

APPS = "files notes calendar reminders music clock store monitor calculator preview photos backup passwords camera mail contacts settings".split()
MAL = re.compile(r"AddressSanitizer|heap-use|^ +#\d+ .*(bc-shell|src/)|Error\b|Unable to assign|Binding loop|is not a |Cannot |ASSERT|QObject::|QQuick|qrc:/.*:\d+|unavailable|non-existent|out of range|null", re.I)
BIEN = re.compile(r"propagateSizeHints|rule for type|mailcap|no valid pipe path|swaymsg|xdg-open|QStandardPaths|AccessDenied|masks|locale|UTF-8|dbus-daemon|pipewire|libEGL|MESA|GStreamer|qt\.multimedia|ffmpeg|libpng|QFont|qt\.qpa", re.I)
a = argparse.ArgumentParser(); a.add_argument("apps", nargs="*"); a.add_argument("-s", type=int, default=40); a.add_argument("-n", type=int, default=2)
a.add_argument("-p", type=int, default=1); a.add_argument("-j", type=int, default=4); a.add_argument("-v", action="store_true"); a.add_argument("-g", action="store_true", help="con gdb: la pila de la caída"); o = a.parse_args()
BC = os.path.abspath(os.environ.get("BC", "bc-shell")); casa = os.environ.get("CASA")
CAJA = 'mount --make-rprivate /; mount --bind "$H" "$H"; mount -o remount,bind,ro /; mount -t proc p /proc; cd "$HOME"; exec dbus-run-session --config-file "$H/bus" -- "$@"'


# Lo que se abre en el panel: lo mismo que prueba abren.sh
ABRE = "\n".join(l.split("|", 1)[1].strip() for l in open(os.path.dirname(os.path.abspath(__file__)) + "/../../shell/tests/abren.sh") if re.match(r"[\w-]+\|UiState\.[^|]*$", l) and "BAILA" not in l)


def corre(x):
    app, sem = x; app, _, pag = app.partition(":"); d = tempfile.mkdtemp(prefix="mono"); h = d + "/h"
    shutil.copytree(casa, h, symlinks=True) if casa else os.makedirs(h + "/Documentos")
    os.makedirs(d + "/r", 0o700, exist_ok=True); os.makedirs(d + "/t", exist_ok=True); shutil.copy(BC, d + "/bc-shell")
    open(d + "/bus", "w").write(f'<busconfig><type>session</type><listen>unix:dir={d}/t</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>')
    open(d + "/g", "w").write(("300 js " + pag + "\n" if app == "panel" and pag else "") + f"900 mono {sem}\n"); open(d + "/p", "w").write(f"{o.s * 1000} fin\n")
    env = dict(os.environ, H=d, HOME=h, XDG_RUNTIME_DIR=d + "/r", TMPDIR=d + "/t", QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", LANG="C.UTF-8",
               BC_INSTALL_TEST="1", BC_POWER_DRYRUN="1", ASAN_OPTIONS="detect_leaks=0:new_delete_type_mismatch=0:alloc_dealloc_mismatch=0:handle_abort=1", BC_PERF=d + "/p", BC_PERF_MOUSE=d + "/g", BC_PERF_OUT=d + "/t/o")
    for k in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "DBUS_SESSION_BUS_ADDRESS"): env.pop(k, None)
    if app == "panel": env.update(BC_BURST_ABRE=ABRE, BC_DEMO=env.get("BC_DEMO", "win"))
    args = [d + "/bc-shell", "--lang", "es_ES"] + (["--panel", "--no-splash", "--size", "1440x900"] if app == "panel" else ["--app", app] + (["--open", pag.replace("~", h)] if pag else []))
    if o.g: args = ["gdb", "-q", "-batch", "-ex", "set startup-with-shell off", "-ex", "run", "-ex", "bt 40", "--args"] + args
    try:
        r = subprocess.run(["unshare", "-m", "-p", "-n", "--fork", "--kill-child", "bash", "-c", CAJA, "x"] + args, env=env, capture_output=True, timeout=o.s + 40 + 60 * o.g); rc, log = r.returncode, r.stderr + (r.stdout[r.stdout.find(b"received signal"):] if o.g and b"received signal" in r.stdout else b"")
    except subprocess.TimeoutExpired as e: rc, log = "colgado", e.stderr or b""
    shutil.rmtree(d, ignore_errors=True)
    antes, mal, n = [], [], 0
    for l in log.decode(errors="replace").splitlines():
        if re.match(r"# \d", l): antes.append(l[2:]); n += 1
        elif re.match(r"\s*#\d+ ", l): mal.append((l.strip()[:200], []))
        elif MAL.search(l) and not BIEN.search(l): mal.append((l.replace(d, ""), [] if "Sanitizer" in l else antes[-4:]))
    if rc: mal.append((f"salida {rc}", antes[-6:] + log.decode(errors="replace").splitlines()[-3:]))
    return app + (":" + pag if pag else ""), sem, n, mal


visto, total = set(), 0
with ThreadPoolExecutor(o.j) as ex:
    for app, sem, n, mal in ex.map(corre, [(x, s) for s in range(o.p, o.p + o.n) for x in o.apps or APPS]):
        total += n; print(f"{'MAL ' if mal else 'bien'} {app} semilla {sem}: {n} acciones", flush=True)
        for l, antes in mal:
            k = re.sub(r"\d+", "0", l)
            if k in visto and not o.v: print("     (ya visto) " + l[:120]); continue
            visto.add(k); print("     " + l[:300] + "".join("\n         ← " + x[:150] for x in reversed(antes)), flush=True)
print(f"{total} acciones, {len(visto)} avisos distintos"); sys.exit(bool(visto))
