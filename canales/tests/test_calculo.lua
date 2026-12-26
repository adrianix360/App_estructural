-- Cálculo contra valores publicados, soluciones exactas y tests/ref/ref.lua (tools/ref_python.py, independiente).
local T = require("util")
local X = require("core.modulos")
local S = require("core.secc")
local F = require("core.flujo")
local M = require("core.mate")
local R = require("core.reg")
local U = require("ui.unidades")
local ref = dofile("tests/ref/ref.lua")
local function nada() end
local function corre(id, e, cambios)                -- módulo id, ejemplo e, con cambios
  local m = X.m[id]
  local d = X.ejemplo(m, e or 1)
  for k, v in pairs(cambios or {}) do d[k] = v end
  local r = R.nuevo()
  local ok, err = pcall(m.calc, d, r, nada)
  T.ok(ok, id .. ": " .. tostring(type(err) == "table" and err.msg or err))
  return r.v or {}, r, d
end
local function falla(id, e, cambios, texto)
  local d = X.ejemplo(X.m[id], e or 1); for k, v in pairs(cambios) do d[k] = v end
  local ok, err = pcall(X.m[id].calc, d, R.nuevo(), nada)
  T.ok(not ok and type(err) == "table" and err.msg:find(texto, 1, true), id .. " debe avisar «" .. texto .. "»: " .. tostring(type(err) == "table" and err.msg or err))
end
local pi, sqrt = math.pi, math.sqrt

-- geometría -------------------------------------------------------------
local base = { sD = 2, sb = 2, z1 = 1, z2 = 2, sT = 2, sY = 1, hs = 0.4, eB = 3, eH = 2, sB = 2.6, hc = 0.4, hp = 1.2, ht = 0.4, bt = 1.2 }
local function sec(t) local d = {}; for k, v in pairs(base) do d[k] = v end; d.s = t; d.sP = X.defecto(X.m.su1).sP; return S.nueva(d) end
for nom, t in pairs({ herradura = 10, ovoide = 11, circular = 7, elipse = 9, parabola = 4 }) do
  for _, q in ipairs(ref["g_" .. nom]) do
    local g = { sec(t):geo(q[1]) }
    for i, c in ipairs({ "A", "P", "T", "I" }) do T.cerca(g[i], q[i + 1], 2e-6, nom .. " y = " .. q[1] .. ", " .. c) end
  end
end
T.cerca((sec(7):geo(2)), pi, 1e-12, "círculo lleno"); T.cerca((sec(9):geo(2)), pi * 1.5, 1e-12, "elipse llena")
T.cerca((sec(10):geo(2)), 0.8293 * 4, 2e-4, "herradura llena: 0.8293 D² (tablas)"); T.cerca((sec(11):geo(3)), 1.1485 * 4, 2e-4, "ovoide lleno: 1.1485 D² (tablas)")
T.cerca(select(2, sec(11):geo(3)), 3.965 * 2, 3e-4, "ovoide lleno: P = 3.965 D (tablas)")
T.cerca((sec(8):geo(1.6)), pi - (math.acos(0.6) - 0.6 * 0.8), 1e-9, "circular con sedimento lleno")
T.cerca((sec(12):geo(2.2)), 2 * 1.2 + pi / 2, 1e-9, "bóveda llena"); T.cerca((sec(13):geo(2.9)), (2 + 2.6) / 2 * 0.4 + 2.6 * 1.2 + pi * 1.3 ^ 2 / 2, 1e-9, "bóveda de base trapecial llena")
T.cerca((sec(14):geo(1.6)), 2.4 + (2 + 1.2) / 2 * 0.4, 1e-9, "bóveda de techo trapecial llena"); T.cerca((sec(6):geo(1.5)), pi / 2 + 1, 1e-9, "canal en U")
for t = 1, 15 do                                    -- dA/dy = T y dI/dy = A en todas las secciones
  local s = sec(t)
  for _, k in ipairs({ 0.13, 0.41, 0.77 }) do
    local y, h = k * (s.ymax or 2), 1e-5
    local A1, _, _, I1 = s:geo(y - h); local A2, _, _, I2 = s:geo(y + h); local A, _, W = s:geo(y)
    T.cerca((A2 - A1) / (2 * h), W, 1e-5, S.nombres[t] .. ": dA/dy = T"); T.cerca((I2 - I1) / (2 * h), A, 1e-5, S.nombres[t] .. ": dI/dy = A")
  end
end
do -- un círculo escrito por puntos con arcos da lo mismo que la semicircular; el arco convexo resta área
  local function nat(P) local L = {}; for i, p in ipairs(P) do L[i] = { x = p[1], z = p[2], n = 0, R = p[3] or 0, k = 1 } end; return S.nueva({ s = 15, sP = L }) end
  local a, b = nat({ { -1, 1, 1 }, { 0, 0, 1 }, { 1, 1 } }), sec(5)
  for _, y in ipairs({ 0.2, 0.9 }) do local p, q = { a:geo(y) }, { b:geo(y) }; for i = 1, 4 do T.cerca(p[i], q[i], 1e-9, "arcos por puntos, dato " .. i) end end
  local c, d = nat({ { 0, 1 }, { 0, 0, -2 }, { 2, 0 }, { 2, 1 } }), (2 * 2 * math.asin(0.5) - 2 * sqrt(3) / 2)
  T.cerca((c:geo(1)), 2 - d, 1e-9, "tramo convexo") -- el fondo sube: segmento circular de radio 2
end

-- flujo uniforme --------------------------------------------------------
T.cerca(corre("su2").y, 0.830806, 1e-6, "yn trapecio b = 1.5, Q = 6 (publicado: 0.830806)")
T.cerca(corre("su2").fr, 1.26404, 1e-5, "Froude (publicado: 1.26404)")
do
  local v, _, d = corre("su2", 2); T.cerca(v.Q, 3.6 / 0.014 * (3.6 / 5.4) ^ (2 / 3) * sqrt(0.001), 1e-9, "Q rectangular")
  T.cerca(corre("su2", 2, { k = 4, Q = v.Q }).S, 0.001, 1e-9, "pendiente de vuelta"); T.cerca(corre("su2", 2, { k = 3, Q = v.Q }).n, 0.014, 1e-9, "n de vuelta"); T.cerca(corre("su2", 2, { k = 5, Q = v.Q }).b, 3, 1e-9, "b de vuelta"); T.cerca(corre("su2", 2, { k = 1, Q = v.Q }).y, 1.2, 1e-9, "y de vuelta")
  local w = corre("su2", 3); T.ok(#w.yns == 2, "alcantarilla con dos tirantes normales"); for _, y in ipairs(w.yns) do T.cerca(F.K({ n = 0.013, l = 1 }, w.sec, y) * sqrt(0.001), 1.24, 1e-8, "los dos cumplen Q") end
  local s = sec(7); local _, ym = F.capacidad({ n = 0.013, l = 1 }, s, 0.001); T.cerca(ym / 2, 0.938, 1e-3, "Qmax del círculo en y/D = 0.938 (Chow)")
  falla("su2", 3, { Q = 3 }, "no cabe"); falla("su2", 1, { k = 5, s = 7 }, "solo en secciones")
end
do local v = corre("su2", 7); T.cerca(v.y, ref.nat_yn, 1e-7, "yn de cauce con llanuras")
  local d = X.ejemplo(X.m.su2, 7); local K, a, b = F.K(d, S.nueva(d), 2.4); T.cerca(K, ref.nat_K2[1], 1e-7, "K compuesto"); T.cerca(a, ref.nat_K2[3], 1e-7, "α"); T.cerca(b, ref.nat_K2[4], 1e-7, "β") end
do local v = corre("su3"); T.cerca(v.n[1], ((3 * 0.014 ^ 1.5 + 3 * 0.025 ^ 1.5) / 6) ^ (2 / 3), 1e-12, "Horton-Einstein"); T.cerca(v.n[3], 6 / (3 / 0.014 + 3 / 0.025), 1e-9, "Lotter") end

-- energía y resalto -----------------------------------------------------
T.cerca(corre("en1", 2).y, (4 / 9.81) ^ (1 / 3), 1e-9, "yc rectangular"); T.cerca(corre("en1", 5).y, ref.nat_yca[1], 2e-4, "yc con α(y)"); T.cerca(corre("en1", 6).y, ref.nat_ycb[1], 2e-4, "yc con β(y)")
do -- triangular: yc = (2Q²/(g z²))^(1/5); el caudal crítico regresa al mismo
  T.cerca(corre("en1", 1, { s = 3, Q = 2, z1 = 1.5, z2 = 1.5 }).y, (2 * 4 / (9.81 * 2.25)) ^ 0.2, 1e-9, "yc triangular")
  local v = corre("en1", 4); T.cerca(corre("en1", 1, { Q = v.Q }).y, 0.8, 1e-9, "Qc de vuelta")
  local w = corre("en2", 1); for _, y in ipairs({ w.y, w.y2 }) do T.cerca(y + 36 / (19.62 * ((2 + y) * y) ^ 2), 2, 1e-9, "alternos: E = 2") end
  falla("en2", 1, { E = 0.5 }, "menor que la mínima")
  w = corre("en3"); T.cerca(F.M({ al = 1 }, w.sec, 6, w.y), F.M({ al = 1 }, w.sec, 6, w.y2), 1e-10, "conjugados: misma M")
  w = corre("en4"); T.cerca(w.y2, 1.289, 1e-5, "y2 rectangular (publicado: 1.289)"); T.cerca(w.dE, (w.y2 - 0.31) ^ 3 / (4 * 0.31 * w.y2), 1e-9, "ΔE = (y2-y1)³/(4y1y2)"); T.cerca(corre("en4", 1, { m = 3 }).L, 6.75509, 1e-5, "L = 6.9(y2-y1) (publicado: 6.75509)"); T.cerca(w.L, 5 * (w.y2 - 0.31), 1e-9, "Sieñchin, paredes verticales")
  T.cerca(corre("en4", 1, { k = 2, y = w.y2 }).y, 0.31, 1e-8, "y1 desde y2"); falla("en4", 1, { y = 1.2 }, "supercrítico"); falla("en4", 4, { y = 0.3, Q = 3 }, "lleno")
  w = corre("en5"); T.cerca(w.y2 + 4 / (19.62 * w.y2 ^ 2) + 0.15, 1.5 + 4 / (19.62 * 2.25), 1e-9, "escalón: energía"); T.ok(w.y2 > w.yc, "escalón: rama subcrítica")
  w = corre("en5", 3); T.ok(w.ahoga and w.y > 1.5, "escalón alto represa"); T.cerca(w.y + 4 / (19.62 * w.y ^ 2), 0.6 + 1.5 * (4 / 9.81) ^ (1 / 3), 1e-9, "represado: E1 = Emin + Δz")
end

-- diseño ----------------------------------------------------------------
do
  local v = corre("di1"); T.cerca(v.b / v.y, 2 * (sqrt(2) - 1), 1e-9, "máxima eficiencia z = 1"); local A, P = v.sec:geo(v.y); T.cerca(A / P, v.y / 2, 1e-9, "R = y/2")
  T.cerca(A * (A / P) ^ (2 / 3) * sqrt(0.0012) / 0.015, 6, 1e-9, "pasa el caudal"); v = corre("di1", 2); T.cerca(v.b / v.y, 4 * (sqrt(3.25) - 1.5), 1e-9, "mínima infiltración")
  v = corre("di1", 3); A, P = v.sec:geo(v.y); T.cerca(6 / A, 1, 1e-9, "velocidad pedida"); T.cerca(A / 0.025 * (A / P) ^ (2 / 3) * sqrt(0.0008), 6, 1e-9, "velocidad: Manning")
  for f = 1, 4 do v = corre("di1", 1, { f = f }); A, P = v.sec:geo(v.y); T.cerca(A * (A / P) ^ (2 / 3) * sqrt(0.0012) / 0.015, 6, 1e-8, "forma " .. f) end
  falla("di1", 3, { V = 3 }, "no hay sección")
end

-- flujo variado, contra la ecuación diferencial ---------------------------
do
  local v = corre("fg2", 1, { N = 200 }); T.cerca(v.y2, ref.m1_2000, 2e-5, "M1 a 2000 m"); v = corre("fg2", 3, { N = 200 }); T.cerca(v.y2, ref.m3_40, 1e-4, "M3 a 40 m")
  for _, id in ipairs({ "fg3", "fg4" }) do v = corre(id, 1, { h = 2, yf = 2.6, N = 200 }); T.cerca(v.L[#v.L][1], ref.x_3_2, 1e-4, id .. " de 3 a 2.6") end
  v = corre("fg5", 1, { h = 2, yf = 2.5 }); T.cerca(v.L[#v.L][1], ref.x_rect, 2e-2, "Bakhmeteff de 3 a 2.5"); v = corre("fg5", 1, { sb = 1e5, Q = 2e5, l = 2, C = 45, S = 0.0008, h = 2, yf = 2.2 }); T.cerca(v.L[#v.L][1], ref.x_bresse, 1e-4, "Bakhmeteff en canal muy ancho por Chézy: exacto"); v = corre("fg6", 2); T.cerca(v.L[#v.L][1], ref.x_bresse, 1e-9, "Bresse contra la integral")
  for _, q in ipairs({ { 1, "M1" }, { 2, "S3" }, { 3, "H3" }, { 4, "A2" } }) do T.ok(corre("fg1", q[1]).cl == q[2], "clase " .. q[2]) end
  T.ok(corre("fg1", 1, { y = 1.2 }).cl == "M2" and corre("fg1", 1, { y = 0.5 }).cl == "M3" and corre("fg1", 2, { y = 2 }).cl == "S1" and corre("fg1", 2, { y = 0.9 }).cl == "S2", "M2, M3, S1, S2")
  falla("fg3", 1, { h = 2, yf = 0.5 }, "crítico"); falla("fg3", 1, { h = 2, yf = 1.2 }, "normal"); falla("fg5", 1, { S = 0 }, "S0 > 0")
end

-- obras -----------------------------------------------------------------
do
  local v = corre("ob1"); T.cerca(v.Cd, 0.62 / sqrt(1 + 0.62 * 0.25), 1e-9, "Cd de Cc"); T.cerca(corre("ob1", 3, { Q = v.Q }).a, 0.5, 1e-8, "abertura de vuelta")
  v = corre("ob1", 2); T.cerca(v.Q, ref.ahogada[1], 1e-8, "compuerta ahogada, Q"); T.cerca(v.ys, ref.ahogada[2], 1e-8, "compuerta ahogada, y")
  v = corre("ob2", 1, { N = 200 }); T.cerca(v.x, ref.x_resalto, 1e-3, "posición del resalto"); v = corre("ob3", 1, { i = 2 }); T.cerca(v.y, ref.rapida, 1e-6, "rápida, d al pie")
  T.cerca(corre("ob3", 1, { i = 2, N = 10 }).y, ref.rapida, 1e-6, "rápida con pocos tramos")
  -- cuencos: ejemplos de HEC-14 (2006), cap. 8
  v = corre("ob4", 1, { t = 2, zt = 27.96 }); T.cerca(v.z1, 25.7, 2e-3, "HEC-14, resalto libre: z1"); T.cerca(v.y1, 0.302, 5e-3, "HEC-14: y1"); T.cerca(v.y2, 3.1, 1e-2, "HEC-14: y2"); T.cerca(v.L, 18.9, 1e-2, "HEC-14: LB")
  local sf = 4.5 * 2.41 / (0.85 * 6.1 ^ 0.76); T.cerca(sf, 3.2, 2e-2, "HEC-14: SAF, LB"); v = corre("ob4", 3); T.cerca(v.L, 4.5 * v.y2 / (v.C * v.fr ^ 0.76), 1e-9, "SAF")
  v = corre("ob5"); T.cerca(v.Ld, 3.85008, 1e-5, "Rand, Ld (publicado: 3.85008)")
end

-- aforos y conducción ---------------------------------------------------
do
  T.cerca(corre("af1").Q, 0.164575, 1e-5, "Francis (publicado: 0.164575)"); T.cerca(corre("af1", 2).Q, 1.4 * 0.25 ^ 2.5, 1e-9, "triangular 90°")
  for e = 1, 6 do local v, _, d = corre("af1", e); T.cerca(corre("af1", e, { k = 2, Q = v.Q }).h, d.h, 1e-7, "vertedero " .. e .. ": carga de vuelta") end
  T.cerca(corre("af2", 1, { h = 0.3048 }).Q, 4 * 0.0283168, 1e-5, "Parshall 1 ft, ha = 1 ft"); T.cerca(corre("af2", 1, { w = 15, h = 0.6096 }).Q, 39.38 * 2 ^ 1.6 * 0.0283168, 1e-5, "Parshall 10 ft")
  local v = corre("af3"); local w = corre("af3", 1, { m = 2 }); T.cerca(v.Q, w.Q, 0.08, "los dos métodos de aforo se parecen"); T.cerca(w.A, 4.9, 1e-9, "área del aforo")
  T.cerca(corre("af4").Q, ref.conduccion, 1e-8, "conducción, Colebrook"); T.cerca(corre("af4", 1, { k = 3, Q = ref.conduccion }).D, 0.5, 1e-7, "diámetro de vuelta"); T.cerca(corre("af4", 1, { k = 2, Q = ref.conduccion }).H, 2, 1e-7, "desnivel de vuelta")
  v = corre("la1"); T.cerca(v.T.Q[2], 80 / 3125, 1e-12, "semejanza, Q")
end
-- unidades: ida y vuelta
for i = 1, 3 do U.set(i); for _, c in ipairs({ "tir", "q", "chezy", "cort", "visc" }) do T.cerca(U.int(c, U.val(c, 1.7)), 1.7, 1e-12, "unidades " .. c) end end
-- barrido: toda sección tiene yn y yc coherentes para caudales de chico a grande
U.set(1)
for t = 1, 15 do
  local d = X.defecto(X.m.su2); d.s = t
  local s = S.nueva(d)
  for _, Q in ipairs({ 1e-3, 0.05, 0.5, 2, 5 }) do
    for _, y in ipairs(F.normal(d, s, Q, 0.001)) do T.cerca(F.K(d, s, y) * sqrt(0.001), Q, 1e-7, S.nombres[t] .. " yn, Q = " .. Q) end
    local L = F.critico(d, s, Q); T.ok(#L > 0 or s.ymax, S.nombres[t] .. " tiene yc, Q = " .. Q); for _, y in ipairs(L) do T.cerca(F.fr2(d, s, Q, y), 1, 1e-6, S.nombres[t] .. " yc, Q = " .. Q) end
  end
end
T.fin("test_calculo")
