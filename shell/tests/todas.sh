#!/bin/sh
# Todas las pruebas escritas se ejecutan de verdad: el moc de Qt 6.4 se pierde con ciertas cadenas en bruto y deja fuera, sin avisar,
# el resto del archivo (así estuvieron diez de tst_shell sin correr). todas.sh <carpeta de compilación> <carpeta de las pruebas>
export QT_QPA_PLATFORM=offscreen LC_ALL=C
mal=0; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
for f in "$2"/tst_*.cpp; do
  n="$(basename "$f" .cpp)"; [ -x "$1/$n" ] || continue
  awk '/private slots:/{p=1;next} /^(private|public|protected):|^};|^    (private|public)/{p=0} p' "$f" | grep -oE '^    void [A-Za-z0-9_]+\(\)' | sed 's/^    void //' \
    | grep -vE '^(init|cleanup)|_data\(\)$' | sort >"$t/a"
  timeout 20 "$1/$n" -functions 2>/dev/null | grep '()$' | sort >"$t/b"
  faltan="$(comm -23 "$t/a" "$t/b" | tr '\n' ' ')"
  [ -z "$faltan" ] || { echo "$n: no se ejecutan $faltan"; mal=1; }
done
exit $mal
