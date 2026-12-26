#!/usr/bin/env bash
# Ejecuta tests/test_*.lua desde la raiz del repo (compila build/app.lua si existe src/main.lua).
cd "$(dirname "$0")/.." || exit 1
LUA=${LUA:-/c/dev/tools/lua51/lua.exe}
command -v "$LUA" >/dev/null 2>&1 || LUA=lua5.1
mkdir -p build/png
export LUA_PATH="./?.lua;./tests/?.lua;./src/?.lua"
if [ -f src/main.lua ]; then
  PY=python; command -v python >/dev/null 2>&1 || PY=python3
  "$PY" -I tools/build.py --no-tns || { echo "FALLO: build"; exit 1; }
fi
# Las pruebas no dependen entre si: corren varias a la vez (JOBS) y la salida se junta en orden.
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export LUA tmp
ls tests/test_*.lua | xargs -P "${JOBS:-3}" -I{} bash -c \
  'n=$(basename {}); if "$LUA" {} > "$tmp/$n.out" 2>&1; then echo ok > "$tmp/$n.res"; fi'
pass=0; fail=0; failed=""
for t in tests/test_*.lua; do
  n=$(basename "$t"); cat "$tmp/$n.out"
  if [ -e "$tmp/$n.res" ]; then pass=$((pass+1)); echo "PASS $t"
  else fail=$((fail+1)); failed="$failed $t"; echo "FAIL $t"; fi
done
echo "== Resumen: $pass ok, $fail fallo(s)${failed:+ ->$failed}"
[ "$fail" -eq 0 ]
