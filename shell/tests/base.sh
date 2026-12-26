#!/bin/bash
# base.sh <build/lib/rootfs.sh> — la base de Arch se baja de otro servidor si el primero no responde, da un archivo roto o no
# tiene su suma; y si ninguno sirve, falla (un mirror caído tumbó una vez los paquetes ARM)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir "$T/bin" "$T/web" "$T/a"; F=0; no() { echo "FALLA: $*"; F=1; }
cat >"$T/bin/curl" <<'C'
#!/bin/bash
# curl de mentira: https://X/… sale de $T/web/X/…; si no está, no hay conexión
while [ $# -gt 0 ]; do case "$1" in -o) o="$2"; shift;; --connect-timeout|--max-time|--retry|--speed-*) shift;; http*) u="$1";; esac; shift; done
echo "$u" >>"$T/pedidos"; f="$T/web/${u#*://}"; [ -f "$f" ] || exit 28; cat "$f" >"$o"
C
chmod +x "$T/bin/curl"; export T PATH="$T/bin:$PATH"; . "$1"
mkdir "$T/web/roto" "$T/web/bueno" "$T/web/sinsuma"
echo entero >"$T/web/bueno/b.tar"; (cd "$T/web/bueno" && { echo "0000  otro.tar"; sha256sum b.tar; } >sumas)
echo cortado >"$T/web/roto/b.tar"; cp "$T/web/bueno/sumas" "$T/web/roto/"; echo entero >"$T/web/sinsuma/b.tar"; echo "0000  otro.tar" >"$T/web/sinsuma/sumas"
bc_base "$T/a" b.tar sumas sha256sum https://caido https://roto https://sinsuma https://bueno https://nunca 2>/dev/null || no "no llega al servidor bueno"
[ "$(cat "$T/a/base" 2>/dev/null)" = entero ] || no "no es el archivo entero"
grep -q nunca "$T/pedidos" && no "sigue pidiendo después de tenerlo"
bc_base "$T/a" b.tar sumas sha256sum https://caido https://roto 2>/dev/null && no "da por bueno un archivo roto"
[ $F = 0 ] && echo "bien"; exit $F
