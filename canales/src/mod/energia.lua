-- mod/energia.lua - Tirante crítico, energía específica, fuerza específica, resalto y transiciones.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = require("core.flujo")
local G = require("ui.graf")
local V = require("ui.vistas")
local R = require("mod.resalto")
local sqrt, max, min, abs = math.sqrt, math.max, math.min, math.abs
local X = {}
local function sin_n(def) return F.campos(def, ",l,n,C,S,") end
local function dentro(s, y, nom) M.exige(not s.ymax or y < s.ymax, (nom or "El tirante") .. " pasa de la altura de la sección.") end

X.en1 = {
  nom = "Flujo crítico", que = "yc, Emin y pendiente crítica; varios yc si hay bancos",
  datos = F.une({ { "k", "Calcular", { "Tirante crítico", "Caudal crítico" }, 1 } }, S.campos({ s = 2, sb = 3, z1 = 1.5, z2 = 1.5 }),
    { { "y", "Tirante y", "tir", 1, pos = true, si = function(d) return d.k == 2 end } }, F.campos({ Q = 10, n = 0.014 }, ",S,")),
  ej0 = "Trapecio b = 3, Q = 10",
  ej = { { "Rectángulo b = 2, Q = 4", { s = 1, sb = 2, Q = 4 } }, { "Herradura D = 2, Q = 3", { s = 10, sD = 2, Q = 3 } }, { "Caudal crítico con y = 0.8", { k = 2, y = 0.8 } },
    { "Cauce con llanuras, α(y)", { s = 15, Q = 95, cr = 2 } }, { "El mismo cauce, momentum β(y)", { s = 15, Q = 95, cr = 3 } } },
  modelo = function(g, d, v) if d.k == 1 and not v then local s = S.nueva(d); g.sin_y = true; V.seccion(g, s, s.ymax and 0.5 * s.ymax or 0.5 * (d.sb or 1)) else V.modelo(g, d, v) end end,
  calc = function(d, r)
    local s, it, L = S.nueva(d), {}, nil
    r:tit("Condición crítica")
    r:txt(d.s == 15 and s.ns > 1 and d.cr > 1 and (d.cr == 2 and "Mínimo de E(y) = y + α(y)·Q²/(2gA²)" or "Mínimo de M(y) = β(y)·Q²/(gA) + I") or "α·Q²·T/(g·A³) = 1")
    if d.k == 2 then
      dentro(s, d.y)
      M.exige(s.ns == 1 or d.cr == 1, "Con bancos, el caudal crítico se calcula con el criterio de sección única.")
      local A, _, T = s:geo(d.y)
      d.Q = sqrt(U.g() * A ^ 3 / (T * d.al)); L = { d.y }
      r:ec("Q", "√(g·A³/(α·T))", nil, d.Q, "q")
    else
      L = F.critico(d, s, d.Q, it)
      M.exige(#L > 0, "No hay tirante crítico dentro de la sección: el caudal no cabe.")
      F.iteraciones(r, it)
    end
    r:sec("Resultado")
    if d.k == 2 then r:dato("Caudal crítico", d.Q, "q") end
    for i, y in ipairs(L) do
      local e = #L > 1 and i or ""
      r:dato("yc" .. e, y, "tir"); r:dato("Emin" .. e, F.E(d, s, d.Q, y), "tir")
      r:ec("yc" .. e, "", nil, y, "tir")
    end
    if #L > 1 then
      local a, k = 1 / 0, 1
      for i, y in ipairs(L) do local e = d.cr == 3 and F.M(d, s, d.Q, y) or F.E(d, s, d.Q, y); if e < a then a, k = e, i end end
      r:nota("Hay " .. #L .. " mínimos; el menor es el de yc" .. k .. ".")
    end
    local y = L[1]
    local Sc = F.Sf(d, s, d.Q, y)
    r:dato("Pendiente crítica", Sc)
    F.resumen(r, d, s, d.Q, y, "Sección crítica"); r:ec("Sc", "(Q/K)²", nil, Sc); F.subsecciones(r, d, s, y, d.Q)
    if s.ns > 1 and d.cr > 1 then d.cr, L.c = 1, d.cr; local a = F.critico(d, s, d.Q); if a[1] then r:sec("Comparación"); r:dato("yc sección única", a[1], "tir") end; d.cr = L.c end
    r:titular(d.k == 2 and "Qc = " .. U.t("q", d.Q) or "yc = " .. U.t("tir", y))
    local ys = {}
    for i = 2, #L do ys[#ys + 1] = { L[i], "yc" .. i, G.ROJO } end
    r.v = { sec = s, y = y, ny = "yc", ycs = L, yc = L[#L], Q = d.Q, ys = ys, Sc = Sc }
  end,
  vistas = { V.nseccion, V.nE, V.nM },
}

X.en2 = {
  nom = "Energía específica", que = "Tirantes alternos y curva E(y)",
  datos = F.une({ { "k", "Dato", { "Energía E", "Un tirante" }, 1 } }, S.campos({ s = 2, sb = 2, z1 = 1, z2 = 1 }),
    { { "E", "Energía E", "tir", 2, pos = true, si = function(d) return d.k == 1 end }, { "y", "Tirante y", "tir", 0.5, pos = true, si = function(d) return d.k == 2 end } }, sin_n({ Q = 6 })),
  ej0 = "Trapecio, E = 2, Q = 6", ej = { { "Rectángulo: alterno de y = 0.4", { k = 2, s = 1, sb = 3, y = 0.4, Q = 5 } }, { "Circular D = 2, E = 1.5", { s = 7, sD = 2, E = 1.5, Q = 3 } } },
  modelo = V.modelo,
  calc = function(d, r)
    local s = S.nueva(d)
    local yc = F.yc1(d, s, d.Q)
    local Em = F.E(d, s, d.Q, yc)
    local a, b
    r:tit("Energía específica"); r:txt("E = y + α·Q²/(2g·A²)"); r:ec("yc", "α·Q²·T/(g·A³) = 1", nil, yc, "tir"); r:ec("Emin", "E(yc)", nil, Em, "tir")
    if d.k == 1 then
      M.exige(d.E >= Em * (1 - 1e-9), "E es menor que la mínima (" .. U.t("tir", Em) .. "): el caudal no puede pasar con esa energía.")
      local function f(y) return F.E(d, s, d.Q, y) - d.E end
      a, b = F.rama(s, f, yc, false), F.rama(s, f, yc, true)
    else
      dentro(s, d.y); d.E = F.E(d, s, d.Q, d.y)
      local o = F.alterno(d, s, d.Q, d.y, yc)
      if d.y < yc then a, b = d.y, o else a, b = o, d.y end
      r:ec("E", "y + α·Q²/(2g·A²)", nil, d.E, "tir")
    end
    r:txt("Se resuelve E(y) = E a cada lado de yc.")
    r:sec("Tirantes alternos"); r:dato("E", d.E, "tir")
    local function linea(n, y, t)
      if not y then r:dato(n, "no cabe", nil, t); return end
      local fr = sqrt(F.fr2(d, s, d.Q, y)); r:dato(n, y, "tir", t .. ", Fr = " .. U.num(fr, 4)); r:ec(n, "", nil, y, "tir")
    end
    linea("y1", a, "supercrítico"); linea("y2", b, "subcrítico")
    r:dato("yc", yc, "tir"); r:dato("Emin", Em, "tir")
    if a then F.resumen(r, d, s, d.Q, a, "Tirante y1") end; if b then F.resumen(r, d, s, d.Q, b, "Tirante y2") end
    r:titular("y = " .. (a and U.n("tir", a, 4) or "-") .. " y " .. (b and U.t("tir", b, 4) or "-"))
    r.v = { sec = s, y = a or b, ny = a and "y1" or "y2", y2 = a and b, yc = yc, Q = d.Q, ys = { { yc, "yc", G.ROJO }, a and b and { b, "y2", G.MORADO } or nil } }
  end,
  vistas = { V.nE, V.nseccion },
}

X.en3 = {
  nom = "Fuerza específica", que = "Tirantes conjugados y curva M(y)",
  datos = F.une(S.campos({ s = 2, sb = 2, z1 = 1, z2 = 1 }), { { "y", "Tirante y1", "tir", 0.4, pos = true } }, sin_n({ Q = 6 })),
  ej0 = "Trapecio, y1 = 0.4", ej = { { "Triangular z = 1, y1 = 0.6", { s = 3, y = 0.6, Q = 2 } } }, modelo = V.modelo,
  calc = function(d, r)
    local s = S.nueva(d); dentro(s, d.y)
    local yc = F.yc1(d, s, d.Q, d.s == 15)
    local M0, y2 = F.M(d, s, d.Q, d.y), F.conjugado(d, s, d.Q, d.y, yc)
    r:tit("Fuerza específica"); r:txt("M = β·Q²/(g·A) + A·ȳ"); r:ec("M(y1)", "", nil, M0, "prim"); r:ec("yc", "mínimo de M", nil, yc, "tir")
    M.exige(y2, "El conjugado no cabe en la sección: el conducto trabajaría lleno.")
    r:txt("Se resuelve M(y2) = M(y1) al otro lado de yc."); r:ec("y2", "", nil, y2, "tir")
    r:sec("Conjugados"); r:dato("y1", d.y, "tir"); r:dato("y2", y2, "tir"); r:dato("M", M0, "prim"); r:dato("Mmin", F.M(d, s, d.Q, yc), "prim", "en yc = " .. U.t("tir", yc, 4))
    r:dato("Fuerza γ·M", U.gw() * M0, "fuerza")
    F.resumen(r, d, s, d.Q, d.y, "Tirante y1"); F.resumen(r, d, s, d.Q, y2, "Tirante y2")
    r:titular("y2 = " .. U.t("tir", y2)); r.v = { sec = s, y = d.y, ny = "y1", y2 = y2, yc = yc, Q = d.Q, ys = { { y2, "y2", G.MORADO }, { yc, "yc", G.ROJO } } }
  end,
  vistas = { V.nM, V.nE, V.nseccion },
}

X.en4 = {
  nom = "Resalto hidráulico", que = "Conjugado, longitud, tipo y energía disipada",
  datos = F.une({ { "k", "Se conoce", { "y1 (antes)", "y2 (después)" }, 1 } }, S.campos({ s = 1, sb = 3 }), { { "y", "Tirante", "tir", 0.31, pos = true } }, sin_n({ Q = 5.31094 }), { { "m", "Longitud por", R.metodos, 1 } }),
  ej0 = "Rectángulo b = 3, y1 = 0.31", ej = { { "Trapecio, y1 = 0.5, Q = 20", { s = 2, sb = 5, y = 0.5, Q = 20 } }, { "Se conoce y2 = 2.4", { k = 2, s = 1, sb = 4, y = 2.4, Q = 12, m = 2 } }, { "Circular D = 1.5", { s = 7, sD = 1.5, y = 0.35, Q = 1.2, m = 3 } } },
  modelo = V.modelo,
  calc = function(d, r)
    local s = S.nueva(d); dentro(s, d.y)
    local yc = F.yc1(d, s, d.Q, d.s == 15 and d.k == 2)
    M.exige(d.k == 2 or d.y < yc, "y1 debe ser supercrítico: menor que yc = " .. U.t("tir", yc) .. ".")
    M.exige(d.k == 1 or d.y > yc, "y2 debe ser subcrítico: mayor que yc = " .. U.t("tir", yc) .. ".")
    local o = F.conjugado(d, s, d.Q, d.y, yc)
    M.exige(o, "El conjugado no cabe en la sección: el conducto trabajaría lleno.")
    local y1, y2 = d.y, o
    if d.k == 2 then y1, y2 = o, d.y end
    local L, dE, fr = R.escribe(r, d, s, d.Q, y1, y2, d.m)
    F.resumen(r, d, s, d.Q, y1, "Antes del resalto"); F.resumen(r, d, s, d.Q, y2, "Después del resalto")
    if d.m == 1 and s.t ~= 1 and s.t ~= 2 and s.t ~= 3 then r:nota("Sieñchin da coeficientes para trapecios; aquí se usó el de paredes verticales.") end
    r:titular((d.k == 1 and "y2 = " or "y1 = ") .. U.t("tir", o)); r.v = { sec = s, y = y1, ny = "y1", y2 = y2, yc = yc, Q = d.Q, L = L, dE = dE, fr = fr, ys = { { y2, "y2", G.MORADO }, { yc, "yc", G.ROJO } } }
  end,
  vistas = { { "Perfil del resalto", function(g, d, v) R.dibujo(g, v.y, v.y2, v.L) end }, V.nM, V.nE, V.nseccion },
}

-- ---------------------------------------------------------------- transición
local function abajo(d) local e = {}; for k, x in pairs(d) do e[k] = x end; if d.s == 1 or d.s == 2 then e.sb = d.b2 end; return e end
X.en5 = {
  nom = "Escalón y contracción", que = "Transición con cambio de fondo o de ancho",
  datos = F.une(S.campos({ s = 1, sb = 3 }), { { "b2", "Fondo b2", "tir", 3, pos = true, si = function(d) return d.s < 3 end, desc = "Ancho después de la transición" },
    { "y", "Tirante y1", "tir", 1.5, pos = true, desc = "Antes de la transición" }, { "dz", "Escalón Δz", "tir", 0.15, desc = "Positivo si el fondo sube" }, { "Kt", "K pérdida", nil, 0, min = 0, max = 2, desc = "hf = K·|V2² - V1²|/2g" } }, sin_n({ Q = 6 })),
  ej0 = "Escalón de 0.15 en un canal de 3", ej = { { "Contracción de 3 a 2.2", { b2 = 2.2, dz = 0 } }, { "Escalón que ahoga el flujo", { dz = 0.6 } }, { "Escalón con flujo supercrítico", { y = 0.4, dz = 0.1 } } },
  modelo = function(g, d) V.seccion(g, S.nueva(d), d.y) end,
  calc = function(d, r)
    local s, e = S.nueva(d), abajo(d)
    local s2 = S.nueva(e); dentro(s, d.y)
    local Q, g = d.Q, U.g()
    local yc1, yc2 = F.yc1(d, s, Q), F.yc1(e, s2, Q)
    local sub = d.y > yc1
    local E1, Em = F.E(d, s, Q, d.y), F.E(e, s2, Q, yc2)
    local function hv(sc, y) local A = sc:geo(y); return d.al * Q * Q / (2 * g * A * A) end
    local function f(y1, y2) return F.E(d, s, Q, y1) - d.dz - F.E(e, s2, Q, y2) - d.Kt * abs(hv(s2, y2) - hv(s, y1)) end
    r:tit("Energía"); r:txt("E1 = E2 + Δz + K·|V2² - V1²|/2g"); r:ec("yc1", "", nil, yc1, "tir"); r:ec("yc2", "", nil, yc2, "tir")
    r:ec("E1", "", nil, E1, "tir"); r:ec("Emin en 2", "E(yc2)", nil, Em, "tir")
    local dzm = f(d.y, yc2) + d.dz
    r:ec("Δz máximo", "E1 - Emin - hf", nil, dzm, "tir")
    local y1, y2 = d.y, nil
    local ahoga = f(d.y, yc2) < 0
    if ahoga then
      y2 = yc2
      y1 = F.rama(s, function(y) return f(y, yc2) end, yc1, true)
      M.exige(y1, "El caudal no puede pasar por la transición dentro de la altura de la sección.")
      r:txt("La energía no alcanza: en 2 hay flujo crítico y el agua se represa aguas arriba."); r:ec("y1 nuevo", "E1' = Emin + Δz + hf", nil, y1, "tir")
    else
      y2 = F.rama(s2, function(y) return f(d.y, y) end, yc2, sub)
      M.exige(y2, "No se encontró el tirante después de la transición.")
      r:ec("y2", "", nil, y2, "tir")
    end
    r:sec("Resultado"); r:dato("y2", y2, "tir", ahoga and "crítico" or sub and "subcrítico" or "supercrítico")
    if ahoga then r:dato("y1 represado", y1, "tir", "antes: " .. U.t("tir", d.y)) end
    r:dato("Δ superficie", d.dz + y2 - y1, "tir", "de 1 a 2"); r:dato("Δz máximo", dzm, "tir", "sin ahogar el flujo"); r:dato("E1", F.E(d, s, Q, y1), "tir"); r:dato("E2", F.E(e, s2, Q, y2), "tir")
    F.resumen(r, d, s, Q, y1, "Sección 1"); F.resumen(r, e, s2, Q, y2, "Sección 2")
    r:cumple(ahoga and "El flujo se ahoga: Δz pasa del máximo" or "El caudal pasa sin represarse", not ahoga)
    r:titular("y2 = " .. U.t("tir", y2)); r.v = { sec = s, sec2 = s2, d2 = e, y = y1, ny = "y1", y2 = y2, yc = yc1, Q = Q, ahoga = ahoga }
  end,
  vistas = { { "Perfil de la transición", function(g, d, v)
    local h = max(v.y, v.y2 + d.dz) * 1.25
    local z = d.dz
    g:mundo(0, 2.4 * h, min(0, z) - 0.15 * h, h, { 2, 2, 6, 6 })
    local a, b, w = 0.9 * h, 1.3 * h, 9 * h
    g:pol({ -w, 0, a, 0, b, z, w, z, w, z + v.y2, b, z + v.y2, a, v.y, -w, v.y }, V.AGUA, { 0, 90, 200 })
    g:pol({ -w, 0, a, 0, b, z, w, z, w, -w, -w, -w }, V.TIERRA, G.NEGRO)
    g:letra(7); g:cota(0.4 * h, 0, 0.4 * h, v.y, "y1 = " .. U.t("tir", v.y, 4), G.ROJO); g:cota(1.7 * h, z, 1.7 * h, z + v.y2, "y2 = " .. U.t("tir", v.y2, 4), G.ROJO)
    if z ~= 0 then g:txt("Δz = " .. U.t("tir", z, 4), b, min(0, z), G.ROJO, "c", 0, 3) end
  end }, { "Energía en 1 y en 2", function(g, d, v)
    local top = 1.4 * max(v.y, v.y2)
    if v.sec.ymax then top = min(top, 0.999 * v.sec.ymax) end
    local lim, L = 1.3 * max(F.E(d, v.sec, v.Q, v.y), F.E(v.d2, v.sec2, v.Q, v.y2) + abs(d.dz)), {}
    for i, q in ipairs({ { d, v.sec, 0 }, { v.d2, v.sec2, d.dz } }) do
      local x, y = {}, {}
      for k = 1, 60 do local z = top * k / 60; local E = F.E(q[1], q[2], v.Q, z) + q[3]; if E < lim then x[#x + 1] = U.val("tir", E); y[#y + 1] = U.val("tir", z) end end
      L[i] = { x = x, y = y, nom = i == 1 and "E sección 1" or "E sección 2 + Δz" }
    end
    g:xy({ s = L, x0 = 0, y0 = 0, x1 = U.val("tir", lim), ex = "E (" .. U.et("tir") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "E", ny = "y",
      marcas = { { U.val("tir", F.E(d, v.sec, v.Q, v.y)), U.val("tir", v.y), "1", G.AZUL }, { U.val("tir", F.E(v.d2, v.sec2, v.Q, v.y2) + d.dz), U.val("tir", v.y2), "2", G.ROJO } } })
  end } },
}
return X
