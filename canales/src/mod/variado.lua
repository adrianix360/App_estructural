-- mod/variado.lua - Flujo gradualmente variado: clasificación, paso estándar, paso directo, integración gráfica, Bakhmeteff y Bresse.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = require("core.flujo")
local P = require("core.perfil")
local G = require("ui.graf")
local V = require("ui.vistas")
local sqrt, max, min, abs, floor = math.sqrt, math.max, math.min, math.abs, math.floor
local X = {}
local function base(extra, def, fl)
  def = def or {}
  local a = { s = 2, sb = 3, z1 = 1.5, z2 = 1.5 }
  for k, v in pairs(def) do a[k] = v end
  return F.une(S.campos(a), F.campos(fl or { Q = 12, n = 0.025, S = 0.0008 }), extra)
end
local function inicio(d, r)
  local s = S.nueva(d)
  M.exige(not s.ymax or d.y < s.ymax, "El tirante de control pasa de la altura de la sección.")
  local L = F.critico(d, s, d.Q)
  local c = P.ctx(d, s, #L > 1 and d.y > L[1])
  M.exige(abs(d.y - c.yc) > 1e-6 * c.yc, "El control está en el tirante crítico: use un valor un poco mayor o menor.")
  local cl = P.clase(c, d.y)
  r:tit("Clasificación"); r:ec("dy/dx", "(S0 - Sf)/(1 - Fr²)"); r:ec("yc", "", nil, c.yc, "tir")
  if c.yn then r:ec("yn", "", nil, c.yn, "tir") else r:txt(d.S > 0 and "El caudal normal no cabe en la sección." or "Sin tirante normal: S0 no es positiva.") end
  r:ec("Sc", "", nil, F.Sf(d, s, d.Q, c.yc)); r:ec("dy/dx en el control", "", nil, P.f(c, d.y)); r:txt("Perfil " .. cl .. ": " .. P.dice[cl] .. ".")
  r:sec("Clasificación"); r:dato("Perfil", cl); r:nota(P.dice[cl]); r:dato("yn", c.yn or "no hay", c.yn and "tir"); r:dato("yc", c.yc, "tir"); r:dato("Sc", F.Sf(d, s, d.Q, c.yc))
  r:dato("Se calcula hacia", d.y > c.yc and "aguas arriba" or "aguas abajo")
  return s, c, cl
end
local function tabla(r, L, max1)
  local T, k = {}, max(1, math.ceil(#L / (max1 or 40)))
  for i, q in ipairs(L) do if (i - 1) % k == 0 or i == #L then T[#T + 1] = { U.n("long", q[1], 5), U.n("tir", q[2], 5), U.n("vel", q[6], 4), U.n("tir", q[4], 5), U.num(q[5], 4), U.n("tir", q[3], 5) } end end
  r:sec("Perfil calculado"); r:tabla({ "x", "y", "V", "E", "Sf", "z fondo" }, T)
end
local function cierra(r, d, s, c, cl, L)
  local u = L[#L]
  r:dato("Longitud", abs(u[1]), "long", u[1] < 0 and "hacia aguas arriba" or "hacia aguas abajo"); r:dato("Tirante final", u[2], "tir")
  tabla(r, L)
  r:titular(cl .. ", L = " .. U.t("long", abs(u[1]), 4))
  r.v = { sec = s, y = d.y, y2 = u[2], ny2 = "final", yn = c.yn, yc = c.yc, Q = d.Q, S = d.S, L = L, cl = cl, ys = { c.yn and { c.yn, "yn", G.VERDE } or { c.yc, "yc", G.ROJO }, c.yn and { c.yc, "yc", G.ROJO } or nil } }
end
local vper = { "Perfil longitudinal", function(g, d, v) V.perfil(g, v.L, { yn = v.yn, yc = v.yc }) end }
local vty = { "Tirante contra distancia", function(g, d, v)
  local x, y = {}, {}
  for i, q in ipairs(v.L) do x[i], y[i] = U.val("long", q[1]), U.val("tir", q[2]) end
  local a, b = x[1], x[#x]
  local L = { { x = x, y = y, nom = "y" }, { x = { a, b }, y = { U.val("tir", v.yc), U.val("tir", v.yc) }, c = G.ROJO, raya = true, nom = "yc" } }
  if v.yn and v.yn < 1e3 then L[3] = { x = { a, b }, y = { U.val("tir", v.yn), U.val("tir", v.yn) }, c = G.VERDE, raya = true, nom = "yn" } end
  g:xy({ s = L, y0 = 0, ex = "x (" .. U.et("long") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "x", ny = "y" })
end }
local VI = { vper, vty, V.nE, V.nseccion }

X.fg1 = {
  nom = "Clasificar el perfil", que = "Pendiente M, S, C, H o A y zona 1, 2 o 3",
  datos = base({ { "y", "Tirante y", "tir", 2.2, pos = true } }), ej0 = "Canal de pendiente suave, y = 2.2",
  ej = { { "Pendiente fuerte, y = 0.7", { S = 0.02, y = 0.7 } }, { "Fondo horizontal", { S = 0, y = 0.5 } }, { "Contrapendiente", { S = -0.001, y = 1.5 } } },
  modelo = V.modelo,
  calc = function(d, r)
    local s, c, cl = inicio(d, r)
    F.resumen(r, d, s, d.Q, d.y)
    r:titular("Perfil " .. cl); r.v = { sec = s, y = d.y, yn = c.yn, yc = c.yc, Q = d.Q, S = d.S, cl = cl, c = c, ys = { c.yn and { c.yn, "yn", G.VERDE } or nil, { c.yc, "yc", G.ROJO } } }
    if not c.yn then r.v.ys = { { c.yc, "yc", G.ROJO } } end
    -- croquis: integra desde el control hasta cerca de su límite
    local sub = d.y > c.yc
    local L0 = d.y / max(1e-5, abs(d.S - F.Sf(d, s, d.Q, c.yc)))
    r.v.L = P.estandar(c, 0, d.y, 0, (sub and -1 or 1) * min(L0, 400 * d.y) / 30, 30)
  end,
  vistas = { { "Croquis del perfil", vper[2] }, V.nE, V.nseccion },
}
X.fg2 = {
  nom = "Paso estándar", que = "Tirante a distancias dadas desde un control",
  datos = base({ { "y", "y de control", "tir", 3, pos = true, desc = "En x = 0" }, { "L", "Longitud", "long", 2000, pos = true }, { "N", "Tramos", nil, 40, min = 2, max = 200 } }),
  ej0 = "Remanso M1 detrás de una presa", ej = { { "Caída libre M2", { y = 1.11, L = 800 } }, { "Chorro M3 bajo una compuerta", { y = 0.35, L = 40, N = 20 } }, { "Remanso S1 en pendiente fuerte", { S = 0.02, y = 2.5, L = 70, N = 35 } } },
  modelo = V.modelo,
  calc = function(d, r, paso)
    local s, c, cl = inicio(d, r)
    local n = floor(d.N)
    r:tit("Paso estándar"); r:txt("z1 + E1 = z2 + E2 + (Sf1 + Sf2)/2·Δx; en cada tramo se despeja y2."); r:ec("Δx", "L/N", nil, d.L / n, "long")
    local L, corte = P.estandar(c, 0, d.y, 0, (d.y > c.yc and -1 or 1) * d.L / n, n, paso)
    M.exige(#L > 1, "El perfil llega al tirante crítico en el primer tramo: use una longitud menor o más tramos.")
    r:sec("Resultado")
    if corte then r:nota("El perfil llega al tirante crítico antes de completar la longitud: ahí hay un resalto o un control."); r:txt("El cálculo se detiene porque el perfil llega al crítico.") end
    cierra(r, d, s, c, cl, L)
  end, vistas = VI,
}
local HASTA = { "Cerca del normal (1 %)", "Un tirante dado" }
local function final(d, c)
  if d.h == 2 then P.tramo(c, d.y, d.yf); return d.yf end
  M.exige(c.yn, "Sin tirante normal: indique el tirante final.")
  M.exige(abs(d.y / c.yn - 1) > 0.0101, "El control ya está a menos de 1 % del normal.")
  local y = d.y > c.yn and 1.01 * c.yn or 0.99 * c.yn
  P.tramo(c, d.y, y); return y
end
local function ext(n) return { { "y", "y de control", "tir", 3, pos = true, desc = "En x = 0" }, { "h", "Hasta", HASTA, 1 }, { "yf", "Tirante final", "tir", 2, pos = true, si = function(d) return d.h == 2 end }, { "N", "Tramos", nil, n, min = 2, max = 200 } } end
local function directo(trap)
  return function(d, r)
    local s, c, cl = inicio(d, r)
    local y2, n = final(d, c), floor(d.N)
    if trap then r:tit("Integración gráfica"); r:txt("x = ∫ f(y)·dy, con f(y) = dx/dy = (1 - Fr²)/(S0 - Sf), por la regla del trapecio.")
    else r:tit("Paso directo"); r:txt("Δx = (E2 - E1)/(S0 - Sfm), con Sfm = (Sf1 + Sf2)/2 y tramos iguales de tirante.") end
    local L = P.directo(c, d.y, y2, n, trap)
    r:sec("Resultado")
    if (L[#L][1] < 0) ~= (d.y > c.yc) then r:nota("Aviso: el perfil avanza contra el sentido de control del flujo.") end
    cierra(r, d, s, c, cl, L)
    if n < 200 then local W = P.directo(c, d.y, y2, 200, trap); r:sec("Precisión"); r:dato("L con 200 tramos", abs(W[#W][1]), "long", "para comparar con " .. n) end
  end
end
X.fg3 = { nom = "Paso directo", que = "Distancia entre dos tirantes", datos = base(ext(20)), ej0 = "Remanso M1 desde y = 3", ej = { { "Perfil S2 desde el crítico", { S = 0.02, y = 0.98, h = 1, N = 30 } }, { "Fondo horizontal H3", { S = 0, y = 0.4, h = 2, yf = 0.9 } } },
  modelo = V.modelo, calc = directo(false), vistas = VI }
X.fg4 = { nom = "Integración gráfica", que = "Área bajo la curva dx/dy", datos = base(ext(20)), ej0 = "Remanso M1 desde y = 3", modelo = V.modelo, calc = directo(true),
  vistas = { vper, { "Curva dx/dy", function(g, d, v)
    local x, y = {}, {}
    for i, q in ipairs(v.L) do x[i], y[i] = U.val("tir", q[2]), q.f * U.val("long", 1) / U.val("tir", 1) end
    g:xy({ s = { { x = x, y = y, pts = true } }, ex = "y (" .. U.et("tir") .. ")", ey = "dx/dy", nx = "y", ny = "dx/dy" })
  end }, vty, V.nseccion } }

-- F(u, N): su derivada es 1/(1 - u^N) a ambos lados de u = 1; se integra la diferencia entre dos valores
local function dF(u1, u2, N)
  local n, s = 8, 0
  -- el integrando crece cerca de u = 1: tramos en progresión hacia el extremo más cercano a 1
  local a, b, sg = u1, u2, 1
  if abs(b - 1) > abs(a - 1) then a, b, sg = u2, u1, -1 end
  local ka, kb = abs(a - 1), abs(b - 1)
  local q, x = (kb / ka) ^ (1 / n), a
  local dir = a > 1 and 1 or -1
  for i = 1, n do local z = 1 + dir * ka * q ^ i; s = s + M.gauss(function(u) return 1 / (1 - u ^ N) end, x, z); x = z end
  return sg * s
end
X.fg5 = {
  nom = "Bakhmeteff-Chow", que = "Exponentes hidráulicos M y N",
  datos = base(ext(12), { s = 1, sb = 4 }, { Q = 10, n = 0.025, S = 0.001 }), ej0 = "Rectángulo b = 4, remanso", ej = { { "Trapecio, remanso M1", { s = 2, sb = 3, Q = 12, S = 0.0008 } } }, modelo = V.modelo,
  calc = function(d, r)
    M.exige(d.S > 0, "El método requiere S0 > 0. Use el paso directo.")
    local s, c, cl = inicio(d, r)
    M.exige(c.yn, "El tirante normal no cabe en la sección.")
    local y2, n = final(d, c), floor(d.N)
    local ym = (d.y + y2) / 2
    local h = 1e-4 * ym
    local A, Pm, T = s:geo(ym)
    local _, p2, t2 = s:geo(ym + h); local _, p1, t1 = s:geo(ym - h)
    local dT, dP, R = (t2 - t1) / (2 * h), (p2 - p1) / (2 * h), A / Pm
    local m = ym / A * (3 * T - A / T * dT)
    local N = d.l == 1 and 2 * ym / (3 * A) * (5 * T - 2 * R * dP) or ym / A * (3 * T - R * dP)
    M.exige(N > m - 1, "Los exponentes no permiten usar el método en esta sección. Use el paso directo.")
    local J = N / (N - m + 1)
    local k = (c.yc / c.yn) ^ m * J / N
    r:tit("Bakhmeteff-Chow"); r:ec("y medio", "", nil, ym, "tir"); r:ec("M", "(y/A)·(3T - (A/T)·dT/dy)", nil, m); r:ec("N", d.l == 1 and "(2y/3A)·(5T - 2R·dP/dy)" or "(y/A)·(3T - R·dP/dy)", nil, N); r:ec("J", "N/(N - M + 1)", nil, J)
    r:txt("u = y/yn, v = u^(N/J)"); r:txt("x = yn/S0·[u - F(u,N) + (yc/yn)^M·(J/N)·F(v,J)]"); r:txt("F(u,N) = ∫du/(1 - u^N), integrada con Gauss.")
    local L, x, Tb = {}, 0, {}
    for i = 0, n do
      local y = d.y + (y2 - d.y) * i / n
      local u, v = y / c.yn, (y / c.yn) ^ (N / J)
      if i > 0 then
        local a = L[i]
        x = x + c.yn / d.S * (u - a.u - dF(a.u, u, N) + k * dF(a.v, v, J))
      end
      L[i + 1] = { x, y, -d.S * x, F.E(d, s, d.Q, y), F.Sf(d, s, d.Q, y), d.Q / s:geo(y), u = u, v = v }
      Tb[i + 1] = { U.n("tir", y, 4), U.num(u, 5), U.num(v, 5), U.n("long", x, 5) }
    end
    r:tabla({ "y", "u", "v", "x" }, Tb, "m")
    r:sec("Resultado"); r:dato("M", m); r:dato("N", N); r:dato("J", J)
    cierra(r, d, s, c, cl, L)
  end, vistas = VI,
}
X.fg6 = {
  nom = "Bresse", que = "Canal rectangular muy ancho, ley de Chézy",
  datos = { { "q", "q por ancho", "qu", 2, pos = true, desc = "Caudal por unidad de ancho" }, { "l", "Resistencia", F.leyes, 1, desc = "Con Manning: C = yn^(1/6)/n" }, { "n", "n de Manning", nil, 0.025, pos = true, si = function(d) return d.l == 1 end, valores = F.TN, desc = "V: tabla de valores" },
    { "C", "C de Chézy", "chezy", 50, pos = true, si = function(d) return d.l == 2 end }, { "S", "Pendiente S0", nil, 0.0005, pos = true }, { "y", "y de control", "tir", 3, pos = true, desc = "En x = 0" },
    { "h", "Hasta", HASTA, 1 }, { "yf", "Tirante final", "tir", 2, pos = true, si = function(d) return d.h == 2 end }, { "N", "Tramos", nil, 12, min = 2, max = 200 } },
  ej0 = "q = 2, remanso desde y = 3", ej = { { "C = 45, hasta y = 2.2", { l = 2, C = 45, h = 2, yf = 2.2, S = 0.0008 } } },
  modelo = function(g, d) V.seccion(g, S.nueva({ s = 1, sb = 4 * d.y }), d.y) end,
  calc = function(d, r)
    local g = U.g()
    local yc = (d.q ^ 2 / g) ^ (1 / 3)
    local yn, C
    if d.l == 1 then yn = (d.q * d.n / sqrt(d.S)) ^ 0.6; C = yn ^ (1 / 6) / d.n else C = d.C; yn = (d.q ^ 2 / (C * C * d.S)) ^ (1 / 3) end
    local e = { s = 1, sb = 1, Q = d.q, l = 2, C = C, S = d.S, al = 1 }
    local ancho = setmetatable({ t = 1, d = e, geo = function(_, y) return y, 1, 1, y * y / 2 end }, { __index = S })
    local c = { d = e, s = ancho, Q = d.q, S = d.S, yn = yn, yc = yc }
    local y2, n, cl = final(d, c), floor(d.N), P.clase(c, d.y)
    local function phi(t) return math.log((t * t + t + 1) / (t - 1) ^ 2) / 6 - math.atan(sqrt(3) / (2 * t + 1)) / sqrt(3) end
    r:tit("Clasificación"); r:ec("yc", "(q²/g)^(1/3)", nil, yc, "tir"); r:ec("yn", d.l == 1 and "(q·n/√S0)^(3/5)" or "(q²/(C²·S0))^(1/3)", nil, yn, "tir"); r:ec("C", "", nil, C, "chezy"); r:txt("Perfil " .. cl .. ": " .. P.dice[cl] .. ".")
    r:tit("Bresse"); r:txt("η = y/yn;  x = yn/S0·[η - (1 - (yc/yn)³)·φ(η)]"); r:txt("φ(η) = 1/6·ln[(η²+η+1)/(η-1)²] - 1/√3·atan[√3/(2η+1)]"); r:ec("1 - (yc/yn)³", "", nil, 1 - (yc / yn) ^ 3)
    local function xx(y) local t = y / yn; return yn / d.S * (t - (1 - (yc / yn) ^ 3) * phi(t)) end
    local L, T, x0 = {}, {}, xx(d.y)
    for i = 0, n do local y = d.y + (y2 - d.y) * i / n; local x = xx(y) - x0; L[i + 1] = { x, y, -d.S * x, y + d.q ^ 2 / (2 * g * y * y), d.q ^ 2 / (C * C * y ^ 3), d.q / y }; T[i + 1] = { U.n("tir", y, 4), U.num(y / yn, 5), U.num(phi(y / yn), 5), U.n("long", x, 5) } end
    r:tabla({ "y", "η", "φ", "x" }, T, "m")
    r:sec("Clasificación"); r:dato("Perfil", cl); r:nota(P.dice[cl]); r:dato("yn", yn, "tir"); r:dato("yc", yc, "tir"); r:dato("C", C, "chezy")
    r:sec("Resultado"); cierra(r, d, ancho, c, cl, L)
  end, vistas = { vper, vty },
}
return X
