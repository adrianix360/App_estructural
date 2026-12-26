-- Los 16 módulos contra fórmulas escritas aparte, soluciones exactas o una integración independiente.
local T = require("util")
local X = require("core.modulos")
local R = require("core.reg")
local g, pi, abs, sqrt = 9.81, math.pi, math.abs, math.sqrt
local function lg(x) return math.log(x) / math.log(10) end
local function va(id, c)                                    -- datos de ejemplo con cambios
  local d = X.defecto(X.m[id])
  for k, v in pairs(c or {}) do d[k] = v end
  local r = R.nuevo()
  X.m[id].calc(d, r, function() end)
  for _, q in ipairs(r.chk) do if q[2] == nil then T.ok(false, id .. ": comprobación sin valor") end end
  return r.v, d, r
end
local function malo(id, c, msg) local ok, e = pcall(va, id, c); T.ok(not ok and type(e) == "table" and e.msg, msg .. ": debe avisar" .. (ok and "" or " " .. tostring(e))) end
local c = T.cerca

-- agua: tablas a 20 °C y 4 °C
local v = va("ag1"); c(v.rho, 998.2, 2e-4, "densidad a 20 °C"); c(v.mu, 1.002e-3, 2e-3, "viscosidad a 20 °C"); c(v.pv, 2.339, 2e-3, "vapor a 20 °C")
c(va("ag1", { T = 60 }).pv, 19.94, 5e-3, "vapor a 60 °C"); c(va("ag1", { T = 60 }).mu, 0.466e-3, 1e-2, "viscosidad a 60 °C")
-- fricción: residuo de Colebrook, laminar
v = va("fr1"); c(1 / sqrt(v.f), -2 * lg(v.rr / 3.7 + 2.51 / (v.Re * sqrt(v.f))), 1e-8, "Colebrook")
c(va("fr1", { m = 3, Re = 1500 }).f, 64 / 1500, 1e-9, "laminar")
c(va("fr1", { m = 3, Re = 1e5, e = 0 }).f, 0.01799, 1e-3, "tubo liso, Re = 1e5")
-- perfil de velocidades: la media integrada da V
v = va("ve1", { Q = 2e-5, D = 0.02, y = 0.01 }); c(v.um, 2 * v.V, 1e-9, "laminar: máxima = 2V")
-- medidores
v = va("me1"); local A1, A2 = pi * 0.09 / 4, pi * 0.0225 / 4
c(v.dh, 0.2 * 12.6, 1e-9, "Δh del manómetro"); c(v.Q, 0.98 * A2 * sqrt(2 * g * 2.52 / (1 - (A2 / A1) ^ 2)), 1e-9, "Venturi")
c(va("me1", { m = 2, Q = v.Q }).dh, 2.52, 1e-7, "Venturi al revés")
-- orificio: vaciado exacto
v = va("or1"); local k = 0.61 * pi * 0.05 ^ 2 / 4 * sqrt(2 * g)
c(v.t, 2 * 4 / k * (sqrt(3) - 1), 1e-6, "tiempo de vaciado"); c(v.Q1, k * sqrt(3), 1e-9, "caudal inicial")
v = va("or1", { m = 2 }); c(v.t, 2 * (4 * 3 / 7) / k * (sqrt(3) - 1), 1e-6, "vaciado entre dos tanques")
-- golpe de ariete: cierre instantáneo sin fricción = Joukowsky; el método de características lo reproduce
v = va("ga1", { f = 1e-9, t = 0.001 }); local V = 0.12 / A1
c(v.a, sqrt(2.2e9 / 998.2 / (1 + 2.2e9 * 0.3 / (2.07e11 * 0.006))), 1e-2, "celeridad en acero"); c(v.dH, v.a * V / g, 1e-9, "Joukowsky")
local mx = 0; for _, y in ipairs(v.Y) do mx = math.max(mx, y) end; c(mx, 80 + v.a * V / g, 2e-3, "características: máximo")
v = va("ga1"); c(v.dH, 2 * 1200 * V / (g * 5), 1e-9, "Michaud")
-- chimenea (K = -1 anula la altura de velocidad): sin fricción oscila con Z* = Q/As·√(L·As/(g·A))
v = va("ch1", { f = 1e-9, K = -1 }); local A, As = pi * 2.5 ^ 2 / 4, pi * 64 / 4
c(v.mx, 10 / As * sqrt(2000 * As / (g * A)), 1e-3, "chimenea: subida"); c(-v.mn, v.mx, 1e-3, "chimenea: bajada"); c(v.T, 2 * pi * sqrt(2000 * As / (g * A)), 1e-9, "período")
-- impulsión: costo anual del diámetro elegido calculado aparte, y que ninguno sea menor
local d; v, d = va("im1"); local crf = 0.08 * 1.08 ^ 20 / (1.08 ^ 20 - 1); local mj, ij = 1 / 0
for i, f in ipairs(d.t) do
  local W = 0.04 / (pi * f.D ^ 2 / 4); local H = 47 + 10.674 * 900 * 0.04 ^ 1.852 / (130 ^ 1.852 * f.D ^ 4.871) + 8 * W * W / (2 * g)
  local cs = 900 * f.c * crf + 9.793 * 0.04 * H / 0.72 * 16 * 365 * 0.13
  c(v.y[i], cs, 2e-3, "costo con D = " .. f.D); if cs < mj then mj, ij = cs, i end
end
c(d.t[ij].D, 0.25, 1e-9, "diámetro económico")
-- NPSH y semejanza
v = va("np1"); c(v.nd, 101.325 * (1 - 2.25577e-5 * 1170) ^ 5.2559 / 9.793 - 2.339 / 9.793 - 3 - 0.8, 2e-3, "NPSH disponible")
c(v.Q2, 0.04 * 1450 / 1750, 1e-9, "Q2"); c(v.H2, 50 * (1450 / 1750) ^ 2, 1e-9, "H2")
-- población y caudales con la norma del AyA
v = va("po1"); local P = 5760 * (5760 / 3850) ^ (30 / 22)
c(v.P, P, 1e-4, "población geométrica"); c(v.q, P * 250 / 86400000, 1e-3, "promedio diario"); c(v.qd, 1.2 * v.q, 1e-9, "máximo diario"); c(v.qh, 1.8 * v.qd, 1e-9, "máximo horario")
c(v.V, (0.14 * 24 + 4) * 3600 * v.q, 1e-3, "volumen del tanque")
v = va("vr1"); local hi, lo = 0, 0; for _, x in ipairs(v.D) do hi, lo = math.max(hi, x), math.min(lo, x) end; c(v.v, hi - lo, 1e-9, "volumen de la curva de masas"); T.ok(abs(v.D[25]) < 1e-6, "la curva cierra a las 24 h")
-- canales
local function sec(t, y, b, z, D) if t == 1 then return b * y, b + 2 * y, b, b * y * y / 2 elseif t == 2 then return (b + z * y) * y, b + 2 * y * sqrt(1 + z * z), b + 2 * z * y, b * y * y / 2 + z * y ^ 3 / 3 end end
v, d = va("ca1"); local a, p, t = sec(2, v.y, 2, 1.5); c(a * (a / p) ^ (2 / 3) * sqrt(0.001) / 0.015, 6, 1e-7, "Manning"); c(v.Fr, 6 / a / sqrt(g * a / t), 1e-8, "Froude")
a, p, t = sec(2, v.yc, 2, 1.5); c(36 * t / (g * a ^ 3), 1, 1e-7, "crítico: Fr = 1")
v = va("ca1", { t = 4, Q = 0.5, D = 1.2, S = 0.002 }); T.ok(v.y > 0 and v.y < 1.2, "circular lleno en parte"); local th = 2 * math.acos(1 - 2 * v.y / 1.2); a = 0.36 / 2 * (th - math.sin(th)); c(a * (a / (0.6 * th)) ^ (2 / 3) * sqrt(0.002) / 0.015, 0.5, 1e-6, "Manning en tubo circular")
v = va("ca2"); local q = 4; c(v.y2, 0.2 * (sqrt(1 + 8 * q * q / (g * 0.4 ^ 3)) - 1), 1e-6, "conjugado de Bélanger"); c(v.ya + q * q / (2 * g * v.ya ^ 2), v.E, 1e-7, "alterno: igual energía"); c(v.yc, (q * q / g) ^ (1 / 3), 1e-8, "crítico rectangular")
-- perfil M2 en un tramo, contra Runge-Kutta con 20000 pasos desde aguas abajo
local tr = X.fila(X.m.ca3.datos[(function() for i, e in ipairs(X.m.ca3.datos) do if e[1] == "tr" then return i end end end)()])
local L, S0, n
v, d = va("ca3"); tr = {}; for kk, x in pairs(d.tr[1]) do tr[kk] = x end
for kk, x in pairs(tr) do if x == 0.001 then S0 = x end end
T.ok(S0, "pendiente del primer tramo")
tr.L = 400; n = tr.n
v = va("ca3", { tr = { tr }, u = 3, w = 1, yd = 1.3 })
local function fy(y) local a0, p0, t0 = sec(1, y, 2); local Sf = (6 * n / a0) ^ 2 / (a0 / p0) ^ (4 / 3); return (S0 - Sf) / (1 - 36 * t0 / (g * a0 ^ 3)) end
local y, h = 1.3, -400 / 20000
for _ = 1, 20000 do local k1 = fy(y); local k2 = fy(y + h / 2 * k1); local k3 = fy(y + h / 2 * k2); y = y + h / 6 * (k1 + 2 * k2 + 2 * k3 + fy(y + h * k3)) end
c(v.y[1], y, 2e-3, "perfil M2: tirante a 400 m")
v = va("ca3"); local r1 = v.res[1]; T.ok(#v.res == 1, "un resalto")
-- vertedores
v = va("ca4"); c(v.Q, 2 / 3 * 0.6372 * sqrt(2 * g) * 2 * 0.35 ^ 1.5, 1e-3, "vertedor sin contracción")
v = va("cf1"); c(v.C2, 1.84 * 3.28084 ^ 0.5, 1e-5, "Francis en pies: 3.33")
-- datos imposibles
malo("me1", { d = 0.4 }, "garganta mayor que el tubo"); malo("or1", { h1 = 1, h2 = 3 }, "nivel final mayor que el inicial")
-- cada opción de cada módulo calcula o avisa; nunca un error interno
local nop = 0
for id, m in pairs(X.m) do
  for _, e in ipairs(m.datos) do
    if type(e[3]) == "table" then for i in ipairs(e[3]) do
      local ok, er = pcall(va, id, { [e[1]] = i }); nop = nop + 1
      T.ok(ok or type(er) == "table" and er.msg, id .. "." .. e[1] .. "=" .. i .. ": " .. tostring(type(er) == "table" and er.msg or er))
    end end
  end
end
T.fin("test_calculo")
