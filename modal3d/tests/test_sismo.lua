-- Espectral, estatico, rigidez lateral, un grado de libertad y tiempo-historia
local T, C = require("util"), require("casos")
local A, MO, S = require("core.analisis"), require("core.modal"), require("core.sismo")
local L, V, M = require("core.lateral"), require("core.vibra"), require("core.modelo")
local m = C.edificio()
local an = assert(A.resolver(m)); local mod = assert(MO.modos(an, 9))
-- con todos los modos: masa efectiva 100 % y, con Sa constante y suma directa, V = M Sa
local s = { 0, 0, 0 }
for k = 1, 9 do for d = 1, 3 do s[d] = s[d] + mod.pm[k][d] end end
T.cerca(s[1], 1, 1e-9, "masa efectiva X"); T.cerca(s[2], 1, 1e-9, "masa efectiva Y")
local r = S.espectral(an, mod, function() return 0.2 end, { xi = 0.05, comb = "SRSS" })
local v = 0
for k = 1, 9 do v = v + r[1].Vk[k] end
T.cerca(v, mod.tot[1] * 9.81 * 0.2, 1e-9, "suma de cortantes modales")
T.cerca(r[1].pisos[1].V, r[1].V, 1e-9, "cortante del piso 1 = basal")
-- cortante basal con las columnas de la base (edificio simetrico, modos por direccion)
local vb = {}
for k = 1, 9 do
  local z = 0
  for e = 1, #an.barras do
    local b = an.barras[e]
    if m.nudos[b.i][3] == 0 then local _, v2 = A.esf(A.barra(an, { u = mod.phi[k], f = {} }, e), 0); z = z + v2 * r[1].q[k] end
  end
  vb[k] = z
end
T.cerca(S.combinar(r.rho, vb), r[1].V, 1e-6, "cortante basal por columnas")
local cq = S.rho(mod, 0.05, "CQC")
T.cerca(cq[1][2], cq[2][1], 1e-12, "CQC simetrica"); T.ok(cq[1][2] > 0.3 and cq[1][2] < 1, "CQC de modos cercanos")
-- estatico: suma de fuerzas y periodo de Rayleigh cercano al modal
local e = S.estatico(an, 500, 1, 0)
T.cerca(e.F[1] + e.F[2] + e.F[3], 500, 1e-9, "V estatico"); T.cerca(e.pisos[1].V, 500, 1e-9, "V piso 1")
T.ok(math.abs(e.T / mod.T[1] - 1) < 0.02 or math.abs(e.T / mod.T[2] - 1) < 0.02, "Rayleigh " .. e.T)
local R0 = 0
for _, f in pairs(A.reacciones(an, e.est)) do R0 = R0 + f[1] end
T.cerca(R0, -500, 1e-8, "reaccion del estatico")
-- rigidez lateral: edificio simetrico, centro de rigidez = centro; periodos casi iguales a los 3D
local ed = assert(L.edificio(m, an))
T.cerca(ed.cr[1].x, 6, 1e-6, "CR x"); T.cerca(ed.cr[2].y, 5, 1e-6, "CR y")
T.cerca(ed.T3[1], mod.T[1], 1e-9, "T de la flexibilidad 3D")
for k = 1, 3 do T.ok(math.abs(ed.T[k] / mod.T[k] - 1) < 0.04, "T porticos " .. k .. ": " .. ed.T[k] .. " vs " .. mod.T[k]) end
for i = 1, 9 do for j = 1, 9 do T.ok(math.abs(ed.K[i][j] - ed.K[j][i]) < 1e-5 * ed.K[9][9], "K simetrica") end end
-- un grado de libertad contra soluciones cerradas
local w, xi = math.sqrt(100), 0.05
local g = assert(V.un_gdl({ m = 1, k = 100, xi = xi, u0 = 0.01, v0 = 0.05, carga = 1, dt = 0.02, tf = 2 }))
local t = 1.5
local wd = w * math.sqrt(1 - xi * xi)
T.cerca(g.u[76], math.exp(-xi * w * t) * (0.01 * math.cos(wd * t) + (0.05 + xi * w * 0.01) / wd * math.sin(wd * t)), 1e-10, "libre")
g = V.un_gdl({ m = 1, k = 100, xi = xi, u0 = 0, v0 = 0, carga = 3, P0 = 5, dt = 0.01, tf = 1 })
T.cerca((V.maximo(g.u)), 0.05 * (1 + math.exp(-xi * math.pi / math.sqrt(1 - xi * xi))), 1e-3, "escalon")
g = V.un_gdl({ m = 1, k = 100, xi = xi, u0 = 0, v0 = 0, carga = 2, P0 = 5, wf = 8, dt = 0.005, tf = 20 })
local mx = 0
for i = 3500, #g.u do mx = math.max(mx, math.abs(g.u[i])) end
T.cerca(mx, 0.05 * g.Rd, 1e-3, "armonica permanente")
-- edificio de corte de 2 pisos iguales: w = 0.618, 1.618 sqrt(k/m)
local c = V.corte({ 2, 2 }, { 800, 800 })
T.cerca(c.w[1], 20 * 0.6180339887, 1e-9, "corte w1"); T.cerca(c.w[2], 20 * 1.6180339887, 1e-9, "corte w2")
T.cerca(c.Me[1] + c.Me[2], 4, 1e-9, "corte masa efectiva")
-- acelerograma y tiempo-historia
local ag = V.sintetico(0.3, 10, 0.01)
local q = V.calidad(ag); T.cerca(q.pga, 0.3, 1e-9, "PGA"); T.ok(q.d595 > 2 and q.d595 < 10, "D5-95")
local h = V.historia(an, mod, ag, 0.05, 1)
local u1, vv = V.piso(h, 1, "u"), V.piso(h, 1, "V")
-- V en el instante i = cortante de las columnas de la base
local i = select(2, V.maximo(vv))
local est, z = V.estado(h, i), 0
for k = 1, #an.barras do local b = an.barras[k]; if m.nudos[b.i][3] == 0 then z = z + select(2, A.esf(A.barra(an, est, k), 0)) end end
T.cerca(math.abs(z), math.abs(vv[i]), 1e-6, "V(t) por columnas")
-- techo: aceleracion absoluta = la de equilibrio con el cortante del ultimo piso (sin amortiguamiento)
h = V.historia(an, mod, ag, 0, 1)
local a3, v3 = V.piso(h, 3, "a"), V.piso(h, 3, "V")
i = select(2, V.maximo(v3))
T.cerca(-a3[i] * 9.81 * an.dia[3].M, v3[i], 1e-6, "a absoluta del techo")
T.fin("test_sismo")
