-- Compara los calculos con soluciones cerradas, casos publicados e integraciones independientes punto por punto.
local T = require("util")
local U = require("core.unid")
local M = require("core.modulos")
local sin, cos, rad, pi = math.sin, math.cos, math.rad, math.pi

-- resuelve un modulo con datos en las unidades de cada campo; inc = { campo, salida, valor }
local function corre(id, c, o)
  o = o or {}
  local m = M.por[id]
  local ej = m.ejemplos
  m.ejemplos = { { nom = "p", c = c, u = o.u, uf = o.uf, inc = o.inc, t = o.t } }
  M.cargar_ejemplo(id, 1); m.ejemplos = ej
  local R = M.calcular(id)
  T.ok(R:estado() == (o.est or "RESUELTO"), id .. ": " .. R:estado() .. " " .. tostring(R.mal or table.concat(R.faltan, ", ")))
  return R.v, R
end
local cerca = T.cerca

-- unidades: la unidad base de cada sistema debe ser coherente con fuerza y longitud
local EXP = { F = { 1, 0 }, L = { 0, 1 }, A = { 0, 2 }, V = { 0, 3 }, p = { 1, -2 }, gam = { 1, -3 }, Q = { 0, 3 }, vel = { 0, 1 }, a = { 0, 1 }, mu = { 1, -2 }, nu = { 0, 2 }, par = { 1, 1 }, pot = { 1, 1 }, sig = { 1, -1 } }
for _, s in ipairs(U.sis) do for d, e in pairs(EXP) do cerca(U.fb(s.id, d), s.F ^ e[1] * s.L ^ e[2], 1e-9, "unidad base " .. s.id .. " " .. d) end end
cerca(U.factor("p", "psi"), 6894.757, 1e-6, "psi"); cerca(U.factor("Q", "gpm"), 6.30902e-5, 1e-5, "gpm")

-- 1 propiedades
local v = corre("PR3", { op = 2, A = 0.2, mu = 0.1283, e = 0.4, th = 20, W = 150 }); cerca(v.V, 0.8, 1e-3, "placa: V"); cerca(v.F, 51.303, 1e-4, "placa: arrastre")
v = corre("PR3", { op = 2, A = 0.2, e = 0.4, th = 20, W = 150 }, { inc = { "mu", "V", 0.8 } }); cerca(v.F / 0.2 * 0.0004 / 0.8, 0.12826, 1e-4, "placa: μ buscada")
v = corre("PR5", { op = 3, R = 0.1, g = 0.2, e = 0.003, w = 500, T = 3.6878 }, { u = "ing", uf = { R = "pie", g = "pie", e = "pie" } }); cerca(v.mu, 0.6726, 1e-3, "cono en vaso")
v = corre("PR5", { op = 1, R = 6, H = 25, e = 1.5, fo = 2, a = 4, w = 90, T = 0.8 })
do -- integracion por anillos
  local s, n = 0, 20000; for i = 1, n do local r = 0.06 * (i - 0.5) / n; s = s + r * (r / 0.004) * 2 * pi * r * 0.06 / n end
  cerca(v.mu, 0.8 / (90 * pi / 30 * (0.06 * 0.06 / 0.0015 * 2 * pi * 0.06 * 0.25 + s)), 1e-6, "cilindros con fondo")
end
v = corre("PR4", { op = 1, D = 60, L = 120, e = 0.08, mu = 0.06, w = 1200 }); cerca(v.P, 0.06 * (40 * pi) ^ 2 * 0.03 ^ 3 * 2 * pi * 0.12 / 8e-5, 1e-9, "cojinete: P")
v = corre("PR6", { op = 1, d = 1 }); cerca(v.h, 0.02968, 1e-3, "capilaridad")
v = corre("PR6", { op = 1, d = 2, sg = 0.485, al = 140, S = 13.6 }); cerca(v.h, -0.005570, 1e-3, "mercurio baja")
v = corre("PR7", { op = 2, pa = 101.325, T = 15 }); cerca(v.rho, 1.2252, 1e-3, "aire a 15 °C")
v = corre("PR7", { op = 1, E = 2200, V = 2, dp = 15 }); cerca(v.dV, -0.0136364, 1e-5, "compresibilidad")
v = corre("PR1", { op = 1, S = 0.89, vi = 2, mu = 0.29 }); cerca(v.nu, 0.29 / 890, 1e-9, "ν")
v = corre("PR2", { op = 2, mu = 0.0012, um = 1.4, h = 120, y = 30 }); cerca(v.tau, 0.0012 * 2 * 1.4 / 0.12 * 0.75, 1e-9, "perfil parabólico")

-- 2 manometria
v = corre("MA2", { op = 2, pB = 0 }, { t = { t = { { -11, 1 }, { 3, 0.9 }, { 2, 1 } } } }); cerca(v.pA, 61.8, 1e-3, "cadena con aceite")
v = corre("MA2", { op = 4, pA = 61.803, pB = 0, k = 1 }, { t = { t = { { nil, 1 }, { 3, 0.9 }, { 2, 1 } } } }); cerca(v.T[1].h, -11, 1e-4, "desnivel de un tramo")
v = corre("MA2", { op = 5, pA = 61.803, pB = 0, k = 2 }, { t = { t = { { -11, 1 }, { 3 }, { 2, 1 } } } }); cerca(v.T[2].S, 0.9, 1e-4, "densidad de un tramo")
v = corre("MA3", { V = 3.25, S = 0.796, Sm = 1, D1 = 6.35 }); cerca(v.H, 0.02094, 1e-3, "tubo en U: H"); cerca(v.d, 0.0817, 1e-3, "tubo en U: Δ"); cerca(v.x2, 0.04084, 1e-3, "tubo en U: x2")
v = corre("MA4", { Lx = 10, th = 15, S = 0.827, d = 7, D = 8 }); cerca(v.p, 0.2162, 1e-3, "manómetro inclinado")
v = corre("MA1", { pg = 30, z = 4 }, { t = { e = { { 1.5, 0.82 }, { 3, 1 } } } }); cerca(v.p, 30 + 9.81 * (1.23 + 2.5), 1e-9, "tanque con capas")
v = corre("MA5", { F1 = 0.25, D1 = 3, D2 = 25, h = 0 }); cerca(v.F2, 0.25 * 625 / 9, 1e-9, "prensa")

-- 3 superficies planas
v = corre("PL1", { b = 1, h = 3 }, { t = { i = { { 1, 0.8 }, { 2, 1 } }, d = { { 1.5, 1 } } } }); cerca(v.F1, 39.24, 1e-4, "pared F1"); cerca(v.F1 - v.F, 11.036, 1e-3, "pared F2")
v = corre("PL2", { f = 1, b = 1.2, h = 2, th = 60, ys = 1.5 }); cerca(v.F, 55.71, 1e-3, "compuerta a 60°")
v = corre("PL3", { f = 2, h = 1, ys = 2, pg = 20 }); cerca(v.F, 31.12, 1e-3, "escotilla")
-- todas las formas contra una suma de franjas, con uno y dos liquidos
local H = require("core.hidro")
for f = 1, 8 do for caso = 1, 3 do
  local c = { f = f, b = 1.4, b2 = 0.8, h = 1.1, th = 55, ys = caso == 3 and 0.3 or 0.7, S = 1.1, pg = caso == 1 and 0 or 9, e1 = caso == 3 and 0.9 or nil, S1 = 0.8 }
  v = corre("PL2", c)
  local hh = (f == 5 or f == 6) and 1.1 or 1.1
  local w = ({ function() return 1.4 end, function(s) return 2 * math.sqrt(s * (hh - s)) end, function(s) return 1.4 * s / hh end, function(s) return 1.4 * (1 - s / hh) end, function(s) return 2 * math.sqrt(hh ^ 2 - s ^ 2) end, function(s) return 2 * math.sqrt(hh ^ 2 - (hh - s) ^ 2) end, function(s) return 1.4 - 0.6 * s / hh end, function(s) return 1.4 * math.sqrt(1 - (2 * s / hh - 1) ^ 2) end })[f]
  local F, Mm, n = 0, 0, 40000
  for i = 1, n do
    local s = hh * (i - 0.5) / n; local z = c.ys + s * sin(rad(55)); local p = c.pg
    if c.e1 then p = p + 9.81 * 0.8 * math.min(z, 0.9) + 9.81 * 1.1 * math.max(0, z - 0.9) else p = p + 9.81 * 1.1 * z end
    F = F + p * w(s) * hh / n; Mm = Mm + p * w(s) * s * hh / n
  end
  cerca(v.F, F, 2e-5, "forma " .. f .. " caso " .. caso .. " F"); cerca(v.scp, Mm / F, 2e-5, "forma " .. f .. " caso " .. caso .. " centro")
end end
v = corre("PL2", { f = 1, b = 1, h = 2, th = 90, ys = -0.5 }); cerca(v.F, 9.81 * 1.5 ^ 2 / 2, 1e-9, "compuerta que sobresale")

-- 4 curvas
v = corre("CU1", { o = 2, r = 2.5, b = 4, h = 4, pg = 25, e1 = 2, S1 = 0.8 }); cerca(v.FH, 481.5, 2e-4, "cuarto FH"); cerca(v.FV, -414.6, 2e-4, "cuarto FV"); cerca(v.F, 635.4, 2e-4, "cuarto F"); cerca(v.al, -40.73, 2e-4, "cuarto ángulo")
v = corre("CU2", { o = 1, r = 1, b = 2, h = 3 }); cerca(v.FV, -148.5, 1e-3, "fondo semicircular"); T.ok(math.abs(v.FH) < 1e-6, "fondo semicircular FH = 0")
v = corre("CU3", { r = 6, b = 4, t1 = 150, t2 = 210, zs = 0 }); cerca(v.FH, 176.6, 1e-3, "radial FH"); cerca(v.FV, 63.98, 1e-3, "radial FV")
local function suma(zc, r, t1, t2, fuera, b, p) local x, z, n = 0, 0, 60000; for i = 1, n do local t = rad(t1 + (t2 - t1) * (i - 0.5) / n); local d = p(-(zc + r * sin(t))) * r * rad(t2 - t1) / n * b * (fuera and -1 or 1); x = x + d * cos(t); z = z + d * sin(t) end; return x, z end
for o, q in ipairs({ { 180, 270, true, 1 }, { 90, 180, true, 0 }, { 270, 360, false, 1 }, { 0, 90, false, 0 } }) do
  v = corre("CU1", { o = o, r = 1.3, b = 2, h = 2.1, pg = 7, e1 = 1.2, S1 = 0.8 })
  local x, z = suma(-2.1 + q[4] * 1.3, 1.3, q[1], q[2], q[3], 2, function(h) return 7 + 9.81 * (0.8 * math.min(h, 1.2) + math.max(0, h - 1.2)) end)
  cerca(v.FH, x, 1e-6, "cuarto " .. o .. " FH"); cerca(v.FV, z, 1e-6, "cuarto " .. o .. " FV")
end
for o, q in ipairs({ { 180, 360, false }, { 0, 180, true }, { -90, 90, false }, { 90, 270, true } }) do
  v = corre("CU2", { o = o, r = 1, b = 2, h = 0.6 }) -- la superficie corta el arco en las posiciones 2 a 4
  local x, z = suma(-0.6, 1, q[1], q[2], q[3], 2, function(h) return 9.81 * math.max(0, h) end)
  T.ok(math.abs(v.FH - x) < 1e-4 and math.abs(v.FV - z) < 1e-4, "semicilindro " .. o .. " a medio sumergir")
end
v = corre("CU4", { B = 4, H = 2, L = 3, y1 = 6, S1 = 1, p1 = 0.5, e1 = 2, T1 = 0.8, y2 = 5, y3 = 8 }, { u = "ing" }); cerca(v.FV, 2339, 3e-4, "prisma FV")
v = corre("CU5", { r = 1, y1 = 3, p1 = 1, y2 = 4, e2 = 3, T2 = 0.8, y3 = 6, y4 = 5, S4 = 0.8 }, { u = "ing" }); cerca(v.FV, 375, 1e-3, "esfera FV")
do -- FH de la esfera por cuadricula: media circunferencia vertical de radio 1
  local s, n = 0, 4000; for i = 1, n do local z = (i - 0.5) / n; local w = 2 * math.sqrt(1 - z * z) / n; s = s + w * ((144 + 62.4 * (3 - z)) - (62.4 * 0.8 * 3 + 62.4 * (1 - z)) + 62.4 * (6 + z) - 62.4 * 0.8 * (5 + z)) end
  cerca(v.FH, s, 1e-4, "esfera FH")
end

-- 5 compuertas
v = corre("GA1", { L = 2, b = 1.5, th = 90, bi = 1, h1 = 2 }); cerca(v.P, 9.81 * 4 / 2 * 1.5 * 2 / 3, 1e-9, "bisagra arriba")
v = corre("GA1", { L = 4, b = 1, th = 135, bi = 2, W = 0.5 }, { inc = { "h1", "P", 0 } })
do local h = v.l1.zs; cerca(9.81 * h ^ 3 / 6 / sin(rad(45)) ^ 2, 0.5 * 2 * cos(rad(45)), 1e-5, "nivel que abre la compuerta") end
v = corre("GA1", { L = 3, b = 2, th = 60, bi = 2, h1 = 2, W = 12 }); T.ok(math.abs(v.Rx + v.F1 * sin(rad(60)) - v.P * sin(rad(60))) < 1e-9, "equilibrio en x")
v = corre("GA2", { o = 1, r = 2, b = 3, bi = 2, h = 5 }); cerca(v.P, 235.4, 1e-3, "compuerta curva P")
v = corre("GA3", { L1 = 6, L2 = 1.5, b = 1 }, { inc = { "h", "P", 0 } }); cerca(v.l.zs, 1.5 * math.sqrt(3), 1e-6, "compuerta en L: √3·L2")

-- 6 presas
v = corre("DA1", { H = 10, c = 2, m2 = 0.7, h1 = 9, mu = 0.75 }); cerca(v.FSv, 2.13, 2e-3, "presa volteo"); cerca(v.FSd, 1.69, 5e-3, "presa deslizamiento")
v = corre("DA1", { H = 20, c = 4, m1 = 0.1, m2 = 0.75, h1 = 18, h2 = 3, K = 0.5, mu = 0.7 }); cerca((v.sp + v.st) / 2 * v.B, v.SV, 1e-9, "presa: la base equilibra ΣV")

-- 7 flotacion
v = corre("FL1", { f = 1, b = 0.5, l = 1, h = 0.5, pe = 1, Sc = 0.85, e1 = 0.2, S1 = 0.8 }); cerca(v.d, 0.465, 1e-6, "calado en dos capas"); cerca(v.GM, 0.01905, 1e-3, "GM en dos capas")
v = corre("FL1", { f = 3, D = 1, l = 2, pe = 1, Sc = 0.5 }); cerca(v.d, 0.5, 1e-9, "tronco a la mitad"); T.ok(math.abs(v.GM) < 1e-9, "cilindro acostado: M en el centro")
v = corre("FL1", { f = 4, D = 1, h = 0.8, pe = 1, Sc = 0.6 }); cerca(v.d, 0.8 * 0.6 ^ (1 / 3), 1e-9, "calado del cono")
corre("FL1", { f = 2, D = 1, h = 1, pe = 1, Sc = 1.2 }, { est = "INCOMPATIBLE" })
v = corre("FL2", { Wa = 300, Ws = 200 }); cerca(v.V, 0.010194, 1e-4, "peso aparente V"); cerca(v.Sc, 3, 1e-9, "peso aparente S")
v = corre("FL3", { D = 1.2, d = 0.6, h = 1.2, ys = 3, Sc = 2.4 }); cerca(v.Fz, -4.438, 3e-4, "tapón FV"); cerca(v.T, 15.09, 3e-4, "tapón T")

-- 8 equilibrio relativo
v = corre("RE1", { L = 6, H = 2, b = 2, h = 1.5, ax = 3 }); cerca(v.Vd, 5.009, 2e-4, "tanque: derrame"); cerca(v.be, 17, 1e-3, "tanque: inclinación")
v = corre("RE1", { L = 4, H = 3, b = 1, h = 0.5, ax = 6 }); cerca(v.zt * v.lx / 2, 2, 1e-9, "tanque: volumen con fondo seco"); cerca(v.F1, 9.81 * v.zt ^ 2 / 2, 1e-9, "F1"); cerca(v.F1 - v.F2, 2 * 6, 1e-9, "tanque: F1 − F2 = m·a")
v = corre("RE2", { D = 1, H = 2, h = 1.5, w = 60 }); cerca(v.ze, 1.2485, 1e-4, "giro: eje")
v = corre("RE2", { D = 0.6, H = 2, h = 0.5, w = 160 })
do local s, n = 0, 20000; for i = 1, n do local x = 0.3 * (i - 0.5) / n; s = s + 2 * pi * x * math.max(0, v.ze + v.k * x * x) * 0.3 / n end; cerca(s + v.Vd, pi * 0.09 * 0.5, 1e-5, "giro: volumen con fondo seco") end

-- 9 Bernoulli
v = corre("BE2", { t1 = 1, D1 = 80, z2 = 12, D2 = 50, Q = 15 }, { inc = { "p1", "p2", 0 } }); cerca(v.V2, 7.639, 1e-4, "energía V2"); cerca((v.E1 - v.V1 ^ 2 / 19.62) * 9.81, 142.4, 1e-3, "energía p1")
v = corre("BE2", { t1 = 2, z1 = 10, t2 = 1, z2 = 2, D2 = 100, K = 3 }, { inc = { "Q", "p2", 0 } }); cerca(v.V2, math.sqrt(19.62 * 8 / 4), 1e-6, "caudal buscado")
v = corre("BE3", { op = 1, D = 300, d = 150, h = 25, Sm = 13.6, C = 0.98 }); cerca(v.Q, 0.1406, 5e-4, "venturi")
v = corre("BE4", { op = 2, h = 45.87 }); cerca(v.V, 3, 1e-4, "pitot")
v = corre("BE5", { h = 3, d = 50, Cv = 0.97, Cc = 0.63, y = 1.5 }); cerca(v.Q, 0.009206, 2e-4, "orificio Q"); cerca(v.x, 4.115, 2e-4, "orificio alcance")
v = corre("BE6", { f = 1, D = 1.2, h1 = 2.4, h2 = 0.6, d = 50, Cd = 0.6 }); cerca(v.t, 335.8, 2e-4, "vaciado cilindro")
v = corre("BE6", { f = 4, D = 2, h1 = 2, h2 = 0, d = 50, Cd = 0.6 }); cerca(v.t, 16 * pi * 1 ^ 2.5 / 15 * math.sqrt(2) * 1 / (0.6 * pi / 4 * 0.0025 * math.sqrt(19.62)), 2e-3, "vaciado esfera")
v = corre("BE6", { f = 1, D = 1.2, h1 = 2.4, h2 = 0.6, d = 50, Cd = 0.6, Qe = 2 })
do local t, n, k, A = 0, 200000, 0.6 * pi / 4 * 0.0025 * math.sqrt(19.62), pi * 0.36; for i = 1, n do local h = 0.6 + 1.8 * (i - 0.5) / n; t = t + A / (k * math.sqrt(h) - 0.002) * 1.8 / n end; cerca(v.t, t, 1e-6, "vaciado con entrada") end
v = corre("BE1", {}, { t = { e = { { 150, 2 } }, s = { { 100, nil, 20 }, { 75 } } } }); cerca(v.t.s[2].Q, 2 * pi * 0.0225 / 4 - 0.02, 1e-9, "continuidad")

-- 10 cantidad de movimiento
v = corre("MO1", { D1 = 600, D2 = 300, th = 45, Q = 450, p1 = 150, op = 1 }); cerca(v.R, 35.6, 1e-3, "codo R"); cerca(math.deg(math.atan2(v.Rz, v.Rx)), 166.07, 1e-4, "codo ángulo")
v = corre("MO2", { D1 = 600, Q1 = 600, p1 = 70, D2 = 400, t2 = 30, Q2 = 350, D3 = 300, t3 = -45, op = 1 }); cerca(v.R, 8.898, 1e-3, "bifurcación R"); cerca(math.deg(math.atan2(v.Rz, v.Rx)), 174.46, 1e-4, "bifurcación ángulo")
v = corre("MO3", { op = 1, d = 50, V = 30 }); cerca(v.F, 1.767, 1e-3, "chorro en placa")
v = corre("MO3", { op = 3, d = 25, V = 14, W = 60 }); cerca(v.v, 60 / (1000 * pi / 4 * 0.000625 * 14), 1e-9, "peso en el chorro")
v = corre("MO4", { op = 1, d = 50, V = 40, u = 15, be = 150, k = 0.9 }); cerca(v.F, 2.252, 1e-3, "álabe F"); cerca(math.deg(math.atan2(v.Fz, v.Fx)), -14.19, 1e-3, "álabe ángulo"); cerca(v.V2, 12.11, 1e-3, "álabe V2")
v = corre("MO5", { op = 2, V = 50, d = 100, D = 1, w = 25 * 2 * 30 / pi, be = 180, k = 1 }); cerca(v.eta, 100, 1e-9, "Pelton ideal con u = V/2")

-- cada ejemplo: resuelto, igual en los cuatro sistemas y sin numeros invalidos; cada incognita se recupera
local nmod, nej, ninc = 0, 0, 0
for _, f in ipairs(M.fam) do for _, m in ipairs(f.mods) do
  nmod = nmod + 1
  for e in ipairs(m.ejemplos) do
    nej = nej + 1
    M.cargar_ejemplo(m.id, e)
    local R = M.calcular(m.id); local n = m.id .. " ej " .. e
    T.ok(R:estado() == "RESUELTO", n .. ": " .. R:estado() .. " " .. tostring(R.mal or table.concat(R.faltan, ", ")))
    for _, q in ipairs(R.mem) do if q.s then T.ok(not q.s:find("[%s(]nan") and not q.s:find("= —") and not q.s:find("nil ") and not q.s:find("\1"), n .. ": " .. q.s) end end
    local d = M.d(m.id); local base, u0 = R, d.u
    if m.sal then
      for _, s in ipairs(m.sis) do
        M.cambiar_unidades(m, d, s); local R2 = M.calcular(m.id)
        T.ok(R2:estado() == "RESUELTO", n .. " en " .. s .. ": " .. tostring(R2.mal))
        -- los sistemas usan γ y g redondeados (1000 kgf/m³, 62.4 lb/pie³): se admite 0.6 %
        for _, q in ipairs(m.sal) do local a, b = base.v[q.id], R2.v[q.id]; if a and b and not d.c._inc and math.abs(a) > 1e-6 then cerca(b * (q.dim and U.uds[q.dim] and U.fb(s, q.dim) / U.fb(u0, q.dim) or 1), a, (m.id == "CU5" or m.id == "RE2") and 0.04 or 0.012, n .. " " .. q.id .. " en " .. s) end end
      end
      M.cargar_ejemplo(m.id, e); d = M.d(m.id)
      if not d.c._inc then
        local c = M.valores(m, d)
        for i, q in ipairs(m.inc) do
          local x = c[q.id]
          if x and x ~= 0 and (not q.si or q.si(c)) then for j, s in ipairs(m.sal) do
            local y = base.v[s.id]
            if y and (not s.si or s.si(c)) and math.abs(y) > 1e-9 then
              M.cargar_ejemplo(m.id, e); d = M.d(m.id); d.c._inc, d.c._sal = i + 1, j
              local _, _, fv = M.incog(m, d, c); d.c._val = y * (s.dim and U.uds[s.dim] and U.fb(d.u, s.dim) / U.factor(s.dim, M.unidad(fv, d)) or 1)
              local R3 = M.calcular(m.id); ninc = ninc + 1
              if R3.mal then T.ok(R3.mal:find("no cambia"), n .. ": hallar " .. q.id .. " con " .. s.id .. ": " .. R3.mal)
              else cerca(R3.v[s.id], y, 1e-5, n .. ": " .. q.id .. " reproduce " .. s.id) end
            end
          end end
        end
      end
    end
  end
end end
print(nmod .. " módulos, " .. nej .. " ejemplos, " .. ninc .. " incógnitas")
T.fin("test_nucleo")
