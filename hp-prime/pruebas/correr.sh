#!/usr/bin/env bash
# Pruebas de las versiones HP Prime. Necesita lua5.1, Pillow y MicroPython 1.9.4 (variable MICROPYTHON).
#   pruebas/correr.sh [apps]      sin nada, todas las de apps.py
#   1. Las pruebas de la app traducidas a Python.   2. Todo lo que dibuja, contra la versión Lua.   3. Uso con teclas y dedo.
cd "$(dirname "$0")/.." || exit 1
MP=${MICROPYTHON:-micropython}; export MICROPYTHON=$MP
apps=${*:-$(python3 -c "from apps import APPS; print(*APPS)")}
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
mal=0
una() {
  (cd "build/$1/pruebas" && MICROPYPATH=. "$MP" -X heapsize=256m rt_pruebas.py "$2" "$t/$1-$2.py.txt") > "$t/$1-$2.out" 2>&1 || echo x > "$t/$1-$2.mal"
  (cd "../$1" && LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 ../hp-prime/pruebas/registro.lua "tests/$2.lua" "$t/$1-$2.lua.txt") > /dev/null 2>&1
}
for a in $apps; do
  echo "== $a"
  python3 construir.py pruebas "$a" || exit 1
  python3 -I "../$a/tools/build.py" --no-tns >/dev/null || exit 1
  P=$(python3 -c "from apps import APPS; print(*APPS['$a']['pruebas'])")
  mkdir -p "../$a/build/png"                 # las de la v2 guardan ahí sus capturas
  for p in $P; do una "$a" "$p" & while [ "$(jobs -rp | wc -l)" -ge "$(nproc)" ]; do wait -n; done; done
  for g in pruebas/guiones/${a}_*.py; do n=$(basename "$g" .py); [ -e "$g" ] && python3 pruebas/simula.py "$a" "$g" "$t/$n" > "$t/$n.sim" 2>&1 & done
  wait
  v=pruebas/guiones/vuelve_$a.py; [ -e "$v" ] && python3 pruebas/simula.py "$a" "$v" "$t/${a}_vuelve" "$t/${a}_uso"/datos*.txt > "$t/${a}_vuelve.sim" 2>&1
  for p in $P; do echo "$p: $(tail -1 "$t/$a-$p.out")"; [ -e "$t/$a-$p.mal" ] && mal=1; done
  C=(); for p in $P; do [ -s "$t/$a-$p.py.txt" ] && [ -s "$t/$a-$p.lua.txt" ] && C+=("$t/$a-$p"); done
  python3 pruebas/comparar.py "${C[@]}" || mal=1
  for g in "$t/$a"_*.sim; do [ -e "$g" ] || continue; n=$(basename "$g" .sim); if grep -qE "MAL|Error|error" "$g"; then echo "guion $n:"; cat "$g"; mal=1; else echo "guion $n: bien"; fi; done
done
[ $mal -eq 0 ] && echo "TODO BIEN" || { echo "HAY FALLOS"; exit 1; }
