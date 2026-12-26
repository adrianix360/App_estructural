-- mod/uniforme.lua - Propiedades de la sección, flujo uniforme y rugosidad compuesta.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = require("core.flujo")
local G = require("ui.graf")
local V = require("ui.vistas")
local sqrt, max, min = math.sqrt, math.max, math.min
local X = {}
local function dentro(s, y) M.exige(not s.ymax or y <= s.ymax * (1 + 1e-9), "El tirante pasa de la altura de la sección (" .. U.t("tir", s.ymax or 0) .. ").") end

X.su1 = {
  nom = "Propiedades", que = "A, P, T, R, Dh, centroide y tabla por tirante",
  datos = S.campos({ s = 2, sb = 2, z1 = 1.5, z2 = 1.5 }, { sincr = true, { "y", "Tirante y", "tir", 1.2, pos = true } }),
  ej0 = "Trapecio b = 2, z = 1.5, y = 1.2",
  ej = { { "Rectángulo b = 3, y = 2", { s = 1, sb = 3, y = 2 } }, { "Círculo D = 2, y = 1", { s = 7, sD = 2, y = 1 } }, { "Parábola T0 = 2, y0 = 1", { s = 4, y = 1 } },
    { "Herradura D = 2, y = 1.2", { s = 10, y = 1.2 } }, { "Natural con dos hondonadas", { s = 15, y = 1.5, sP = { { 0, 3 }, { 3, 0 }, { 5, 0 }, { 8, 1 }, { 10, 1 }, { 13, 0.4 }, { 16, 3 } } } } },
  modelo = V.modelo,
  calc = function(d, r)
    local s = S.nueva(d); dentro(s, d.y)
    F.resumen(r, d, s, nil, d.y)
    if s.t == 15 then d.n = 0.03; F.subsecciones(r, d, s, d.y) end
    local top = s.ymax or 1.5 * d.y
    local L, a, t, k, y = {}, {}, {}, {}, {}
    for i = 1, 12 do local z = top * i / 12; local A, P, T = s:geo(z); L[i] = { U.n("tir", z, 4), U.n("area", A, 4), U.n("tir", P, 4), U.n("tir", T, 4), U.n("tir", A / P, 4) } end
    r:sec("Tabla de propiedades"); r:tabla({ "y", "A", "P", "T", "R" }, L, "r")
    for i = 0, 50 do local z = max(1e-6, top * i / 50); local A, P, T = s:geo(z); y[i + 1], a[i + 1], t[i + 1], k[i + 1] = z, A, T, A / P end
    local A = s:geo(d.y)
    r:titular("A = " .. U.t("area", A, 4))
    r.v = { sec = s, y = d.y, a = a, t = t, k = k, Y = y }
  end,
  vistas = { V.nseccion,
    { "Área contra tirante", function(g, d, v) g:xy({ s = { { x = U.serie("area", v.a), y = U.serie("tir", v.Y) } }, x0 = 0, y0 = 0, ex = "A (" .. U.et("area") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "A", ny = "y" }) end },
    { "Espejo T y radio R", function(g, d, v) g:xy({ s = { { x = U.serie("tir", v.t), y = U.serie("tir", v.Y), nom = "T" }, { x = U.serie("tir", v.k), y = U.serie("tir", v.Y), c = G.ROJO, nom = "R" } }, x0 = 0, y0 = 0, ex = U.et("tir"), ey = "y (" .. U.et("tir") .. ")", nx = "T", ny = "y" }) end } },
}

local INC = { "Tirante normal", "Caudal", "Rugosidad (n o C)", "Pendiente S0", "Fondo b" }
local function pide(c, n) local a = c.si; c.si = function(d) return d.k ~= n and (not a or a(d)) end; return c end
local fl = F.campos({ Q = 6, n = 0.025, S = 0.015 })
for _, c in ipairs(fl) do if c[1] == "Q" then pide(c, 2) elseif c[1] == "n" or c[1] == "C" then pide(c, 3) elseif c[1] == "S" then pide(c, 4); c.pos = true end end
local sc = S.campos({ s = 2, sb = 1.5 })
for _, c in ipairs(sc) do if c[1] == "sb" then pide(c, 5) end end
X.su2 = {
  nom = "Flujo uniforme", que = "Manning o Chézy: y, Q, n, S0 o b",
  datos = F.une({ { "k", "Calcular", INC, 1 } }, sc, { { "y", "Tirante y", "tir", 0.9, pos = true, si = function(d) return d.k ~= 1 end } }, fl),
  ej0 = "Trapecio: yn con Q = 6",
  ej = { { "Rectángulo: caudal con y = 1.2", { k = 2, s = 1, sb = 3, y = 1.2, n = 0.014, S = 0.001 } },
    { "Alcantarilla D = 1.2: dos tirantes", { s = 7, sD = 1.2, n = 0.013, Q = 1.24, S = 0.001 } },
    { "Pendiente para Q = 10", { k = 4, s = 2, sb = 3, z1 = 2, z2 = 2, y = 1.4, Q = 10, n = 0.022 } },
    { "Ancho de fondo por Chézy", { k = 5, s = 2, z1 = 1, z2 = 1, y = 1.5, Q = 12, l = 2, C = 50, S = 0.0008 } },
    { "n de un canal aforado", { k = 3, s = 1, sb = 4, y = 1, Q = 5.2, S = 0.0006 } },
    { "Río con llanuras de inundación", { s = 15, Q = 60, n = 0.03, S = 0.001 } } },
  modelo = function(g, d, v) if d.k == 5 and not v then local e = {}; for k, x in pairs(d) do e[k] = x end; e.sb = 1.5 * d.y; V.modelo(g, e) else V.modelo(g, d, v) end end,
  calc = function(d, r)
    local k = d.k
    M.exige(k ~= 5 or d.s == 1 or d.s == 2, "El fondo b se calcula solo en secciones rectangular o trapezoidal.")
    local ley = d.l == 1 and "(1/n)·A·R^(2/3)·√S0" or "C·A·√(R·S0)"
    local it, y, s, yns = {}, d.y, nil, nil
    r:tit("Ecuación"); r:txt("Q = " .. ley)
    if k == 5 then
      local function f(b) d.sb = b; return F.K(d, S.nueva(d), y) * sqrt(d.S) - d.Q end
      M.exige(f(1e-6) < 0, "Con ese tirante el caudal pasa aun sin fondo (b = 0): baje y o el talud.")
      local b = 1
      while f(b) < 0 and b < 1e5 do b = b * 2 end
      b = M.illinois(f, b > 1 and b / 2 or 1e-6, b, it); d.sb = b
      r:txt("Se busca b tal que Q(b) - Q = 0."); F.iteraciones(r, it, "b")
      r:ec("b", "", nil, b, "tir"); r:sec("Resultado"); r:dato("Fondo b", b, "tir"); r:titular("b = " .. U.t("tir", b))
    end
    s = S.nueva(d)
    if k == 1 then
      yns = F.normal(d, s, d.Q, d.S, it)
      if #yns == 0 then
        local qm, ym = F.capacidad(d, s, d.S)
        M.err("El caudal no cabe en la sección. Capacidad máxima: " .. U.t("q", qm) .. " con y = " .. U.t("tir", ym) .. ".")
      end
      y = yns[1]
      r:ec("K", "Q/√S0", nil, d.Q / sqrt(d.S)); r:txt(d.l == 1 and "Se busca y tal que A·R^(2/3)/n = K." or "Se busca y tal que C·A·√R = K.")
      F.iteraciones(r, it)
      r:sec("Resultado"); r:dato("Tirante yn", y, "tir")
      for i = 2, #yns do r:dato("Tirante yn" .. i, yns[i], "tir", "también cumple") end
      r:titular("yn = " .. U.t("tir", y))
    else dentro(s, y) end
    local A, P = s:geo(y)
    local R = A / P
    if k == 2 then
      d.Q = F.K(d, s, y) * sqrt(d.S)
      r:ec("Q", ley, nil, d.Q, "q"); r:sec("Resultado"); r:dato("Caudal Q", d.Q, "q"); r:titular("Q = " .. U.t("q", d.Q))
    elseif k == 3 then
      r:sec("Resultado")
      if d.s == 15 then r:nota("Rugosidad única equivalente para toda la sección.") end
      if d.l == 1 then
        local n = A * R ^ (2 / 3) * sqrt(d.S) / d.Q
        r:ec("n", "A·R^(2/3)·√S0/Q", nil, n); r:dato("n", n); r:titular("n = " .. U.num(n)); d.n = n
        if d.s == 15 then for _, p in ipairs(d.sP) do p.n, p.k = 0, 1 end; s = S.nueva(d) end
      else
        local C = d.Q / (A * sqrt(R * d.S))
        r:ec("C", "Q/(A·√(R·S0))", nil, C, "chezy"); r:dato("C", C, "chezy"); r:titular("C = " .. U.t("chezy", C)); d.C = C
      end
    elseif k == 4 then
      local K = F.K(d, s, y)
      d.S = (d.Q / K) ^ 2
      r:ec("S0", d.l == 1 and "(Q·n/(A·R^(2/3)))²" or "(Q/(C·A))²/R", nil, d.S); r:sec("Resultado"); r:dato("Pendiente S0", d.S); r:titular("S0 = " .. U.num(d.S))
    end
    local fr = F.resumen(r, d, s, d.Q, y, "Sección en flujo uniforme")
    F.subsecciones(r, d, s, y, d.Q)
    local yc = F.critico(d, s, d.Q)
    if #yc > 0 then r:sec("Comparación"); r:dato("Tirante crítico", yc[1], "tir"); r:dato("τ0 = γ·R·S0", U.gw() * R * d.S, "cort") end
    if s.cerrada then local qm, ym = F.capacidad(d, s, d.S); r:dato("Q máximo", qm, "q", "con y = " .. U.t("tir", ym, 4)); r:dato("Llenado y/alto", 100 * y / s.ymax, "pct") end
    r.v = { sec = s, y = y, ny = "yn", yns = yns, Q = d.Q, S = d.S, yc = yc[1], ys = yc[1] and { { yc[1], "yc", G.ROJO } }, fr = fr, b = d.sb, n = d.n }
  end,
  vistas = { V.nseccion, V.nQ, V.nE },
}

X.su3 = {
  nom = "Rugosidad compuesta", que = "n equivalente de un contorno con varios materiales",
  datos = { { "t", "Tramos", nil, tabla = { { "P", "P mojado", "tir", 1, pos = true }, { "n", "n", nil, 0.015, pos = true }, { "A", "A", "area", 0, min = 0, desc = "Opcional: área que le toca, para Lotter" } },
      filas = { { 1.5, 0.014 }, { 3, 0.025 }, { 1.5, 0.014 } }, min = 1, max = 20 },
    { "A", "Área total", "area", 4.5, pos = true }, { "S", "Pendiente S0", nil, 0.001, pos = true } },
  ej0 = "Fondo de tierra y paredes de concreto",
  calc = function(d, r)
    local P, a, b, c, e, As, L, nom = 0, 0, 0, 0, 0, 0, {}, { "Horton-Einstein", "Pavlovskii", "Lotter", "Promedio por P" }
    for _, t in ipairs(d.t) do As = As + t.A end
    local conA = As > 0
    if conA then M.exige(math.abs(As - d.A) < 0.02 * d.A, "Las áreas de los tramos no suman el área total.") end
    for _, t in ipairs(d.t) do P = P + t.P end
    local R = d.A / P
    for _, t in ipairs(d.t) do
      a, b, e = a + t.P * t.n ^ 1.5, b + t.P * t.n ^ 2, e + t.P * t.n
      c = c + t.P * (conA and t.A / t.P or R) ^ (5 / 3) / t.n
    end
    local n = { (a / P) ^ (2 / 3), sqrt(b / P), P * R ^ (5 / 3) / c, e / P }
    r:tit("n equivalente"); r:ec("P", "Σ Pi", nil, P, "tir"); r:ec("R", "A/P", nil, R, "tir")
    r:ec("n Horton-Einstein", "(Σ Pi·ni^1.5/P)^(2/3)", nil, n[1]); r:ec("n Pavlovskii", "√(Σ Pi·ni²/P)", nil, n[2])
    r:ec("n Lotter", "P·R^(5/3)/Σ(Pi·Ri^(5/3)/ni)" .. (conA and "" or ", con Ri = R"), nil, n[3])
    r:sec("n equivalente")
    for i = 1, 4 do L[i] = { nom[i], U.num(n[i], 4), U.n("q", d.A * R ^ (2 / 3) * sqrt(d.S) / n[i]) }; r:dato(nom[i], n[i]) end
    r:sec("Caudal con cada método"); r:tabla({ "Método", "n", "Q (" .. U.et("q") .. ")" }, L)
    r:titular("n = " .. U.num(n[1], 4)); r.v = { n = n, t = d.t }
  end,
  vistas = { { "n de cada tramo", function(g, d, v)
    local x, y, X0 = { 0 }, {}, 0
    y[1] = d.t[1].n
    for i, t in ipairs(d.t) do if i > 1 then x[#x + 1] = U.val("tir", X0); y[#y + 1] = t.n end; X0 = X0 + t.P; x[#x + 1] = U.val("tir", X0); y[#y + 1] = t.n end
    g:xy({ s = { { x = x, y = y, nom = "n" }, { x = { 0, x[#x] }, y = { v.n[1], v.n[1] }, c = G.ROJO, raya = true, nom = "n equivalente" } }, y0 = 0, ex = "P (" .. U.et("tir") .. ")", ey = "n", nx = "P", ny = "n" })
  end } },
}
return X
