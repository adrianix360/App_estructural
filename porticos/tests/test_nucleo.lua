-- Motor contra soluciones cerradas y comprobaciones cruzadas.
local T = require("util")
local M, A, I, X = require("core.modelo"), require("core.motor"), require("core.influencia"), require("core.expr")
local function res(m) local an, e = A.resolver(m); if not an then error(e.msg) end return an, A.estado(an, 1) end
local function val(an, est, k, q, x, iz) return A.valor(A.barra(an, est, k), q, x, iz) end
local function viga(L, ap) return M.viga({ nv = 1, l = L, w = 0, ap = ap }) end
-- viga simple y biempotrada
local m = viga(6, 2); m.cb = { { c = 1, b = 1, t = "w", dir = "G", w1 = 10 } }
local an, est = res(m); local EI = an.barras[1].p.EI
T.cerca(val(an, est, 1, "M", 3), 45, 1e-9, "wL²/8"); T.cerca(-val(an, est, 1, "v", 3), 5 * 10 * 6 ^ 4 / 384 / EI, 1e-9, "5wL⁴/384EI"); T.ok(an.hiper == 0, "isostática")
m.cb[1].w1, m.cb[1].w2 = 0, 12; an, est = res(m); local x = A.extremos(A.barra(an, est, 1), "M")
T.cerca(x[1], 12 * 36 / (9 * math.sqrt(3)), 1e-9, "triangular Mmáx"); T.cerca(x[2], 6 / math.sqrt(3), 1e-9, "posición")
m.nudos[1].ap, m.nudos[2].ap = { 1, 1, 1 }, { 1, 1, 1 }
m.cb = { { c = 1, b = 1, t = "P", dir = "G", p = 30, a = 2 } }; an, est = res(m)
T.cerca(val(an, est, 1, "M", 0), -30 * 2 * 16 / 36, 1e-9, "Pab²/L²"); T.cerca(val(an, est, 1, "M", 6, true), -30 * 4 * 4 / 36, 1e-9, "Pa²b/L²"); T.ok(an.hiper == 3, "g = 3")
m.cb = { { c = 1, b = 1, t = "T", ts = 30, ti = 10 } }; an, est = res(m)
T.cerca(math.abs(val(an, est, 1, "M", 3)), EI * 1e-5 * 20 / 0.5, 1e-9, "gradiente térmico"); T.cerca(val(an, est, 1, "N", 3), -an.barras[1].p.EA * 1e-5 * 20, 1e-9, "temperatura media")
m.cb = { { c = 1, b = 1, t = "f", fn = "par", q0 = 12, dir = "G" } }; an, est = res(m); T.cerca(val(an, est, 1, "M", 0), -12 * 36 / 15, 1e-9, "parábola q0L²/15")
m.cb = { { c = 1, b = 1, t = "f", fn = "sen", n = 1, q0 = 12, dir = "G" } }; an, est = res(m); T.cerca(val(an, est, 1, "M", 0), -2 * 12 * 36 / math.pi ^ 3, 1e-6, "seno 2q0L²/π³")
m.cb = {}; m.as = { { c = 1, n = 2, d = { 0, -0.01, 0 } } }; an, est = res(m); T.cerca(val(an, est, 1, "M", 0), -6 * EI * 0.01 / 36, 1e-9, "asentamiento 6EIΔ/L²")
-- equilibrio y giro de los diagramas en todos los casos de referencia
for nom, fn in pairs(require("casos")) do
  local q = fn(); local a = res(q)
  for c = 1, #q.casos do
    local s = A.estado(a, c); local f, r = A.equilibrio(a, s); local es = math.max(A.escala(a, s), 1)
    for d = 1, 3 do T.ok(math.abs(f[d] + r[d]) < 1e-6 * es * 20, nom .. ": equilibrio " .. d .. " " .. f[d] + r[d]) end
    for k, b in ipairs(a.barras) do
      local z = A.barra(a, s, k); local L = b.bi + b.Lf
      T.ok(math.abs(A.valor(z, "M", L, true) - z.fe[6]) < 1e-6 * es * 20, nom .. ": M final de la barra " .. k)
      T.ok(math.abs(A.valor(z, "v", L, true) - z.ue[5]) < 1e-9, nom .. ": cierre de la elástica " .. k)
    end
  end
end
-- dividir barras no cambia el resultado; mover nudos y reorientar tampoco
for _, nom in ipairs({ "ejercicio", "nave", "portico" }) do
  local q = require("casos")[nom](); local a, s = res(q); local r1 = A.reacciones(a, s)
  for k = 1, #q.barras do if not q.barras[k].biela and not q.barras[k].bi and not q.barras[k].bj then M.dividir(q, k, 3) end end
  a, s = res(q); local r2 = A.reacciones(a, s)
  for n, r in pairs(r1) do for d = 1, 3 do T.ok(math.abs(r[d] - r2[n][d]) < 1e-4 * math.max(A.escala(a, s), 1), nom .. ": reacción tras dividir " .. n .. " " .. r[d] .. " " .. r2[n][d]) end end
end
-- espejo: la estructura reflejada (con M.orientar) da las reacciones reflejadas
do
  local q = M.portico({ nv = 1, np = 1, l = 6, h1 = 4, h = 3, w = 0, f = 0, ap = 1 })
  q.cb = { { c = 1, b = 3, t = "w", dir = "G", w1 = 5, w2 = 20, a = 1, z = 4 }, { c = 1, b = 3, t = "P", dir = "G", p = 9, a = 1.5 }, { c = 1, b = 3, t = "M", m = 7, a = 2 }, { c = 1, b = 3, t = "T", ts = 20, ti = 5 } }
  q.barras[3].li = { nil, nil, 5000 }
  local a, s = res(q); local r = A.reacciones(a, s)
  for _, n in ipairs(q.nudos) do n.x = 6 - n.x end
  q.cb[3].m = -7; q.cb[4].ts, q.cb[4].ti = 5, 20      -- ts es la cara +y', que gira con la barra
  M.orientar(q); a, s = res(q); local z = A.reacciones(a, s)
  for n, v in pairs(r) do T.cerca(z[n][1], -v[1], 1e-6, "espejo Rx"); T.cerca(z[n][2], v[2], 1e-6, "espejo Ry"); T.cerca(z[n][3], -v[3], 1e-6, "espejo M") end
end
-- lineas de influencia: iguales a poner la carga unitaria; HL-93 en viga simple de 20 m
m = M.puente({ l = { 20, 25, 20 } }); an = res(m); local cam = I.camino(an, M.camino(m))
for _, ef in ipairs({ { t = "R", n = 2, d = 2 }, { t = "M", b = 1, x = 8 }, { t = "V", b = 2, x = 10 }, { t = "M", b = 2, x = 0 } }) do
  local li = I.linea(an, cam, ef)
  for _, s in ipairs({ 5, 27, 33.3, 60 }) do
    local q = M.puente({ l = { 20, 25, 20 } }); q.casos[1].pp = 0
    local k = s <= 20 and 1 or s <= 45 and 2 or 3
    q.cb = { { c = 1, b = k, t = "P", dir = "G", p = 1, a = s - ({ 0, 20, 45 })[k] } }
    local a, e = res(q)
    local v = ef.t == "R" and A.reacciones(a, e)[2][2] or val(a, e, ef.b, ef.t, ef.x)
    T.ok(math.abs(I.eta(li, s) - v) < 1e-8, "influencia " .. ef.t .. " en " .. s)
  end
end
m = M.puente({ l = { 20 } }); an = res(m); cam = I.camino(an, M.camino(m))
local li = I.linea(an, cam, { t = "M", b = 1, x = 10 })
T.cerca(I.peor(li, m.trenes[1], 1, true).v, 1.33 * (145 * 5 + 180 * 2.85) + 9.3 * 400 / 8, 1e-6, "HL-93 en 20 m")
-- segundo orden: voladizo con axial (exacto) y carga critica de Euler
m = M.nuevo(); M.barra(m, M.nudo(m, 0, 0), M.nudo(m, 0, 4), 2); m.nudos[1].ap = { 1, 1, 1 }
m.cn = { { c = 1, n = 2, f = { 10, -3000, 0 } } }; M.dividir(m, 1, 4)
an = res(m); EI = an.barras[1].p.EI
T.cerca(A.critico(an, { 1, 0 }), math.pi ^ 2 * EI / 64 / 3000, 1e-3, "carga crítica")
m.op.pd = { on = true, f = { 1, 0 } }; an, est = res(m); local k = math.sqrt(3000 / EI)
T.cerca(math.abs(A.reacciones(an, est)[1][3]), 10 * math.tan(4 * k) / k, 1e-3, "P-Delta")
-- errores claros
m = M.viga({ nv = 1, l = 5, w = 1, ap = 3 }); m.nudos[2].ap = { 0, 1, 0 }; local a, e = A.resolver(m); T.ok(not a and e.msg, "inestable: " .. tostring(e and e.msg))
-- expresiones y combinaciones
T.cerca(X.compilar("2x^2+sin(pi*x)-(x-1)/2")(0.5), 0.5 + 1 + 0.25, 1e-12, "expresión"); T.ok(not X.compilar("2+*x"), "expresión mala")
m = M.nuevo(); m.casos[3] = { nom = "CS", tipo = "CS" }; local r = M.generar_combos(m, "CR", 0.5)
T.ok(#r == 6 and r[3].f[1] == 1.05 and r[3].f[2] == 0.5 and r[3].f[3] == 1 and r[6].f[3] == -1, "combinaciones de Costa Rica")
T.fin("test_nucleo")
