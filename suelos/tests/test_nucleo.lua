-- Pruebas numericas: valores publicados, soluciones cerradas y casos hechos a mano.
local T = require("util")
local M = require("core.modulos")
local U = require("core.unid")
local C = require("core.curva")
local F = require("core.franjas")
local function R_(id, u, c, t) M.datos[id] = { u = u, c = c or {}, t = t or {} }; return M.calcular(id) end
local function dato(R, sim) for _, s in ipairs(R.sec) do if s.sim == sim then return tonumber(s.val) or s.val end end end
local function resuelto(R, q) return T.ok(R:estado() == "RESUELTO", q .. ": " .. R:estado() .. " " .. (R.mal or table.concat(R.faltan, "; "))) end
local function es(R, e, q) T.ok(R:estado() == e, q .. ": se esperaba " .. e .. " y dio " .. R:estado()) end

-- ------------------------------------------------------------ unidades
for _, s in ipairs(U.sis) do for _, k in ipairs({ "masa", "vol", "dens", "lon", "area", "esf", "k", "q" }) do
  for _, z in ipairs(U.sis) do T.cerca(U.conv(U.conv(7.3, k, s.id, z.id), k, z.id, s.id), 7.3, 1e-12, "ida y vuelta " .. k) end
  -- cada sistema es coherente: masa/volumen = densidad
  T.cerca(U.factor(s.id, "masa") / U.factor(s.id, "vol"), U.factor(s.id, "dens"), 1e-6, "coherencia " .. s.id)
end end
T.cerca(U.agua("kn"), 9.81, 1e-12, "γw kN/m³"); T.cerca(U.agua("lab"), 1, 1e-12, "ρw"); T.cerca(U.agua("ing"), 62.428, 1e-5, "γw pcf"); T.cerca(U.agua("t"), 1, 1e-12, "γw t/m³")
T.cerca(U.conv(1, "esf", "ing", "kn"), 0.04788026, 1e-6, "psf a kPa")
T.ok(U.N(0.00012345) == "1.234e-4" or U.N(0.00012345) == "1.235e-4", "N pequeño " .. U.N(0.00012345)); T.ok(U.N(100) == "100" and U.N(-0.0000000000000001) == "0" and U.N(12.5) == "12.5", "N")

-- ------------------------------------------------------------ fases
local fx = M.por.FA4
local FU = require("mod.fases").REG
-- cada regla contra un suelo real completo, y su texto evaluado contra su funcion
local v = { A = 1, Gs = 2.7, e = 0.8, w = 0.2 }
v.n = v.e / (1 + v.e); v.S = v.w * v.Gs / v.e; v.Vt = 3; v.Vs = v.Vt / (1 + v.e); v.Vv = v.Vt - v.Vs; v.Vw = v.S * v.Vv; v.Va = v.Vv - v.Vw
v.Ms = v.Vs * v.Gs; v.Mw = v.Vw; v.Mt = v.Ms + v.Mw; v.r = v.Mt / v.Vt; v.rd = v.Ms / v.Vt; v.rs = v.rd + v.n; v.rb = v.rs - 1; v.na = v.Va / v.Vt
for i, r in ipairs(FU) do
  local q = r[1] .. " (regla " .. i .. ")"
  T.cerca(r[3](v), v[r[1]], 1e-10, q)
  local s = r[4]:gsub("{(%w+)}", function(k) return "(" .. string.format("%.17g", v[k]) .. ")" end):gsub("·", "*"):gsub("−", "-")
  T.cerca(assert(loadstring("return " .. s))(), v[r[1]], 1e-10, q .. " texto")
  local usa = {}; for k in r[4]:gmatch("{(%w+)}") do if k ~= "A" then usa[k] = true end end
  for _, k in ipairs(r[2]) do T.ok(usa[k], q .. " usa " .. k); usa[k] = nil end
  T.ok(next(usa) == nil, q .. " no usa datos sin declarar")
end
-- todo par o trio de datos que cierra debe devolver el mismo suelo
local K = { "Gs", "e", "n", "w", "S", "na", "r", "rd", "rs" }
local P = { n = 100, w = 100, S = 100, na = 100 }
local cuenta = 0
for a = 1, #K do for b = a + 1, #K do for d = b + 1, #K do
  local c = {}; for _, k in ipairs({ K[a], K[b], K[d] }) do c[k] = v[k] * (P[k] or 1) end
  local R = R_("FA4", "lab", c)
  T.ok(not R.mal, "terna " .. K[a] .. K[b] .. K[d] .. ": " .. (R.mal or ""))
  if R:estado() == "RESUELTO" then cuenta = cuenta + 1; for _, k in ipairs(K) do T.cerca(R.v[k], v[k], 1e-6, "terna " .. K[a] .. "," .. K[b] .. "," .. K[d] .. " -> " .. k) end end
end end end
T.ok(cuenta > 50, "ternas resueltas: " .. cuenta)
-- caso de la referencia: e = 1, Sr = 70 %, Gs = 2.7
local R = R_("FA4", "lab", { e = 1, S = 70, Gs = 2.7 }); resuelto(R, "fases")
T.cerca(R.v.w, 0.2592593, 1e-6, "w"); T.cerca(R.v.r, 1.7, 1e-9, "ρ"); T.cerca(R.v.rd, 1.35, 1e-9, "ρd"); T.cerca(R.v.rs, 1.85, 1e-9, "ρsat")
R = R_("FA4", "lab", { Gs = 2.7, w = 18 }); es(R, "FALTA DATO", "Gs y w"); T.ok(R.sugerir:find("e, n, Sr"), "sugiere: " .. R.sugerir)
es(R_("FA4", "lab", { e = 0.8, n = 30 }), "INCOMPATIBLE", "e y n que se contradicen"); es(R_("FA4", "lab", { Gs = 2.7, w = 40, e = 0.8 }), "INCOMPATIBLE", "Sr mayor que 100")
R = R_("FA1", "lab", nil, { l = { { t = 20, h = 120, s = 100 }, { t = 20, h = 124, s = 100 } } }); T.cerca(R.v.w, 27.5, 1e-9, "humedad promedio")
R = R_("FA2", "lab", { ms = 60, m1 = 674.2, m2 = 711.7, T = 20 }); T.cerca(R.v.Gs, 60 / 22.5, 1e-9, "Gs")
R = R_("FA2", "lab", { ms = 60, m1 = 674.2, m2 = 711.7, T = 30 }); T.cerca(R.v.Gs, 60 / 22.5 * 0.99744, 2e-5, "K de ASTM D854 a 30 °C")
R = R_("FA5", "kn", { op = 1, r = 19, V = 1, w1 = 5, w2 = 9 }); T.cerca(dato(R, "Volumen"), 19 / 1.05 * 0.04 / 9.81 * 1000, 1e-4, "agua por añadir en L")
R = R_("FA6", "lab", { op = 1, emax = 0.86, emin = 0.48, e = 0.61 }); T.cerca(dato(R, "Dr"), 65.789, 1e-4, "Dr por vacíos")
-- Dr por densidad = Dr por vacios
local function dn(e) return 2.65 / (1 + e) end
R = R_("FA6", "lab", { op = 2, dmin = dn(0.86), dmax = dn(0.48), d = dn(0.61) }); T.cerca(dato(R, "Dr"), 65.789, 1e-4, "Dr por densidad")
R = R_("FA3", "lab", { op = 1, m = 412.6, mp = 440.2, ms = 187.4 }); T.cerca(dato(R, "ρ"), 412.6 / (252.8 - 27.6 / 0.9), 1e-4, "parafina")

-- ------------------------------------------------------------ granulometria
local function tam(mm) return F.ind[mm] end
local t = { [tam(50)] = { v = 0 }, [tam(25)] = { v = 900 }, [tam(9.5)] = { v = 1750 }, [tam(4.75)] = { v = 600 }, [tam(2)] = { v = 520 }, [tam(0.425)] = { v = 600 }, [tam(0.075)] = { v = 350 } }
R = R_("GR1", "lab", { op = 1, fondo = 480 }, { t = t }); resuelto(R, "tamizado")
T.cerca(R.v.P4, 37.5, 1e-9, "P4"); T.cerca(R.v.P200, 9.2308, 1e-5, "P200"); T.cerca(R.v.d10, 0.0914, 1e-3, "D10"); T.cerca(R.v.d30, 2.48, 2e-3, "D30"); T.cerca(R.v.d60, 13, 3e-3, "D60"); T.cerca(R.v.cu, 142, 3e-3, "Cu"); T.cerca(R.v.cc, 5.18, 2e-3, "Cc")
-- los mismos porcentajes escritos directamente dan lo mismo
local t2 = {}; for _, q in ipairs(R.v.p) do t2[tam(q[1])] = { v = q[2] } end
local R2 = R_("GR1", "lab", { op = 2 }, { t = t2 }); for _, k in ipairs({ "d10", "d30", "d60", "cu", "cc", "P4", "P200" }) do T.cerca(R2.v[k], R.v[k], 1e-9, "% que pasa: " .. k) end
-- fraccionado: porcion de la mitad de la parte fina
local t3 = {}; for i, q in pairs(t) do t3[i] = { v = F.tam[i][2] < 4.75 and q.v / 2 or q.v } end
R2 = R_("GR1", "lab", { op = 1, fondo = 240, frac = 975, ftot = 1950 }, { t = t3 }); T.cerca(R2.v.P200, R.v.P200, 1e-9, "fraccionado")
-- correccion por mayor a 3": curva al doble
R2 = R_("GR1", "lab", { op = 1, fondo = 0 }, { t = { [1] = { v = 500 }, [tam(4.75)] = { v = 250 }, [tam(0.075)] = { v = 250 } } }); T.cerca(R2.v.P4, 50, 1e-9, "corrección por 3 pulgadas")
-- modulo de finura a mano: acumulados 0, 3, 15, 35, 60, 85, 97 -> 2.95
R2 = R_("GR1", "lab", { op = 2, fr = 12 }, { t = { [tam(9.5)] = { v = 100 }, [tam(4.75)] = { v = 97 }, [tam(2.36)] = { v = 85 }, [tam(1.18)] = { v = 65 }, [tam(0.6)] = { v = 40 }, [tam(0.3)] = { v = 15 }, [tam(0.15)] = { v = 3 }, [tam(0.075)] = { v = 1 } } })
T.cerca(R2.v.mf, 2.95, 1e-9, "módulo de finura"); T.ok(R2.titular == "Cumple Arena (C33)", "arena C33: " .. R2.titular)
es(R_("GR1", "lab", { op = 1, fondo = 0, ini = 100 }, { t = t }), "INCOMPATIBLE", "masa inicial menor que la suma")
for _, f in ipairs(F.lista) do for k = 1, #f.lim, 3 do T.ok(F.ind[f.lim[k]] and f.lim[k + 1] <= f.lim[k + 2] and (k == 1 or f.lim[k] < f.lim[k - 3] and f.lim[k + 1] <= f.lim[k - 2] and f.lim[k + 2] <= f.lim[k - 1]), f.nom .. " fila " .. (k + 2) / 3) end end
-- mezcla: solucion comprobada por barrido
M.cargar_ejemplo("GR5", 1); R = M.calcular("GR5"); resuelto(R, "mezcla")
do
  local L, lo, hi = F.get(5).lim, 2, -1
  local A = { [50] = { 100, 100 }, [25] = { 78, 100 }, [19] = { 62, 100 }, [9.5] = { 38, 92 }, [4.75] = { 24, 78 }, [0.075] = { 2, 11 } }
  for i = 0, 100000 do local a, ok = i / 100000, true; for _, l in ipairs(L) do local p = a * A[l[1]][1] + (1 - a) * A[l[1]][2]; if p < l[2] - 1e-9 or p > l[3] + 1e-9 then ok = false end end; if ok then lo, hi = math.min(lo, a), math.max(hi, a) end end
  T.ok(R.titular:find("A 44.4 %%") and math.abs(lo - 0.4444) < 1e-3, "mezcla de costo mínimo " .. R.titular .. " / barrido " .. lo .. " a " .. hi)
end

-- ------------------------------------------------------------ plasticidad
-- recta exacta w = 55 - 12 log N
local l = {}; for i, n in ipairs({ 16, 21, 28, 34 }) do l[i] = { n = n, w = 55 - 12 * math.log(n) / math.log(10) } end
R = R_("PL1", "lab", { op = 2, np = 1 }, { l = l, p = { { w = 22 } } }); T.cerca(R.v.LL, 55 - 12 * math.log(25) / math.log(10), 1e-9, "LL"); T.cerca(dato(R, "IF"), 12, 1e-6, "IF")
R = R_("PL1", "lab", { op = 2, np = 1 }, { l = { { n = 20, w = 40 } }, p = { { w = 22 } } }); T.cerca(R.v.LL, 40 * 0.8 ^ 0.121, 1e-9, "LL de un punto (ASTM D4318: k = 0.973)"); T.cerca(R.v.LL / 40, 0.973, 1e-3, "k a 20 golpes")
R = R_("PL4", "lab", { op = 2, ms = 23.32, mh = 23.32 * 1.2620069, vi = 17.02214, vf = 13.51808 }); T.cerca(dato(R, "LC"), 11.1747, 1e-4, "límite de contracción")

-- ------------------------------------------------------------ clasificacion
local function sucs(F_, P4, cu, cc, LL, LP, org) return R_("CL1", "lab", { F = F_, P4 = P4, cu = cu, cc = cc, np = LL and 1 or 2, LL = LL, LP = LP, org = org or 1 }) end
for _, q in ipairs({
  { "GW", "Grava bien graduada", 2, 15, 6, 2 }, { "GP", "Grava mal graduada con arena", 3, 40, 3, 2 }, { "SW", "Arena bien graduada", 2, 95, 7, 1.5 }, { "SP", "Arena mal graduada", 2, 95, 5, 1.5 }, { "SP", "Arena mal graduada con grava", 3, 80, 8, 4 },
  { "SC-SM", "Arena limo-arcillosa con grava", 13, 80, nil, nil, 25, 19 }, { "GM", "Grava limosa con arena", 20, 50, nil, nil }, { "GC", "Grava arcillosa", 25, 39, nil, nil, 40, 20 }, { "SM", "Arena limosa", 30, 90, nil, nil, 45, 35 }, { "SC", "Arena arcillosa", 30, 90, nil, nil, 60, 25 },
  { "GW-GM", "Grava bien graduada con limo", 8, 20, 10, 2 }, { "GP-GC", "Grava mal graduada con arcilla y arena", 10, 40, 2, 2, 40, 20 }, { "SP-SM", "Arena mal graduada con limo", 7, 97, 3, 1 },
  { "ML", "Limo", 90, 100, nil, nil, 40, 32 }, { "CL", "Arcilla de baja plasticidad con arena", 80, 100, nil, nil, 40, 20 }, { "CL-ML", "Arcilla limosa", 90, 100, nil, nil, 24, 18 }, { "MH", "Limo elástico arenoso", 60, 95, nil, nil, 70, 45 }, { "CH", "Arcilla de alta plasticidad gravosa", 60, 70, nil, nil, 70, 30 },
  { "OL", "Arcilla orgánica", 95, 100, nil, nil, 40, 20, 2 }, { "OH", "Limo orgánico", 95, 100, nil, nil, 80, 55, 2 } }) do
  R = sucs(q[3], q[4], q[5], q[6], q[7], q[8], q[9]); resuelto(R, q[1])
  T.ok(R.v.sim == q[1] and R.v.nom == q[2], "SUCS " .. q[1] .. ", " .. q[2] .. ": dio " .. tostring(R.v.sim) .. ", " .. tostring(R.v.nom))
end
es(sucs(8, 90, nil, nil, 30, 20), "FALTA DATO", "SUCS sin Cu"); es(sucs(90, 80), "INCOMPATIBLE", "N°200 mayor que N°4")
for _, q in ipairs({ { "A-1-a", 0, 40, 20, 10 }, { "A-1-b", 0, 80, 45, 20, 20, 15 }, { "A-3", 0, 100, 60, 5 }, { "A-2-4", 0, 80, 60, 30, 30, 22 }, { "A-2-5", 0, 80, 60, 30, 45, 38 }, { "A-2-6", 1, 80, 60, 30, 35, 20 }, { "A-2-7", 2, 80, 60, 30, 50, 35 },
  { "A-4", 5, 90, 80, 60, 30, 22 }, { "A-5", 7, 90, 80, 60, 55, 47 }, { "A-6", 11, 90, 80, 70, 35, 18 }, { "A-7-5", 0, 90, 80, 60, 60, 35 }, { "A-7-6", 30, 95, 90, 80, 60, 25 } }) do
  R = R_("CL2", "lab", { P10 = q[3], P40 = q[4], F = q[5], np = q[6] and 1 or 2, LL = q[6], LP = q[7] }); resuelto(R, q[1])
  T.ok(R.v.g == q[1], "AASHTO " .. q[1] .. ": dio " .. tostring(R.v.g))
  local F_, LL, IP = q[5], q[6] or 0, q[6] and q[6] - q[7] or 0
  local ig = q[1]:find("^A%-2%-[67]") and 0.01 * (F_ - 15) * (IP - 10) or F_ > 35 and (F_ - 35) * (0.2 + 0.005 * (LL - 40)) + 0.01 * (F_ - 15) * (IP - 10) or 0
  T.ok(R.v.IG == math.max(0, math.floor(ig + 0.5)), q[1] .. ": IG " .. R.v.IG .. " contra " .. ig)
end
T.ok(R.v.IG == 30, "A-7-6 (30)")

-- ------------------------------------------------------------ compactacion
R = R_("CO1", "lab", { op = 3, Gs = 2.7, met = 1 }, { p = { { w = 8, d = 1.72 }, { w = 10, d = 1.80 }, { w = 12, d = 1.84 }, { w = 14, d = 1.83 }, { w = 16, d = 1.79 } } }); T.cerca(R.v.d, 1.84225, 1e-6, "ρd máxima"); T.cerca(R.v.w, 12.6, 1e-6, "w óptima")
-- parabola exacta: los tres metodos deben coincidir
local p = {}; for i = 1, 5 do local w = 7 + 2.1 * i; p[i] = { w = w, d = 18.5 - 0.05 * (w - 13) ^ 2 } end
for met = 1, 3 do R = R_("CO1", "kn", { op = 3, met = met, gc = 95 }, { p = p }); T.cerca(R.v.d, 18.5, 1e-8, "parábola, método " .. met); T.cerca(R.v.w, 13, 1e-5, "w, método " .. met); T.cerca(R.v.wb, 13 + math.sqrt(0.925 / 0.05), 0.02, "rango de w") end
R = R_("CO4", "lab", { m1 = 7000, m2 = 2680, mc = 1640, op = 1, ra = 1.6, ms = 3000, w = 10, dm = 1.7 }); T.cerca(dato(R, "V"), (7000 - 2680 - 1640) / 1.6, 1e-4, "cono de arena"); T.cerca(R.v.d, 3000 / 1675 / 1.1, 1e-6, "densidad de campo")
-- ida y vuelta del sobretamano
R = R_("CO2", "lab", { op = 1, Pc = 18, G = 2.62, wc = 1.4, d = 1.94, w = 11.2 }); local d, w = R.v.d, R.v.w; T.cerca(d, 1 / (0.82 / 1.94 + 0.18 / 2.62), 1e-9, "D4718"); R = R_("CO2", "lab", { op = 2, Pc = 18, G = 2.62, wc = 1.4, d = d, w = w }); T.cerca(R.v.d, 1.94, 1e-9, "D4718 inverso"); T.cerca(R.v.w, 11.2, 1e-9, "D4718 inverso w")
R = R_("CO6", "kn", { op = 1, V = 200000, dm = 18, gc = 95, wo = 14, rb = 17, wb = 10, es = 20 }); T.cerca(R.v.Vb, 200000 * 17.1 / (17 / 1.1), 1e-9, "volumen en banco"); T.cerca(R.v.Vs, R.v.Vb * 1.2, 1e-9, "suelto"); T.cerca(R.v.ag, 200000 * 17.1 * 0.04, 1e-9, "agua")
R = R_("CO7", "kn", { V = 5000, op = 1, e = 0.8, es = 0, ct = 0 }, { b = { { e = 1.2, c = 9 }, { e = 0.85, c = 12 } } }); T.ok(R.v.b == 1, "banco 1 más barato"); T.cerca(R.v.Vb, 6111.111, 1e-6, "banco"); T.cerca(R.v.costo, 55000, 1e-6, "costo")

-- ------------------------------------------------------------ agua
R = R_("AG1", "kn", { op = 1, d = 0.1 }); T.cerca(R.v.h, 0.29684, 1e-4, "altura capilar"); T.cerca(dato(R, "u"), -2.912, 1e-4, "presión capilar")
R = R_("AG2", "lab", { op = 1, L = 15, ar = 1, A = 45, T = 20 }, { c = { { V = 300, t = 60, h = 30 } } }); T.cerca(R.v.k20, 300 * 15 / (45 * 30 * 60), 1e-12, "carga constante")
R = R_("AG2", "lab", { op = 2, L = 10, ar = 1, A = 30, a = 0.5, T = 60 }, { v = { { h1 = 100, h2 = 50, t = 600 } } }); T.cerca(R.v.k, 0.5 * 10 / (30 * 600) * math.log(2), 1e-12, "carga variable"); T.cerca(R.v.k20 / R.v.k, 0.466 / 1.002, 5e-3, "viscosidad a 60 °C")
R = R_("AG3", "lab", { op = 4, k1 = 0.02, e1 = 0.53, e = 0.48 }); T.cerca(R.v.k, 0.02 * (0.48 ^ 3 / 1.48) / (0.53 ^ 3 / 1.53), 1e-9, "Kozeny-Carman"); T.cerca(R.v.k, 0.0153, 0.01, "Kozeny-Carman contra la referencia")
R = R_("AG4", "kn", { op = 1, di = 1, cg = 1, dh = 1.8 }, { e = { { h = 1.5, k = 2e-5 }, { h = 0.8, k = 4e-6 }, { h = 2.2, k = 6e-5 } } }); T.cerca(R.v.Q, 1.8 / (75000 + 200000 + 2.2 / 6e-5), 1e-9, "serie")
-- con presiones: agua en reposo no fluye y 1 m de exceso equivale a 1 m de carga
es(R_("AG4", "kn", { op = 1, di = 1, cg = 2, p1 = 0, p2 = 9.81 * 2 }, { e = { { h = 2, k = 1e-5 } } }), "INCOMPATIBLE", "agua en reposo")
for i, di in ipairs({ { 9.81, 19.62 }, { 9.81 * 3, 0 }, { 9.81, 0 } }) do R = R_("AG4", "kn", { op = 1, di = i, cg = 2, p1 = di[1], p2 = di[2] }, { e = { { h = 2, k = 1e-5 } } }); T.cerca(R.v.Q, 1e-5 * 0.5, 1e-9, "presiones en los extremos, dirección " .. i) end
R = R_("AG4", "lab", { op = 1, di = 3, cg = 2, p1 = 9.81, p2 = 0 }, { e = { { h = 100, k = 1 } } }); T.cerca(R.v.Q, 1, 1e-9, "presiones en kPa con cm")
R = R_("AG4", "kn", { op = 2, dh = 2.4, L = 60 }, { e = { { h = 1.5, k = 2e-5 }, { h = 0.8, k = 4e-6 }, { h = 2.2, k = 6e-5 } } }); T.cerca(R.v.q, (3e-5 + 3.2e-6 + 1.32e-4) * 0.04, 1e-9, "paralelo")
R = R_("AG5", "kn", { op = 1, Gs = 2.7, e = 0.7, dh = 0.8, L = 2 }); T.cerca(R.v.ic, 1, 1e-12, "ic"); T.cerca(R.v.FS, 2.5, 1e-9, "FS"); T.cerca(R.v.s, 11.772, 1e-9, "σ'")
R = R_("AG6", "kn", { h1 = 10, h2 = 0, Nf = 3, Nd = 10, kx = 4e-5, ky = 1e-5, l = 2, B = 1 }, { p = { { nd = 2, z = 0, x = 0 }, { nd = 8, z = 0, x = 6 } } }); T.cerca(R.v.q, 2e-5 * 3, 1e-9, "red de flujo anisótropa"); T.cerca(R.v.i, 0.5, 1e-9, "salida"); T.cerca(R.v.U, 9.81 * 5 * 6, 1e-9, "subpresión"); T.cerca(R.v.xU, 6 * (8 + 4) / (3 * 10), 1e-9, "x de la subpresión")

-- ------------------------------------------------------------ esfuerzos
U.g = 10
R = R_("PE2", "kn", { zn = 0, tr = 1 }, { e = { { h = 4, gs = 18 }, { h = 2, gs = 20, pz = -1 } } }); T.cerca(R.v.s, 112, 1e-9, "σ"); T.cerca(R.v.u, 70, 1e-6, "u artesiana"); T.cerca(R.v.e, 42, 1e-6, "σ'")
do local a, b; for _, s in ipairs(R.sec) do if s.filas then for _, f in ipairs(s.filas) do if f[1] == "4" then a = b; b = tonumber(f[5]) end end end end; T.ok(a == 32 and b == 22, "salto de σ' en la frontera artesiana: " .. tostring(a) .. " a " .. tostring(b)) end
U.g = 9.81
R = R_("PE2", "kn", { zn = 3, hc = 1, z = 2 }, { e = { { h = 4, g = 16, gs = 19 }, { h = 4, gs = 18 } } }); T.cerca(R.v.s, 32, 1e-9, "σ capilar")
R = R_("PE2", "kn", { zn = -2 }, { e = { { h = 5, gs = 19 } } }); T.cerca(R.v.s, 19.62 + 95, 1e-9, "σ con agua encima"); T.cerca(R.v.e, 5 * (19 - 9.81), 1e-6, "σ' no depende del agua encima")
R = R_("PE2", "kn", { zn = 1, fi = 2, zn2 = 4, q2 = 25, z = 8 }, { e = { { h = 5, g = 17, gs = 17 }, { h = 5, gs = 19 } } }); T.cerca(R.v.d, 25 + 3 * 9.81, 1e-6, "Δσ' al bajar el nivel y rellenar")
for _, z in ipairs({ "t", "ing" }) do local E = { { h = U.conv(5, "lon", "kn", z), g = U.conv(17, "dens", "kn", z), gs = U.conv(19, "dens", "kn", z) } }; R = R_("PE2", z, { zn = U.conv(2, "lon", "kn", z) }, { e = E }); T.cerca(U.conv(R.v.e, "esf", z, "kn"), 34 + 57 - 29.43, 5e-4, "σ' en " .. z) end
es(R_("PE2", "kn", { zn = 2 }, { e = { { h = 5, gs = 19 } } }), "FALTA DATO", "falta γ sobre el nivel")
R = R_("PE3", "kn", { H = 9, g = 18.9, hw = 6.2, d = 5 }); T.cerca(R.v.d, 9 - 9.81 * 6.2 / 18.9, 1e-9, "excavación límite"); T.cerca(R.v.FS, 4 * 18.9 / (9.81 * 6.2), 1e-9, "FS de levantamiento")

-- ------------------------------------------------------------ cambiar de unidades no cambia el resultado
for _, f in ipairs(M.fam) do for _, m in ipairs(f.mods) do for k = 1, #m.ejemplos do
  M.cargar_ejemplo(m.id, k)
  local d0 = M.calcular(m.id)
  for _, s in ipairs(m.sis) do
    M.cambiar_unidades(m, M.d(m.id), s); local r = M.calcular(m.id)
    T.ok(r:estado() == "RESUELTO", m.id .. " en " .. s .. ": " .. r:estado())
    for i, c in ipairs(d0.comp) do T.ok(r.comp[i] and r.comp[i].c == c.c, m.id .. " en " .. s .. ": misma comprobación " .. i) end
  end
  M.cambiar_unidades(m, M.d(m.id), d0.u.id); local r = M.calcular(m.id)
  T.ok(r.titular == d0.titular, m.id .. ": vuelve a «" .. tostring(d0.titular) .. "», dio «" .. tostring(r.titular) .. "»")
end end end
T.fin("test_nucleo")
