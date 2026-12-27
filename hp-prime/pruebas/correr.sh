#!/usr/bin/env bash
# Pruebas de la versión HP Prime. Necesita lua5.1, Pillow y MicroPython 1.9.4 (variable MICROPYTHON).
#   1. Las pruebas de fluidos2 traducidas a Python.   2. Todo lo que dibuja, contra la versión Lua.   3. Uso con teclas y dedo.
cd "$(dirname "$0")/.." || exit 1
MP=${MICROPYTHON:-micropython}; export MICROPYTHON=$MP
python3 construir.py pruebas || exit 1
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
python3 -I ../fluidos2/tools/build.py --no-tns >/dev/null || exit 1
mal=0
una() {
  (cd build/pruebas && MICROPYPATH=. "$MP" -X heapsize=64m rt_pruebas.py "$1" "$t/$1.py.txt") > "$t/$1.out" 2>&1 || echo x > "$t/$1.mal"
  (cd ../fluidos2 && LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua" lua5.1 ../hp-prime/pruebas/registro.lua "tests/$1.lua" "$t/$1.lua.txt") > /dev/null 2>&1
}
for p in test_red test_calculo test_inicio test_ui; do una $p & done
for g in capturas uso; do python3 pruebas/simula.py pruebas/guion_$g.py "$t/$g" > "$t/$g.out" 2>&1 & done
wait
for p in test_red test_calculo test_inicio test_ui; do tail -1 "$t/$p.out"; [ -e "$t/$p.mal" ] && mal=1; done
python3 pruebas/comparar.py "$t/test_inicio" "$t/test_ui" || mal=1
for g in capturas uso; do if grep -qE "MAL|Error" "$t/$g.out"; then cat "$t/$g.out"; mal=1; else echo "guion $g: bien"; fi; done
[ $mal -eq 0 ] && echo "TODO BIEN" || { echo "HAY FALLOS"; exit 1; }
