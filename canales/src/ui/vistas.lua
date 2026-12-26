-- ui/vistas.lua - Dibujos y gráficos que comparten los módulos de sección: sección con agua, E(y), M(y), Q(y), perfil.
local U = require("ui.unidades")
local G = require("ui.graf")
local T = require("ui.tema")
local S = require("core.secc")
local F = require("core.flujo")
local V = {}
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
V.AGUA, V.TIERRA, V.MURO = { 140, 205, 250, osc = { 20, 84, 140 } }, { 226, 208, 176, osc = { 74, 62, 44 } }, { 60, 66, 84, osc = { 190, 196, 210 } }
local AZ = { 0, 90, 200 }
-- sección s con el tirante y; ys = otros tirantes {{valor, nombre, color}}
function V.seccion(g, s, y, ys)
  local d = s.d
  local H = s.ymax or 1.3 * max(y or 1, 1e-3)
  if s.ymax and not s.cerrada and s.t ~= 15 then H = s.ymax end
  for _, q in ipairs(ys or {}) do if not s.ymax then H = max(H, 1.1 * q[1]) end end
  local p = s:puntos(H)
  local x0, x1, zt = 1 / 0, -1 / 0, 0
  for i = 1, #p, 2 do x0, x1, zt = min(x0, p[i]), max(x1, p[i]), max(zt, p[i + 1]) end
  local ex = 1                                     -- exageración vertical en secciones muy anchas
  local rel = (x1 - x0) / zt * (g.h / g.w)
  if rel > (s.t == 15 and 2.2 or 6) then ex = min(10, max(2, floor(rel * 0.7))) end
  local b = (x1 - x0) * 0.08
  local chico = g.chico
  g:mundo(x0 - b, x1 + b, -0.08 * zt * ex, zt * ex, { chico and 4 or 14, chico and 4 or 14, chico and 14 or 18, chico and 18 or 20 })
  local e = {}
  for i = 1, #p, 2 do e[i], e[i + 1] = p[i], p[i + 1] * ex end
  if not s.cerrada then
    local f = { x0 - 9 * (x1 - x0), e[2] }
    for i = 1, #e do f[#f + 1] = e[i] end
    f[#f + 1] = x1 + 9 * (x1 - x0); f[#f + 1] = e[#e]; f[#f + 1] = x1 + 9 * (x1 - x0); f[#f + 1] = -9 * zt * ex; f[#f + 1] = x0 - 9 * (x1 - x0); f[#f + 1] = -9 * zt * ex
    g:pol(f, V.TIERRA)
  end
  if y and y > 0 then
    local m = S.mojado(e, min(y, s.ymax or y) * ex)
    if #m >= 6 then g:pol(m, V.AGUA) end
  end
  if s.cerrada then e[#e + 1] = e[1]; e[#e + 1] = e[2] end
  g:linea(e, V.MURO, true)
  g:letra(7)
  if y and y > 0 then
    local xm = x0 + (x1 - x0) / 2
    local m = S.mojado(e, min(y, s.ymax or y) * ex)
    local a, c = 1 / 0, -1 / 0
    for i = 1, #m, 2 do if m[i + 1] >= min(y, s.ymax or y) * ex * 0.9999 then a, c = min(a, m[i]), max(c, m[i]) end end
    if c > a then xm = (a + c) / 2; g:linea({ a, y * ex, c, y * ex }, AZ) end
    local X, Y = g:px(xm), g:py(y * ex)
    g:col(AZ); g.gc:fillPolygon({ X - 4, Y - 6, X + 4, Y - 6, X, Y - 1 })
    if g:py(0) - Y > 14 then
      local plano = s.t < 3 or s.t == 8 or s.t > 11   -- con fondo plano la cota va a un lado del centro
      local xf = xm + (plano and c > a and (c - a) * 0.12 or 0)
      if s.t ~= 15 then g:cota(xf, 0, xf, y * ex, g.sin_y and "y = ?" or "y = " .. U.t("tir", y, 4), AZ) else g:txt("y = " .. U.t("tir", y, 4), xm, y * ex, AZ, "c", 0, 3) end
    end
  end
  for _, q in ipairs(ys or {}) do
    if q[1] and q[1] < 1e4 then g:raya(x0, q[1] * ex, x1, q[1] * ex, q[3] or G.ROJO); g:txt(q[2], x1, q[1] * ex, q[3] or G.ROJO, "d", 0, -10) end
  end
  if ex > 1 then g:txtp("Escala vertical x" .. ex, g.x + 4, g.y + 2, G.GRIS) end
  -- cotas de la sección
  local t = s.t
  local function pie(txt) g:txtp(txt, g.x + g.w / 2, g.y + g.h - 13, G.ROJO, "c") end
  local function n(v) return U.n("tir", v, 4) end
  if t == 1 or t == 2 or t == 12 or t == 13 or t == 14 then pie("b = " .. U.t("tir", d.sb, 4))
  elseif t == 4 then pie("T0 = " .. n(d.sT) .. ", y0 = " .. n(d.sY)) elseif t == 9 then pie(n(d.eB) .. " x " .. U.t("tir", d.eH, 4))
  elseif t >= 5 and t <= 11 then pie("D = " .. U.t("tir", d.sD, 4)) end
  if (t == 2 or t == 3) and not chico then
    g:txt("1 : " .. U.num(d.z1, 3), p[1], H * 0.45 * ex, G.ROJO, "i", 2); g:txt("1 : " .. U.num(d.z2, 3), p[#p - 1], H * 0.45 * ex, G.ROJO, "d", -2)
  end
end
function V.modelo(g, d, v)                         -- dibujo de la pestaña Datos
  local s = S.nueva(d)
  local y = v and v.y or d.y
  g.sin_y = not v and d.k == 1 and s.d.Q ~= nil and d.E == nil and d.m == nil
  if not y or (s.ymax and y > s.ymax) then y = s.ymax and 0.6 * s.ymax or 0.6 * (d.sb or d.sT or 1) end
  V.seccion(g, s, y)
end
-- rango de tirantes para graficar
local function rango(v)
  local t = v.top or (v.sec.ymax and v.sec.ymax) or 1.6 * max(v.y or 0, v.yc or 0, v.yn or 0, v.y2 or 0)
  if v.sec.ymax then t = min(t, v.sec.ymax * 0.999) end
  return t
end
local function curva(f, a, b, n, lim)
  local X, Y = {}, {}
  for i = 0, n do local y = a + (b - a) * i / n; local x = f(y); if x == x and x < lim then X[#X + 1] = x; Y[#Y + 1] = y end end
  return X, Y
end
local function marcas(v, f, cant)
  local L = {}
  local function m(y, nom, c) if y and y > 0 then L[#L + 1] = { U.val(cant, f(y)), U.val("tir", y), nom, c } end end
  m(v.y, v.ny or "y", G.AZUL); m(v.y2, v.ny2 or "y2", G.MORADO)
  if v.ycs then for i, y in ipairs(v.ycs) do m(y, #v.ycs > 1 and "yc" .. i or "yc", G.ROJO) end else m(v.yc, "yc", G.ROJO) end
  m(v.yn, "yn", G.VERDE)
  return L
end
function V.energia(g, d, v)
  local s, Q = v.sec, v.Q
  local top = rango(v)
  local yc = v.yc or v.y
  local lim = max(1.15 * top, 1.5 * F.E(d, s, Q, yc), v.y and 1.05 * F.E(d, s, Q, v.y) or 0, v.y2 and 1.05 * F.E(d, s, Q, v.y2) or 0)
  local L = {}
  for i, k in ipairs({ 1, 0.5, 1.5 }) do
    local x, y = curva(function(z) return F.E(d, s, Q * k, z) end, 0.02 * top, top, 60, lim)
    L[i] = { x = U.serie("tir", x), y = U.serie("tir", y), c = i == 1 and G.AZUL or G.GRIS, raya = i > 1, nom = i == 1 and "Q" or i == 2 and "0.5Q" or "1.5Q" }
  end
  L[4] = { x = { 0, U.val("tir", top) }, y = { 0, U.val("tir", top) }, c = { 190, 190, 200 }, nom = "E = y" }
  g:xy({ s = L, x0 = 0, y0 = 0, x1 = U.val("tir", lim), marcas = marcas(v, function(y) return F.E(d, s, Q, y) end, "tir"), ex = "E (" .. U.et("tir") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "E", ny = "y" })
end
function V.momentum(g, d, v)
  local s, Q = v.sec, v.Q
  local top = rango(v)
  local lim = max(1.02 * F.M(d, s, Q, top), 1.6 * F.M(d, s, Q, v.yc or v.y), v.y and 1.1 * F.M(d, s, Q, v.y) or 0)
  local x, y = curva(function(z) return F.M(d, s, Q, z) end, 0.02 * top, top, 70, lim)
  g:xy({ s = { { x = U.serie("prim", x), y = U.serie("tir", y) } }, x0 = 0, y0 = 0, marcas = marcas(v, function(z) return F.M(d, s, Q, z) end, "prim"),
    ex = "M (" .. U.et("prim") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "M", ny = "y" })
end
function V.gasto(g, d, v)                          -- Q(y) para la pendiente del fondo
  local s, S0 = v.sec, v.S or d.S
  if not (S0 and S0 > 0) then g:txtp("Sin curva Q(y): requiere S0 > 0", g.x + 20, g.y + 50); return end
  local top = v.sec.ymax and v.sec.ymax or rango(v)
  local function q(y) return F.K(d, s, y) * math.sqrt(S0) end
  local x, y = curva(q, 0, top, 70, 1 / 0)
  local m = {}
  for i, z in ipairs(v.yns or { v.yn or v.y }) do m[i] = { U.val("q", q(z)), U.val("tir", z), "yn" .. (i > 1 and i or ""), G.VERDE } end
  g:xy({ s = { { x = U.serie("q", x), y = U.serie("tir", y) } }, x0 = 0, y0 = 0, marcas = m, ex = "Q (" .. U.et("q") .. ")", ey = "y (" .. U.et("tir") .. ")", nx = "Q", ny = "y" })
end
V.nseccion = { "Sección", function(g, d, v) V.seccion(g, v.sec, v.y, v.ys) end }
V.nE = { "Energía específica E(y)", V.energia }
V.nM = { "Fuerza específica M(y)", V.momentum }
V.nQ = { "Curva de gasto Q(y)", V.gasto }
-- perfil longitudinal. P = { {x, y, z} }; o = { yn =, yc =, S0 = , marcas }
function V.perfil(g, P, o)
  o = o or {}
  local x, w, f, n, c = {}, {}, {}, {}, {}
  for i, p in ipairs(P) do
    x[i] = U.val("long", p[1]); f[i] = U.val("tir", p[3]); w[i] = U.val("tir", p[3] + p[2])
    if o.yn then n[i] = U.val("tir", p[3] + o.yn) end; if o.yc then c[i] = U.val("tir", p[3] + o.yc) end
  end
  local L = { { x = x, y = w, c = G.AZUL, nom = "agua" }, { x = x, y = f, c = { 140, 100, 50 }, nom = "fondo" } }
  local zmax, zmin = -1 / 0, 1 / 0
  for i = 1, #w do zmax, zmin = max(zmax, w[i]), min(zmin, f[i]) end
  if o.yn and o.yn < 1e3 then L[#L + 1] = { x = x, y = n, c = G.VERDE, nom = "yn", raya = true, fuera = n[1] > zmax + 2 * (zmax - zmin) } end
  if o.yc then L[#L + 1] = { x = x, y = c, c = G.ROJO, nom = "yc", raya = true } end
  g:xy({ s = L, marcas = o.marcas, ex = "x (" .. U.et("long") .. ")", ey = "z (" .. U.et("tir") .. ")", nx = "x", ny = "z" })
end
return V
