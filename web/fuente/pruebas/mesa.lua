-- Pruebas de web/fuente/modal3d-mesa.lua sobre el motor ya armado (correr antes construir.py). Datos inventados.
-- Desde la raíz del repo: lua5.1 web/fuente/pruebas/mesa.lua
package.path = "modal3d/tests/?.lua;" .. package.path
local T = require("util")
dofile("web/fuente/comun.lua")
local f = assert(io.open("web/modal3d/motor.json", "rb"))
local lua = JSON.dec(f:read("*a")).lua; f:close()
assert(loadstring(lua, "motor"))()
MEDIR = function(s, t) return #s * t * 0.5 end
local E, H, U, V = require("ui.estado"), require("ui.herramientas"), require("ui.unidades"), require("core.vibra")
API.medida(500, 500)
local function cerca(a, b, tol) return math.abs(a - b) <= (tol or 1e-6) * math.max(math.abs(b), 1e-12) end

local ES, CH
for i, p in ipairs(H.plantillas) do if p[1] == "Proyecto de Dinámica: Edificio esbelto" then ES = i elseif p[1] == "Proyecto de Dinámica: Edificio chato" then CH = i end end
T.ok(ES and CH, "están las dos plantillas")

-- (a) la miniatura no cambia las unidades ni el modelo
local u, m = U.actual, E.m
API.mini(ES, 200, 120)
T.ok(U.actual == u and E.m == m, "(a) la miniatura no cambia nada")

-- (b) los edificios de la plantilla cumplen los requisitos y vibran en X
for _, i in ipairs({ ES, CH }) do
  API.plantilla(i); API.acepta({})
  local t, mal = API.mesa_teoria(), 0
  for _, q in ipairs(t.rev) do if not q.ok then mal = mal + 1; print(q.s) end end
  T.ok(mal == 0 and U.actual == "N-cm", "(b) " .. t.nom .. " cumple los requisitos")
  T.ok(t.modos[1].pm + t.modos[2].pm > 0.99, "(b) dos modos reúnen la masa en X")
  local s = 0
  for _, q in ipairs(t.modos) do s = s + q.c[2] end
  T.ok(cerca(s, 1, 1e-3), "(b) las participaciones en el techo suman 1: " .. s)
  T.ok(E.an == nil, "(b) mirar la teoría no bloquea el modelo")
end
-- marco con vigas muy rígidas: rigidez lateral 4·12EI/h³ por nivel, k1 = k2, ω1² = 0.382·k/m
API.plantilla(CH); API.acepta({ [7] = 60, [8] = 600, [10] = 1.0, [11] = 1.0 })
do
  local t = API.mesa_teoria()
  local k = 48 * 3.5e9 * 0.006 ^ 4 / 12 / 0.16 ^ 3
  local r = API.mesa_corte(t.niv[1].M, t.niv[2].M, k, k)
  T.ok(cerca(t.modos[1].f, r.modos[1].f, 0.02), "(b) con vigas rígidas coincide con el edificio de corte: " .. t.modos[1].f .. " y " .. r.modos[1].f)
end
-- refuerzo: sube la frecuencia; en la dirección del movimiento, más
local fs = {}
for q = 1, 3 do API.plantilla(ES); API.acepta({ [6] = q }); fs[q] = API.mesa_teoria().modos[1].f end
T.ok(fs[1] < fs[2] and fs[2] < fs[3], "(b) el refuerzo sube f1")
API.plantilla(ES); local s = API.acepta({ [3] = 10 })
T.ok(s.dlg and s.dlg.msg, "(b) un nivel más corto que el refuerzo se rechaza")
API.cierra()

-- (c) ajustar E mueve la frecuencia con la raíz, y se deshace
API.plantilla(CH); API.acepta({})
local f1 = API.mesa_teoria().modos[1].f
API.mesa_E(0.81)
T.ok(cerca(API.mesa_teoria().modos[1].f, 0.9 * f1, 1e-6), "(c) f1 cambia con la raíz de E")
E.deshacer()
T.ok(cerca(API.mesa_teoria().modos[1].f, f1, 1e-9), "(c) se puede deshacer")

-- (d) retrocálculo: devuelve las rigideces de las que salieron las frecuencias
for _, q in ipairs({ { 1, 1, 2000, 2000 }, { 0.8, 1.2, 1500, 2600 }, { 1.3, 0.9, 900, 700 } }) do
  local c = API.mesa_corte(q[1], q[2], q[3], q[4])
  local r = API.mesa_retro(q[1], q[2], c.modos[1].f, c.modos[2].f)
  local hay = false
  for _, p in ipairs(r.pares) do
    if cerca(p.k1, q[3], 1e-6) and cerca(p.k2, q[4], 1e-6) then hay = true end
    local o = API.mesa_corte(q[1], q[2], p.k1, p.k2)
    T.ok(cerca(o.modos[1].f, c.modos[1].f, 1e-6) and cerca(o.modos[2].f, c.modos[2].f, 1e-6), "(d) cada par da las dos frecuencias")
  end
  T.ok(hay, "(d) recupera k1 y k2")
end
do
  local r = API.mesa_retro(1, 1, 1 / (2 * math.pi))
  T.ok(cerca(r.k, 1 / 0.38196601125, 1e-8), "(d) solo con f1: ω1² = 0.382·k/m")
  r = API.mesa_retro(1, 1, 1, 2.3)
  T.ok(#r.pares == 0 and cerca(r.min, 1 + math.sqrt(2), 1e-9), "(d) f2/f1 menor que 2.414 no tiene solución con masas iguales")
end

-- (e) transmisibilidad: un grado de libertad contra la fórmula cerrada
do
  local xi, L = 0.05, { { f = 2, c = 1, xi = 0.05 } }
  local r = API.mesa_tr_en(L, { 0.5, 2, 5 })
  for i, x in ipairs({ 0.5, 2, 5 }) do
    local b = x / 2
    T.ok(cerca(r[i], math.sqrt((1 + (2 * xi * b) ^ 2) / ((1 - b * b) ^ 2 + (2 * xi * b) ^ 2)), 1e-9), "(e) TR a " .. x .. " Hz")
  end
  local c = API.mesa_tr(L, 0, 6)
  T.ok(c.x[1] == 0 and c.x[#c.x] == 6 and #c.x == #c.y, "(e) curva completa")
  -- la respuesta en el tiempo a una mesa que oscila llega a esa misma amplitud
  local a, dt, fo, A0 = {}, 0.005, 1.5, 0.001
  local w = 2 * math.pi * fo
  for i = 1, 8001 do a[i] = -A0 * w * w * math.sin(w * (i - 1) * dt) / 9.81 end
  local h, mx = API.mesa_sismo(L, a, dt), 0
  for i = 6001, 8001 do mx = math.max(mx, math.abs(h.u[i] / 1000 + A0 * math.sin(w * (i - 1) * dt))) end
  T.ok(cerca(mx / A0, API.mesa_tr_en(L, { fo })[1], 0.01), "(e) Duhamel y TR coinciden: " .. mx / A0)
end

-- (f) la respuesta del techo es la misma que la del tiempo-historia del edificio en 3D
do
  API.plantilla(CH); API.acepta({})
  local g = V.sintetico(0.2, 6, 0.01)
  local t, L = API.mesa_teoria(), {}
  for i, q in ipairs(t.modos) do L[i] = { f = q.f, c = q.c[#q.c], xi = 0.02 } end
  local r = API.mesa_sismo(L, g.a, g.dt)
  local s = API.mesa_anima(g.a, g.dt, 0.02, "prueba")
  while s.tarea do s = API.seguir() end
  T.ok(s.res and s.res.fuente == "th" and s.anim, "(f) queda moviéndose en el dibujo")
  local h, k = V.piso(E.th, 2, "u"), V.piso(E.th, 2, "a")
  local e1, e2, m1, m2 = 0, 0, 0, 0
  for i = 1, #h do e1 = math.max(e1, math.abs(1000 * h[i] - r.u[i])); m1 = math.max(m1, math.abs(r.u[i])); e2 = math.max(e2, math.abs(k[i] - r.a[i])); m2 = math.max(m2, math.abs(r.a[i])) end
  T.ok(e1 < 1e-3 * m1 and e2 < 0.02 * m2, "(f) mismo desplazamiento y aceleración: " .. e1 / m1 .. ", " .. e2 / m2)
end

-- (g) avisos claros cuando el modelo no sirve
H.modelar(); E.abrir(require("core.modelo").nuevo("3D"))
local ok, e = pcall(API.mesa_teoria)
T.ok(not ok and type(e) == "table" and e.msg:find("Proyecto de Dinámica"), "(g) sin barras pide abrir la plantilla")
T.fin("mesa")
