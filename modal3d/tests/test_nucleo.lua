-- Comprobaciones con solucion exacta y de equilibrio
local T, C = require("util"), require("casos")
local A, M = require("core.analisis"), require("core.modelo")
local function vacio(tipo)
  local m = M.nuevo(tipo); m.casos = { { nom = "A", pp = 0 } }; m.pisos = {}; m.masa = { 1 }; m.sin_cortante = true
  m.mats[1].E = 2e7; m.secs[1] = { nom = "s", forma = "gen", A = 0.1, I3 = 1e-3, I2 = 5e-4, J = 1e-3, mat = 1 }
  return m
end
-- viga biempotrada con carga uniforme: M = wL2/12 y wL2/24; V = wL/2
local m = vacio()
local a, b = M.nudo(m, 0, 0, 0), M.nudo(m, 6, 0, 0)
local c = M.nudo(m, 3, 0, 0)
M.barra(m, a, c, 1); M.barra(m, c, b, 1); M.empotrar(m)
m.nudos[c].ap = nil
m.cb = { { c = 1, b = 1, t = "w", dir = "G", w1 = 10 }, { c = 1, b = 2, t = "w", dir = "G", w1 = 10 } }
local an = assert(A.resolver(m))
local rb = A.barra(an, A.estado(an, 1), 1)
local N, V2, V3, Tq, M2, M3 = A.esf(rb, 0)
T.cerca(V2, 30, 1e-9, "V biempotrada"); T.cerca(M3, -30, 1e-9, "M extremo")
T.cerca(select(6, A.esf(rb, 3)), 15, 1e-9, "M centro")
T.cerca(A.desp(an, A.estado(an, 1), c)[3], -10 * 6 ^ 4 / (384 * 2e7 * 1e-3), 1e-9, "flecha")
-- la misma en Y: flexion en el eje debil, M2
m.cb[1].dir, m.cb[2].dir = "Y", "Y"
an = assert(A.resolver(m)); rb = A.barra(an, A.estado(an, 1), 1)
T.cerca(math.abs(select(5, A.esf(rb, 0))), 30, 1e-9, "M2 extremo")
T.cerca(A.desp(an, A.estado(an, 1), c)[2], 10 * 6 ^ 4 / (384 * 2e7 * 5e-4), 1e-9, "flecha debil")
-- columna: eje 2 = +X, la carga lateral en X da M3
m = vacio(); a, b = M.nudo(m, 0, 0, 0), M.nudo(m, 0, 0, 4); M.barra(m, a, b, 1); M.empotrar(m)
m.cn = { { c = 1, n = b, f = { 5, 0, -100, 0, 0, 7 } } }
an = assert(A.resolver(m)); rb = A.barra(an, A.estado(an, 1), 1)
N, V2, V3, Tq, M2, M3 = A.esf(rb, 0)
T.cerca(N, -100, 1e-9, "N columna"); T.cerca(math.abs(M3), 20, 1e-9, "M3 columna"); T.cerca(math.abs(Tq), 7, 1e-9, "T columna")
T.cerca(A.desp(an, A.estado(an, 1), b)[1], 5 * 64 / (3 * 2e4), 1e-9, "ux")
-- cortante: flecha adicional PL/GAs
m.sin_cortante = nil; m.secs[1].As2 = 0.08
an = assert(A.resolver(m))
T.cerca(A.desp(an, A.estado(an, 1), b)[1], 5 * 64 / (3 * 2e4) + 5 * 4 / (2e7 / 2.4 * 0.08), 1e-9, "ux con cortante")
-- P-Delta contra la solucion exacta H (tan(kL) - kL)/(k P)  (un elemento por metro)
m = vacio(); local ant = M.nudo(m, 0, 0, 0)
for i = 1, 8 do local n = M.nudo(m, 0, 0, i / 2); M.barra(m, ant, n, 1); ant = n end
M.empotrar(m); m.cn = { { c = 1, n = ant, f = { 5, 0, -1000, 0, 0, 0 } } }; m.pd = { on = true, f = { 1 } }
an = assert(A.resolver(m))
local k = math.sqrt(1000 / 2e4)
T.cerca(A.desp(an, A.estado(an, 1), ant)[1], 5 * (math.tan(4 * k) - 4 * k) / (k * 1000), 1e-4, "P-Delta")
m.cn[1].f[3] = -4000                         -- Pcr = pi2 EI/(4 L2) = 3084
local r, e = A.resolver(m)
T.ok(not r and e.msg:find("pandea"), "pandeo detectado")
-- inestabilidad
m = vacio(); a, b = M.nudo(m, 0, 0, 0), M.nudo(m, 4, 0, 0); M.barra(m, a, b, 1); m.nudos[a].ap = { 1, 1, 1, 0, 0, 0 }
r, e = A.resolver(m); T.ok(not r and e.msg:find("inestable"), "mecanismo")
-- lamina en voladizo, flexion en el plano con un solo elemento (modos incompatibles): PL3/3EI
m = vacio(); m.mats[1].nu = 0; m.esps = { { nom = "t", t = 0.2, mat = 1 } }
local n = { M.nudo(m, 0, 0, 0), M.nudo(m, 1, 0, 0), M.nudo(m, 1, 0, 5), M.nudo(m, 0, 0, 5) }
M.lamina(m, n[1], n[2], n[3], n[4], 1); M.empotrar(m)
m.cn = { { c = 1, n = n[3], f = { 0, 0, 50, 0, 0, 0 } }, { c = 1, n = n[4], f = { 0, 0, -50, 0, 0, 0 } } }
an = assert(A.resolver(m))
T.cerca(math.abs(A.desp(an, A.estado(an, 1), n[3])[1]), 50 * 25 / (2 * 2e7 * 0.2 / 12), 0.03, "muro a flexion")
local s = A.lamina(an, A.estado(an, 1), 1, 1, 0)
T.cerca(math.abs(s[2]), 300, 0.03, "F22 de borde (6M/b2)")
-- lamina: franja de placa en voladizo con carga uniforme
m = vacio(); m.esps = { { nom = "t", t = 0.2, mat = 1 } }; m.mats[1].nu = 0
local l = M.lamina(m, M.nudo(m, 0, 0, 0), M.nudo(m, 1, 0, 0), M.nudo(m, 1, 0, 3), M.nudo(m, 0, 0, 3), 1)
m.ca = { { c = 1, l = 1, q = 10, dir = "Y" } }
M.dividir_lamina(m, 1, 2, 12); M.empotrar(m)
an = assert(A.resolver(m)); local est = A.estado(an, 1)
T.cerca(A.desp(an, est, M.nudo_en(m, 1, 0, 3))[2], 10 * 81 / (8 * 2e7 * 0.008 / 12), 0.015, "placa en voladizo")
s = A.lamina(an, est, 1, 0, 0)
T.cerca(math.abs(s[5]), 10 * 2.875 ^ 2 / 2, 0.02, "M22"); T.cerca(math.abs(s[8]), 10 * 2.875, 0.02, "V23")
-- equilibrio global: suma de reacciones = cargas, en todos los modelos
for _, nom in ipairs({ "edificio", "edificio_l", "muros", "portico", "armadura", "parrilla", "muro", "nave", "torre" }) do
  m = C[nom](); an = assert(A.resolver(m))
  for q = 1, #m.casos do
    est = A.estado(an, q)
    local S, P = { 0, 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0, 0 }
    local function mas(Z, n, f, w)
      local o = m.nudos[n]
      for d = 1, 3 do Z[d] = Z[d] + w * f[d] end
      Z[4] = Z[4] + w * (f[4] + o[2] * f[3] - o[3] * f[2]); Z[5] = Z[5] + w * (f[5] + o[3] * f[1] - o[1] * f[3])
      Z[6] = Z[6] + w * (f[6] + o[1] * f[2] - o[2] * f[1])
    end
    for n, f in pairs(A.reacciones(an, est)) do mas(S, n, f, 1) end
    for n, f in pairs(an.fn[q]) do mas(P, n, f, 1) end
    for _, b in ipairs(an.barras) do
      local g = b.cg[q]
      if g then
        local B = require("core.barra")
        local f = B.nodales(g.lis, b.p, b.Lf, b.cer); B.f_nudo(f, b.bi, b.bj)
        if g.rig then for z = 1, 12 do f[z] = f[z] + g.rig[z] end end
        f = B.vec_global(f, b.R); mas(P, b.i, f, 1)
        mas(P, b.j, { f[7], f[8], f[9], f[10], f[11], f[12] }, 1)
      end
    end
    local esc = 0
    for d = 1, 6 do esc = math.max(esc, math.abs(P[d])) end
    local fuera = { XZ = { 1, 3, 5 }, XY = { 3, 4, 5 } }
    for _, d in ipairs(fuera[m.tipo] or { 1, 2, 3, 4, 5, 6 }) do
      T.ok(math.abs(S[d] + P[d]) < 1e-7 * esc + 1e-9, nom .. " equilibrio caso " .. q .. " gdl " .. d .. ": " .. S[d] .. " " .. P[d])
    end
  end
  -- esfuerzos en j por estatica = fuerzas de extremo j
  est = A.estado(an, 1)
  local mal = 0
  for i = 1, #an.barras do
    rb = A.barra(an, est, i)
    local N, V2, V3, T_, M2, M3 = A.esf(rb, rb.L)
    local f = rb.fe
    local x = math.abs(N - f[7]) + math.abs(V2 + f[8]) + math.abs(V3 + f[9]) + math.abs(M2 + f[11]) + math.abs(M3 - f[12])
    if x > 1e-6 * (1 + math.abs(f[7]) + math.abs(f[12])) then mal = mal + 1 end
  end
  T.ok(mal == 0, nom .. ": " .. mal .. " barras no cierran en j")
end
-- peso y masa del edificio: 4 paneles de 6x5 por piso
m = C.edificio(); an = assert(A.resolver(m))
local W = 3 * 120 * (3 + 0.15 * 24) + 9 * 0.16 * 24 * 9.5 + 3 * (6 * 6 + 6 * 5) * 0.125 * 24
local Rz = 0
for _, f in pairs(A.reacciones(an, A.estado(an, 1))) do Rz = Rz + f[3] end
T.cerca(Rz, W, 1e-9, "peso del edificio")
T.cerca(an.masa_tot * 9.81, W + 0.15 * 3 * 120 * 2, 1e-9, "masa del edificio")
T.fin("test_nucleo")
