-- mod/aforo.lua - Vertederos, canaleta Parshall, aforo por velocidad y área, y conducción o sifón.
local M = require("core.mate")
local U = require("ui.unidades")
local G = require("ui.graf")
local V = require("ui.vistas")
local sqrt, max, min, abs, floor, tan, pi = math.sqrt, math.max, math.min, math.abs, math.floor, math.tan, math.pi
local X = {}
local BORDE = { 0, 90, 200 }
local TV = { "Rectangular sin contracción", "Rectangular contraído", "Triangular", "Cipoletti", "Cresta ancha", "Cimacio (Creager)" }
local FO = { "Francis", "Rehbock", "Cd dado" }
local function es(...) local t = {}; for _, k in ipairs({ ... }) do t[k] = true end; return function(d) return t[d.t] end end
local TANG = { { 15, 0.206 }, { 30, 0.392 }, { 45, 0.596 }, { 60, 0.819 }, { 90, 1.4 }, { 120, 2.465 } }
-- caudal del vertedero para la carga h, con velocidad de llegada si hay P y B
local function gasto(d, h)
  local g, t = U.g(), d.t
  local function q(H, Ha)                         -- H con velocidad de llegada; Ha su carga de velocidad
    local p = (H + Ha) ^ 1.5 - Ha ^ 1.5
    if t == 1 then
      if d.fo == 2 then return 2 / 3 * (0.602 + 0.083 * h / d.P) * sqrt(2 * g) * d.L * (h + 0.0012) ^ 1.5 end
      return (d.fo == 1 and 1.84 or 2 / 3 * d.Cd * sqrt(2 * g)) * d.L * p
    elseif t == 2 then return (d.fo == 3 and 2 / 3 * d.Cd * sqrt(2 * g) or 1.84) * max(0, d.L - 0.1 * d.nc * h) * p
    elseif t == 3 then
      if d.ft == 1 then local x, y = {}, {}; for i, a in ipairs(TANG) do x[i], y[i] = a[1], a[2] / tan(a[1] * pi / 360) end; return M.interp(x, y, d.th) * tan(d.th * pi / 360) * h ^ 2.5 end
      return 8 / 15 * d.Cd * sqrt(2 * g) * tan(d.th * pi / 360) * h ^ 2.5
    elseif t == 4 then return 1.859 * d.L * p
    elseif t == 5 then return d.Cb * 1.7049 * sqrt(g / 9.81) * d.L * (H + Ha) ^ 1.5
    end
    return d.C0 * d.L * (H + Ha) ^ 1.5
  end
  local Q, ha = q(h, 0), 0
  if d.va == 2 and t ~= 3 and not (t == 1 and d.fo == 2) then
    for _ = 1, 30 do ha = (Q / (d.B * (h + d.P))) ^ 2 / (2 * g); Q = q(h, ha) end
  end
  return Q, ha
end
local function carga(d, Q)
  local b = 0.1
  while gasto(d, b) < Q do b = b * 2; M.exige(b < 1e3, "No se encontró una carga para ese caudal.") end
  return M.illinois(function(h) return gasto(d, h) - Q end, 1e-9, b)
end
local nofr = function(d) return d.t ~= 3 end
X.af1 = {
  nom = "Vertederos", que = "Seis tipos, carga o caudal y curva Q(h)",
  datos = { { "k", "Calcular", { "Caudal Q", "Carga h" }, 1 }, { "t", "Vertedero", TV, 1 }, { "fo", "Fórmula", FO, 1, si = es(1, 2) }, { "ft", "Fórmula", { "Tabla C(θ)", "Cd dado" }, 1, si = es(3) },
    { "L", "Longitud L", "tir", 1, pos = true, si = nofr }, { "nc", "Contracciones", nil, 2, min = 0, max = 2, si = es(2) }, { "th", "Ángulo θ", "ang", 90, min = 15, max = 120, si = es(3) },
    { "Cd", "Cd", nil, 0.62, pos = true, max = 1.2, si = function(d) return (d.t < 3 and d.fo == 3) or (d.t == 3 and d.ft == 2) end }, { "Cb", "Cd", nil, 0.95, pos = true, max = 1.2, si = es(5), desc = "Q = Cd·1.705·L·H^1.5" }, { "C0", "C", nil, 2.1, pos = true, max = 2.5, si = es(6), desc = "Q = C·L·H^1.5, en unidades SI" },
    { "h", "Carga h", "tir", 0.2, pos = true, si = function(d) return d.k == 1 end }, { "Q", "Caudal Q", "q", 0.25, pos = true, si = function(d) return d.k == 2 end },
    { "P", "Altura P", "tir", 0.6, pos = true, desc = "Del fondo a la cresta" }, { "va", "V de llegada", { "No", "Sí" }, 1, si = nofr }, { "B", "Ancho del canal", "tir", 1.5, pos = true, si = function(d) return d.va == 2 and d.t ~= 3 end } },
  ej0 = "Rectangular de Francis, L = 1, h = 0.2", ej = { { "Triangular de 90°, h = 0.25", { t = 3, h = 0.25 } }, { "Cipoletti, h para Q = 0.25", { k = 2, t = 4 } }, { "Contraído con velocidad de llegada", { t = 2, L = 1.2, h = 0.35, P = 0.8, va = 2, B = 2 } }, { "Cresta ancha", { t = 5, L = 3, h = 0.5 } }, { "Cimacio L = 10, h = 1.5", { t = 6, L = 10, h = 1.5, P = 5 } } },
  modelo = function(g, d, v)
    local h = v and v.h or d.k == 1 and d.h or 0.4 * d.P
    if d.t >= 5 then
      local P = d.P
      g:mundo(-1.3 * P, 2 * P, -0.1 * P, 1.1 * P + 1.6 * h, { 2, 2, 2, 2 })
      local w = 9 * (P + h)
      if d.t == 5 then
        g:pol({ -w, 0, 0, 0, 0, P, 1.2 * P, P, 1.2 * P, P + 0.6 * h, 0, P + 0.7 * h, -0.4 * P, P + h, -w, P + h }, V.AGUA, BORDE); g:rect(0, 0, 1.2 * P, P, V.MURO)
      else
        local p, q = { -0.1 * P, 0 }, { -w, 0, 0, 0, 0, P }
        for i = 0, 8 do local t = i / 8; p[#p + 1] = 1.2 * P * t; p[#p + 1] = P * (1 - t ^ 1.6) end
        for i = 1, 8 do local t = i / 8; q[#q + 1] = 1.2 * P * t; q[#q + 1] = P * (1 - t ^ 1.6) end
        for i = 8, 0, -1 do local t = i / 8; q[#q + 1] = 1.2 * P * t + 0.15 * h; q[#q + 1] = P * (1 - t ^ 1.6) + h * (0.75 - 0.4 * t) end
        q[#q + 1] = -0.4 * P; q[#q + 1] = P + h; q[#q + 1] = -w; q[#q + 1] = P + h
        g:pol(q, V.AGUA, BORDE); g:pol(p, V.MURO)
      end
      g:rect(-w, -w, w, 0, V.TIERRA, G.NEGRO); g:letra(7); g:cota(-0.8 * P, P, -0.8 * P, P + h, "h", G.ROJO); g:cota(-0.3 * P, 0, -0.3 * P, P, "P", G.ROJO)
      return
    end
    local W = d.t == 3 and 2 * 1.6 * h * tan(d.th * pi / 360) or d.L
    local H, B = d.P + 1.6 * h, max(1.6 * W, d.va == 2 and d.B or 0)
    if d.t == 1 then B = W end
    g:mundo(-B / 2, B / 2, 0, H, { 6, 6, 8, 14 })
    local z = d.t == 4 and 0.25 or d.t == 3 and tan(d.th * pi / 360) or 0
    local w0, a = d.t == 3 and 0 or W / 2, 1.6 * h
    g:rect(-B / 2, 0, B / 2, H, { 200, 204, 214 })
    g:pol({ -w0, d.P, w0, d.P, w0 + z * a, H, -w0 - z * a, H }, { 255, 255, 255 })
    g:pol({ -w0, d.P, w0, d.P, w0 + z * h, d.P + h, -w0 - z * h, d.P + h }, V.AGUA, BORDE)
    g:letra(7); g:cota(0, d.P, 0, d.P + h, "h = " .. U.t("tir", h, 3), G.ROJO); g:txt(d.t == 3 and "θ = " .. U.num(d.th) .. "°" or "L = " .. U.t("tir", d.L, 3), 0, d.P, G.ROJO, "c", 0, 3)
  end,
  calc = function(d, r)
    if d.k == 2 then d.h = carga(d, d.Q) end
    local h, g = d.h, U.g()
    local Q, ha = gasto(d, h)
    local fo = d.t == 1 and (d.fo == 1 and "1.84·L·[(h+ha)^1.5 - ha^1.5]" or d.fo == 2 and "2/3·(0.602 + 0.083·h/P)·√(2g)·L·(h + 0.0012)^1.5" or "2/3·Cd·√(2g)·L·h^1.5") or d.t == 2 and (d.fo == 3 and "2/3·Cd·√(2g)" or "1.84") .. "·(L - 0.1·n·h)·h^1.5" or d.t == 3 and (d.ft == 1 and "C(θ)·h^2.5" or "8/15·Cd·√(2g)·tan(θ/2)·h^2.5") or d.t == 4 and "1.859·L·h^1.5" or d.t == 5 and "Cd·1.705·L·H^1.5" or "C·L·H^1.5"
    r:tit(TV[d.t]); r:ec("Q", fo); r:txt("Fórmula en metros y m³/s.")
    if d.t == 2 and d.fo == 2 then r:txt("Rehbock no aplica con contracciones: se usó Francis.") end
    if d.t == 3 and d.ft == 1 then r:ec("C(" .. U.num(d.th) .. "°)", "tabla", nil, Q / h ^ 2.5) end
    if d.va == 2 and d.t ~= 3 then r:ec("ha", "V²/(2g), V = Q/(B·(h + P))", nil, ha, "tir") end
    r:ec("h", d.k == 2 and "despejada" or "", nil, h, "tir"); r:ec("Q", "", nil, Q, "q")
    r:sec("Resultado"); r:dato("Caudal Q", Q, "q"); r:dato("Carga h", h, "tir"); if ha > 0 then r:dato("Carga de velocidad ha", ha, "tir") end
    if d.t ~= 3 then r:dato("Caudal por metro", Q / d.L, "qu") end
    r:cumple("h ≥ 3 cm: la lámina se despega de la cresta", h >= 0.03)
    if d.t <= 2 or d.t == 4 then r:cumple("h ≤ L/3", h <= d.L / 3) end
    if d.t == 2 then r:cumple("L > 0.1·n·h", d.L > 0.1 * d.nc * h) end
    if d.t < 5 then r:cumple("P ≥ 2h", d.P >= 2 * h) end
    local T = {}
    for i = 1, 10 do local z = 2 * h * i / 10; T[i] = { U.n("tir", z, 4), U.n("q", gasto(d, z), 4) } end
    r:sec("Curva de gasto"); r:tabla({ "h (" .. U.et("tir") .. ")", "Q (" .. U.et("q") .. ")" }, T)
    r:titular(d.k == 1 and "Q = " .. U.t("q", Q) or "h = " .. U.t("tir", h)); r.v = { h = h, Q = Q, ha = ha }
  end,
  vistas = { { "Curva Q(h)", function(g, d, v) local x, y = {}, {}; for i = 0, 40 do local h = 2 * v.h * i / 40; x[i + 1], y[i + 1] = U.val("tir", h), i == 0 and 0 or U.val("q", (gasto(d, h))) end
    g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("tir", v.h), U.val("q", v.Q), U.t("q", v.Q, 4), G.ROJO } }, ex = "h (" .. U.et("tir") .. ")", ey = "Q (" .. U.et("q") .. ")", nx = "h", ny = "Q" }) end }, { "Esquema", function(g, d, v) X.af1.modelo(g, d, v) end } },
}

-- Parshall (USBR, Water Measurement Manual, 8-10): Q = C·ha^n en ft y ft³/s. {nombre, W ft, C, n, sumergencia límite}
local PA = { { "1 in", 1 / 12, 0.338, 1.55, 0.5 }, { "2 in", 1 / 6, 0.676, 1.55, 0.5 }, { "3 in", 0.25, 0.992, 1.547, 0.5 }, { "6 in", 0.5, 2.06, 1.58, 0.6 }, { "9 in", 0.75, 3.07, 1.53, 0.6 } }
local HM = { 0.7, 0.8, 1.1, 1.5, 2 }                -- ha máxima usual, ft
for i, w in ipairs({ 1, 1.5, 2, 3, 4, 5, 6, 7, 8 }) do PA[#PA + 1] = { U.num(w) .. " ft", w, 4 * w, 1.522 * w ^ 0.026, 0.7 }; HM[#HM + 1] = 2.5 end
for _, q in ipairs({ { 10, 39.38, 3.5 }, { 12, 46.75, 4.5 }, { 15, 57.81, 5.5 }, { 20, 76.25, 6 }, { 25, 94.69, 6 }, { 30, 113.13, 6 }, { 40, 150, 6 }, { 50, 186.88, 6 } }) do PA[#PA + 1] = { q[1] .. " ft", q[1], q[2], 1.6, 0.8 }; HM[#HM + 1] = q[3] end
local PN = {}
for i, p in ipairs(PA) do PN[i] = p[1] .. " (" .. (p[2] * 0.3048 < 1 and U.num(floor(p[2] * 304.8 + 0.5)) .. " mm" or U.num(p[2] * 0.3048, 4) .. " m") .. ")" end
local FT = 0.3048
local function qp(p, ha) return p[3] * (ha / FT) ^ p[4] * FT ^ 3 end
local function hp(p, Q) return (Q / FT ^ 3 / p[3]) ^ (1 / p[4]) * FT end
X.af2 = {
  nom = "Canaleta Parshall", que = "22 tamaños: Q, ha, sumergencia y selección",
  datos = { { "k", "Calcular", { "Caudal Q", "Carga ha", "Tamaño" }, 1 }, { "w", "Garganta W", PN, 6, si = function(d) return d.k < 3 end }, { "h", "Carga ha", "tir", 0.3, pos = true, si = function(d) return d.k == 1 end }, { "Q", "Caudal Q", "q", 0.5, pos = true, si = function(d) return d.k > 1 end },
    { "hb", "Carga hb", "tir", 0.15, min = 0, si = function(d) return d.k == 1 end, desc = "En la garganta; 0 si no se midió" }, { "hx", "ha disponible", "tir", 0.6, pos = true, si = function(d) return d.k == 3 end, desc = "Carga máxima que permite el canal" } },
  ej0 = "W = 1 ft, ha = 0.30", ej = { { "ha para Q = 0.5 en 2 ft", { k = 2, w = 8 } }, { "Elegir tamaño para Q = 1.2", { k = 3, Q = 1.2 } } },
  modelo = function(g, d, v)
    g:mundo(0, 10, -3.4, 3.4, { 4, 4, 4, 4 })
    g:pol({ 0.4, 2.6, 4, 1, 5.4, 1, 9.6, 2, 9.6, -2, 5.4, -1, 4, -1, 0.4, -2.6 }, V.AGUA); g:linea({ 0.4, 2.6, 4, 1, 5.4, 1, 9.6, 2 }, G.NEGRO, true); g:linea({ 0.4, -2.6, 4, -1, 5.4, -1, 9.6, -2 }, G.NEGRO, true)
    g:letra(7); g:txt("W = " .. PA[v and v.i or d.w][1], 4.7, 0, G.NEGRO, "c"); g:punto(1.7, 1.6, G.ROJO); g:txt("ha", 1.7, 1.6, G.ROJO, "c", 0, 4); g:punto(5.1, -0.8, G.MORADO); g:txt("hb", 5.1, -1, G.MORADO, "c", 0, 3); g:flecha(0.8, 0, 2.6, 0, BORDE, 5)
  end,
  calc = function(d, r)
    local i, ha, Q = d.w, d.h, d.Q
    if d.k == 3 then
      i = nil
      for j = 1, #PA do local h = hp(PA[j], Q); if h <= d.hx and h <= HM[j] * FT * 1.02 then i = j; break end end
      M.exige(i, "Ningún tamaño de la tabla pasa ese caudal con la carga disponible.")
    end
    local p = PA[i]
    if d.k == 1 then Q = qp(p, ha) else ha = hp(p, Q) end
    r:tit("Canaleta Parshall de " .. PN[i]); r:txt("Q = C·ha^n, con ha en ft y Q en ft³/s."); r:ec("C", "", nil, p[3]); r:ec("n", "", nil, p[4]); r:ec("ha", "", nil, ha, "tir"); r:ec("Q", "", nil, Q, "q")
    r:sec("Resultado"); r:dato("Garganta W", PN[i]); r:dato("Caudal Q", Q, "q"); r:dato("Carga ha", ha, "tir")
    r:dato("Ecuación en m y m³/s", "Q = " .. U.num(p[3] * FT ^ (3 - p[4]), 4) .. "·ha^" .. U.num(p[4], 4)); r:dato("hb máxima libre", p[5] * ha, "tir", "sumergencia " .. 100 * p[5] .. "%")
    if d.k == 1 and d.hb > 0 then
      local s = d.hb / ha
      M.exige(s < 1, "hb debe ser menor que ha.")
      r:ec("Sumergencia", "hb/ha", nil, 100 * s, "pct"); r:dato("Sumergencia hb/ha", 100 * s, "pct"); r:cumple("Descarga libre: hb/ha ≤ " .. 100 * p[5] .. "%", s <= p[5])
      if s > p[5] then r:nota("Está sumergida: el caudal real es menor que el calculado. Corríjalo con las curvas del USBR.") end
    end
    r:cumple("ha entre " .. U.t("tir", (i <= 2 and 0.05 or 0.1) * FT, 3) .. " y " .. U.t("tir", HM[i] * FT, 3) .. " (rango usual)", ha >= (i <= 2 and 0.05 or 0.1) * FT and ha <= HM[i] * FT * 1.03)
    if d.k == 3 then
      local T = {}
      for j = max(1, i - 3), min(#PA, i + 4) do T[#T + 1] = { PN[j], U.n("tir", hp(PA[j], Q), 4), U.n("q", qp(PA[j], HM[j] * FT), 4) } end
      r:sec("Comparación"); r:tabla({ "W", "ha", "Q máximo" }, T)
    end
    r:titular(d.k == 1 and "Q = " .. U.t("q", Q) or d.k == 2 and "ha = " .. U.t("tir", ha) or "W = " .. p[1]); r.v = { i = i, h = ha, Q = Q }
  end,
  vistas = { { "Curva Q(ha)", function(g, d, v) local x, y, p = {}, {}, PA[v.i]; local t = max(HM[v.i] * FT, 1.1 * v.h); for i = 0, 40 do local h = t * i / 40; x[i + 1], y[i + 1] = U.val("tir", h), U.val("q", qp(p, h)) end
    g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("tir", v.h), U.val("q", v.Q), U.t("q", v.Q, 4), G.ROJO } }, ex = "ha (" .. U.et("tir") .. ")", ey = "Q (" .. U.et("q") .. ")", nx = "ha", ny = "Q" }) end }, { "Planta", function(g, d, v) X.af2.modelo(g, d, v) end } },
}

local MV = { "1 punto (0.6h)", "2 puntos (0.2, 0.8)", "3 puntos" }
X.af3 = {
  nom = "Aforo velocidad-área", que = "Molinete por franjas: sección media o promedio",
  datos = { { "m", "Método", { "Sección media (franjas)", "Promedio entre verticales" }, 1 }, { "S", "Pendiente S0", nil, 0, min = 0, desc = "Opcional: para estimar n" },
    { "t", "Verticales", nil, tabla = { { "x", "x", "long", 0 }, { "h", "Prof. h", "tir", 1, min = 0 }, { "p", "Puntos", MV, 1, an = 70 }, { "a", "V 0.6h", "vel", 0.5, min = 0, usa = function(f) return f.p ~= 2 end }, { "b", "V 0.2h", "vel", 0, min = 0, usa = function(f) return f.p > 1 end }, { "c", "V 0.8h", "vel", 0, min = 0, usa = function(f) return f.p > 1 end } },
      filas = { { 0, 0, 1, 0 }, { 1, 0.4, 1, 0.35 }, { 2, 0.8, 2, 0, 0.62, 0.4 }, { 3, 1.1, 2, 0, 0.75, 0.52 }, { 4, 1.2, 2, 0, 0.8, 0.55 }, { 5, 0.9, 2, 0, 0.66, 0.44 }, { 6, 0.5, 1, 0.38 }, { 7, 0, 1, 0 } }, min = 3, max = 40, desc = "Con las dos orillas incluidas" } },
  ej0 = "Río de 7 m, 8 verticales",
  modelo = function(g, d)
    local t = d.t
    local x0, x1, h = t[1].x, t[#t].x, 0
    for _, f in ipairs(t) do h = max(h, f.h) end
    local e = max(1, floor((x1 - x0) / max(h, 1e-6) / 3))
    g:mundo(x0, x1, -h * 1.15 * e, 0.1 * h * e, { 8, 8, 12, 12 })
    local p, w = {}, x1 - x0
    for _, f in ipairs(t) do p[#p + 1] = f.x; p[#p + 1] = -f.h * e end
    local s = { x0 - 9 * w, 0, x0, 0 }; for i = 1, #p do s[#s + 1] = p[i] end; s[#s + 1] = x1; s[#s + 1] = 0; s[#s + 1] = x1 + 9 * w; s[#s + 1] = 0; s[#s + 1] = x1 + 9 * w; s[#s + 1] = -9 * w; s[#s + 1] = x0 - 9 * w; s[#s + 1] = -9 * w
    g:pol(s, V.TIERRA)
    local q = { x0, 0 }; for i = 1, #p do q[#q + 1] = p[i] end; q[#q + 1] = x1; q[#q + 1] = 0
    g:pol(q, V.AGUA, BORDE)
    for i, f in ipairs(t) do if f.h > 0 then g:linea({ f.x, 0, f.x, -f.h * e }, G.GRIS); local function pt(k) g:punto(f.x, -k * f.h * e, G.ROJO, 1) end; if f.p ~= 2 then pt(0.6) end; if f.p > 1 then pt(0.2); pt(0.8) end end end
    if e > 1 then g:letra(7); g:txtp("Escala vertical x" .. e, g.x + 4, g.y + g.h - 12, G.GRIS) end
  end,
  calc = function(d, r)
    local t, v = d.t, {}
    for i, f in ipairs(t) do
      if i > 1 then M.exige(f.x > t[i - 1].x, "Las distancias deben crecer: revise la fila " .. i .. ".") end
      v[i] = f.p == 1 and f.a or f.p == 2 and (f.b + f.c) / 2 or (f.b + 2 * f.a + f.c) / 4
    end
    r:tit("Velocidad media por vertical"); r:txt("1 punto: V0.6;  2 puntos: (V0.2 + V0.8)/2;  3 puntos: (V0.2 + 2·V0.6 + V0.8)/4")
    local A, Q, P, T, n, qs = 0, 0, 0, {}, #t, {}
    for i = 2, n do P = P + sqrt((t[i].x - t[i - 1].x) ^ 2 + (t[i].h - t[i - 1].h) ^ 2) end
    P = P + t[1].h + t[n].h
    if d.m == 1 then
      r:txt("Franja i: b = (x(i+1) - x(i-1))/2, a = b·h, q = V·a")
      for i = 1, n do
        local b = ((t[min(n, i + 1)].x) - (t[max(1, i - 1)].x)) / 2
        local a = b * t[i].h; A, Q = A + a, Q + a * v[i]; qs[i] = a * v[i]
        T[i] = { i, U.n("long", b, 4), U.n("tir", t[i].h, 4), U.n("vel", v[i], 4), U.n("area", a, 4), U.n("q", a * v[i], 4) }
      end
    else
      r:txt("Franja entre verticales: a = (h1 + h2)/2·Δx, V = (V1 + V2)/2")
      for i = 2, n do
        local b, h, w = t[i].x - t[i - 1].x, (t[i].h + t[i - 1].h) / 2, (v[i] + v[i - 1]) / 2
        local a = b * h; A, Q = A + a, Q + a * w; qs[i - 1] = a * w
        T[i - 1] = { i - 1, U.n("long", b, 4), U.n("tir", h, 4), U.n("vel", w, 4), U.n("area", a, 4), U.n("q", a * w, 4) }
      end
    end
    M.exige(A > 0, "El área es cero: escriba las profundidades.")
    local B, mx = t[n].x - t[1].x, 0
    for _, q in ipairs(qs) do mx = max(mx, q) end
    r:ec("Q", "Σ q", nil, Q, "q"); r:ec("V media", "Q/A", nil, Q / A, "vel")
    r:sec("Resultado"); r:dato("Caudal Q", Q, "q"); r:dato("Área", A, "area"); r:dato("Velocidad media", Q / A, "vel"); r:dato("Perímetro mojado", P, "tir"); r:dato("Radio hidráulico", A / P, "tir"); r:dato("Froude", Q / A / sqrt(U.g() * A / B))
    if d.S > 0 and Q > 0 then local nm = A * (A / P) ^ (2 / 3) * sqrt(d.S) / Q; r:dato("n de Manning", nm, nil, "con S0"); r:ec("n", "A·R^(2/3)·√S0/Q", nil, nm) end
    r:sec("Franjas"); r:tabla({ "N.º", "b", "h", "V", "a", "q" }, T)
    if Q > 0 then r:cumple("Ninguna franja pasa del 20 % del caudal; la mayor lleva " .. U.num(100 * mx / Q, 3) .. "%", mx <= 0.2 * Q) end
    r:titular("Q = " .. U.t("q", Q)); r.v = { Q = Q, A = A, vm = v }
  end,
  vistas = { { "Sección y puntos", function(g, d, v) X.af3.modelo(g, d) end }, { "Velocidad por vertical", function(g, d, v) local x, y = {}, {}; for i, f in ipairs(d.t) do x[i], y[i] = U.val("long", f.x), U.val("vel", v.vm[i]) end
    g:xy({ s = { { x = x, y = y, pts = true } }, y0 = 0, ex = "x (" .. U.et("long") .. ")", ey = "V (" .. U.et("vel") .. ")", nx = "x", ny = "V" }) end } },
}

local function colebrook(Re, k)                    -- f de Darcy; k = rugosidad relativa
  if Re < 2300 then return 64 / Re end
  local x = -2 * M.log10(k / 3.7 + 5.74 / Re ^ 0.9)
  for _ = 1, 20 do local z = -2 * M.log10(k / 3.7 + 2.51 * x / Re); if abs(z - x) < 1e-13 then x = z; break end; x = z end
  return 1 / (x * x)
end
local ER = { { "PVC, vidrio", 0.0000015 }, { "Acero comercial", 0.000045 }, { "Hierro fundido", 0.00026 }, { "Hierro galvanizado", 0.00015 }, { "Concreto liso", 0.0003 }, { "Concreto rugoso", 0.003 } }
X.af4 = {
  nom = "Conducción y sifón", que = "Darcy con pérdidas locales y presión en la cima",
  datos = { { "k", "Calcular", { "Caudal Q", "Desnivel ΔH", "Diámetro D" }, 1 }, { "dH", "Desnivel ΔH", "long", 2, pos = true, si = function(d) return d.k ~= 2 end, desc = "Entre las dos superficies" }, { "Q", "Caudal Q", "q", 0.5, pos = true, si = function(d) return d.k ~= 1 end }, { "D", "Diámetro D", "tir", 0.5, pos = true, si = function(d) return d.k ~= 3 end },
    { "L", "Longitud L", "long", 100, pos = true }, { "e", "Rugosidad ε", "rug", 0.0003, min = 0, valores = ER, desc = "V: tabla de valores" }, { "K", "ΣK locales", nil, 2.5, min = 0, desc = "Entrada 0.5, codos, salida 1" }, { "nu", "Visc. ν", "visc", 1.004e-6, pos = true, desc = "Agua a 20 °C" },
    { "si", "Es un sifón", { "No", "Sí" }, 1 }, { "zc", "Cima sobre el agua", "long", 2, si = function(d) return d.si == 2 end, desc = "Altura de la cima sobre el nivel de arriba" }, { "Lc", "Largo a la cima", "long", 30, min = 0, si = function(d) return d.si == 2 end }, { "Kc", "ΣK hasta la cima", nil, 1, min = 0, si = function(d) return d.si == 2 end }, { "pa", "Presión atmosférica", "pres", 101.3, pos = true, si = function(d) return d.si == 2 end } },
  ej0 = "D = 0.5, L = 100, ΔH = 2", ej = { { "Diámetro para Q = 0.5", { k = 3 } }, { "Sifón con cima a 3 m", { si = 2, zc = 3 } } },
  modelo = function(g, d)
    g:mundo(0, 10, 0, 6.4, { 2, 2, 2, 2 })
    g:rect(0.3, 0.5, 2, 5, V.AGUA, BORDE); g:rect(8, 0.5, 9.7, 3.4, V.AGUA, BORDE); g:linea({ 0.3, 5.6, 0.3, 0.5, 2, 0.5, 2, 5.4 }, G.NEGRO, true); g:linea({ 8, 5.4, 8, 0.5, 9.7, 0.5, 9.7, 5.6 }, G.NEGRO, true)
    if d.si == 2 then g:linea({ 1.5, 1.5, 1.5, 5.4, 2.4, 6.1, 4.5, 6.1, 8.5, 5, 8.5, 1.5 }, V.MURO, true); g:letra(7); g:txt("cima", 3.5, 6.1, G.ROJO, "c", 0, 2) else g:rect(2, 0.9, 8, 1.4, { 190, 196, 208 }, G.NEGRO) end
    g:raya(2, 5, 8, 3.4, G.MORADO); g:letra(7); g:raya(2, 5, 9.7, 5, G.GRIS); g:cota(8.8, 3.4, 8.8, 5, "ΔH", G.ROJO); if d.si ~= 2 then g:txt("D, L", 5, 1.4, G.NEGRO, "c", 0, -11) end
  end,
  calc = function(d, r)
    local g, nu = U.g(), d.nu
    local function hf(Q, D) local v = 4 * Q / (pi * D * D); local f = colebrook(v * D / nu, d.e / D); return (f * d.L / D + d.K) * v * v / (2 * g), f, v end
    local Q, D, H = d.Q, d.D, d.dH
    if d.k == 1 then local b = 1e-6; while hf(b, D) < H do b = b * 2 end; Q = M.raiz(function(q) return hf(q, D) - H end, 0.5 * b, b, 60)
    elseif d.k == 3 then local b = 1e-3; while hf(Q, b) > H do b = b * 1.5 end; D = M.raiz(function(x) return H - hf(Q, x) end, b / 1.5, b, 60)
    else H = hf(Q, D) end
    local _, f, v = hf(Q, D)
    local Re = v * D / nu
    local hv = v * v / (2 * g)
    r:tit("Energía entre las dos superficies"); r:txt("ΔH = (f·L/D + ΣK)·V²/(2g)"); r:txt(Re < 2300 and "Flujo laminar: f = 64/Re" or "Colebrook: 1/√f = -2·log(ε/(3.7D) + 2.51/(Re·√f))")
    r:ec("D", "", nil, D, "tir"); r:ec("V", "4Q/(πD²)", nil, v, "vel"); r:ec("Re", "V·D/ν", nil, Re); r:ec("f", "", nil, f); r:ec("ΔH", "(" .. U.num(f, 4) .. "·" .. U.num(d.L / D, 4) .. " + " .. U.num(d.K) .. ")·V²/2g", nil, H, "long"); r:ec("Q", "", nil, Q, "q")
    r:sec("Resultado"); r:dato("Caudal Q", Q, "q"); r:dato("Desnivel ΔH", H, "long"); r:dato("Diámetro D", D, "tir"); r:dato("Velocidad", v, "vel"); r:dato("Reynolds", Re, nil, Re < 2300 and "laminar" or Re < 4000 and "transición" or "turbulento"); r:dato("f de Darcy", f); r:dato("Pérdida por fricción", f * d.L / D * hv, "long"); r:dato("Pérdidas locales", d.K * hv, "long")
    r.v = { Q = Q, D = D, H = H, f = f, V = v }
    if d.si == 2 then
      local p = -d.zc - (1 + f * d.Lc / D + d.Kc) * hv
      local pk = p * U.gw()
      r:tit("Presión en la cima"); r:ec("p/γ", "-zc - (1 + f·Lc/D + ΣKc)·V²/2g", nil, p, "long"); r:ec("p", "γ·(p/γ)", nil, pk, "pres")
      r:sec("Cima del sifón"); r:dato("Presión relativa", pk, "pres"); r:dato("Carga p/γ", p, "long"); r:dato("Presión absoluta", d.pa + pk, "pres"); r.v.p = pk
      r:cumple("Presión absoluta sobre la de vapor (2.34 kPa a 20 °C)", d.pa + pk > 2.34); r:cumple("Carga en la cima no menor que -7.5 m de agua (recomendado)", p >= -7.5)
    end
    r:titular(d.k == 1 and "Q = " .. U.t("q", Q) or d.k == 2 and "ΔH = " .. U.t("long", H) or "D = " .. U.t("tir", D))
  end,
  vistas = { { "Curva ΔH(Q)", function(g, d, v) local x, y, gr = {}, {}, U.g(); for i = 0, 30 do local q = 1.6 * v.Q * i / 30; x[i + 1] = U.val("q", q); if i == 0 then y[1] = 0 else local w = 4 * q / (pi * v.D ^ 2); y[i + 1] = U.val("long", (colebrook(w * v.D / d.nu, d.e / v.D) * d.L / v.D + d.K) * w * w / (2 * gr)) end end
    g:xy({ s = { { x = x, y = y } }, x0 = 0, y0 = 0, marcas = { { U.val("q", v.Q), U.val("long", v.H), "operación", G.ROJO } }, ex = "Q (" .. U.et("q") .. ")", ey = "ΔH (" .. U.et("long") .. ")", nx = "Q", ny = "ΔH" }) end }, { "Esquema", function(g, d) X.af4.modelo(g, d) end } },
}
return X
