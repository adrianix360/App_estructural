-- core/secc.lua - Geometría exacta de las secciones. Cada contorno es una cadena de rectas y arcos recorrida de la
-- orilla izquierda a la derecha pasando por el fondo; con z(x) el fondo y y la cota del agua:
--   A = ∫(y - z)dx    I = A·yc = ∫(y - z)²/2 dx    T = ∫dx    P = ∫ds   (solo donde z < y)
-- La parábola tiene fórmula cerrada y la elipse es un círculo escalado (P por cuadratura de Gauss).
local M = require("core.mate")
local S = {}
S.__index = S
local sin, cos, asin, atan2, sqrt, pi, abs, min, max, floor = math.sin, math.cos, math.asin, math.atan2, math.sqrt, math.pi, math.abs, math.min, math.max, math.floor
local INF = 1e4                                  -- altura de las paredes de un canal abierto sin tope

S.nombres = { "Rectangular", "Trapezoidal", "Triangular", "Parabólica", "Semicircular", "Canal en U", "Circular", "Circular con sedimento",
  "Elipse", "Herradura", "Ovoide 3x2", "Bóveda", "Bóveda, base trapecial", "Bóveda, techo trapecial", "Natural por puntos" }
local function en(...) local t = {}; for _, k in ipairs({ ... }) do t[k] = true end; return function(d) return t[d.s] end end
S.metodos = { "Horton-Einstein", "Pavlovskii", "Lotter" }
S.criterios = { "Sección única", "Energía, α(y)", "Momentum, β(y)" }
-- campos de la sección para la pestaña Datos; def cambia los valores del ejemplo; extra = campos que siguen
function S.campos(def, extra)
  def = def or {}
  local L = {
    { "s", "Sección", S.nombres, 2, galeria = true },
    { "sb", "Fondo b", "tir", 2, pos = true, si = en(1, 2, 12, 13, 14), desc = "Ancho del fondo" },
    { "z1", "Talud izq. z1", nil, 1, min = 0, max = 50, si = en(2, 3), desc = "Horizontal por 1 vertical" },
    { "z2", "Talud der. z2", nil, 1, min = 0, max = 50, si = en(2, 3), desc = "Horizontal por 1 vertical" },
    { "sT", "Espejo T0", "tir", 2, pos = true, si = en(4), desc = "Ancho de la parábola a la altura y0" },
    { "sY", "Altura y0", "tir", 1, pos = true, si = en(4), desc = "Altura a la que se midió T0" },
    { "sD", "Diámetro D", "tir", 2, pos = true, si = en(5, 6, 7, 8, 10, 11), desc = "Ancho mayor de la sección" },
    { "hs", "Sedimento hs", "tir", 0.4, pos = true, si = en(8), desc = "Altura del sedimento; y se mide sobre él" },
    { "eB", "Ancho", "tir", 3, pos = true, si = en(9) }, { "eH", "Alto", "tir", 2, pos = true, si = en(9) },
    { "sB", "Ancho mayor B", "tir", 2.6, pos = true, si = en(13), desc = "Diámetro de la bóveda" },
    { "hc", "Alto del chaflán", "tir", 0.4, pos = true, si = en(13) },
    { "hp", "Alto de pared", "tir", 1.2, pos = true, si = en(12, 13, 14) },
    { "ht", "Alto del techo", "tir", 0.4, pos = true, si = en(14) }, { "bt", "Ancho del techo", "tir", 1.2, min = 0, si = en(14) },
    { "sP", "Puntos", nil, tabla = {
      { "x", "x", "long", 0, desc = "Distancia, de izquierda a derecha" }, { "z", "z", "long", 0, desc = "Cota del terreno" },
      { "n", "n tramo", nil, 0, min = 0, max = 1, an = 54, desc = "Del punto al siguiente; 0 usa el n general" },
      { "R", "R arco", "long", 0, an = 54, desc = "Radio del tramo: 0 recta, + hondo, - convexo" },
      { "k", "Banco", { "No", "Sí" }, 1, desc = "Sí: aquí cambia la subsección" } },
      filas = { { 0, 3, 0.05 }, { 2, 1.8, 0.05 }, { 12, 1.6, 0.05, 0, 2 }, { 14, 0, 0.03 }, { 20, 0, 0.03 }, { 22, 1.6, 0.05, 0, 2 }, { 34, 1.8, 0.05 }, { 36, 3, 0.05 } },
      min = 3, max = 40, si = en(15), desc = "Terreno de izquierda a derecha" },
    { "nc", "n compuesto", S.metodos, 1, si = en(15), desc = "Para un tramo con varias rugosidades" },
  }
  if not (extra and extra.sincr) then L[#L + 1] = { "cr", "Criterio de yc", S.criterios, 1, si = en(15), desc = "Con bancos, α y β salen de las subsecciones" } end
  if def.sb and not def.sB then def.sB = 1.3 * def.sb end
  for _, c in ipairs(L) do if def[c[1]] ~= nil then c[4] = def[c[1]] end end
  for _, c in ipairs(extra or {}) do L[#L + 1] = c end
  return L
end
S.claves = { "s", "sb", "z1", "z2", "sT", "sY", "sD", "hs", "eB", "eH", "sB", "hc", "hp", "ht", "bt", "sP", "nc", "cr", "Q", "l", "n", "C", "S", "al" }

local function R(x1, z1, x2, z2) return { x1 = x1, z1 = z1, x2 = x2, z2 = z2 } end
local function Ar(xc, zc, r, a1, a2) return { xc = xc, zc = zc, r = r, a1 = a1, a2 = a2 } end
-- cadena del contorno con altura H de las paredes en los canales sin tope
local C = {
  function(d, H) local b = d.sb / 2; return { R(-b, H, -b, 0), R(-b, 0, b, 0), R(b, 0, b, H) } end,
  function(d, H) local b = d.sb / 2; return { R(-b - d.z1 * H, H, -b, 0), R(-b, 0, b, 0), R(b, 0, b + d.z2 * H, H) } end,
  function(d, H) return { R(-d.z1 * H, H, 0, 0), R(0, 0, d.z2 * H, H) } end,
  nil,
  function(d) local r = d.sD / 2; return { Ar(0, r, r, pi, 2 * pi) } end,
  function(d, H) local r = d.sD / 2; H = max(H, r); return { R(-r, H, -r, r), Ar(0, r, r, pi, 2 * pi), R(r, r, r, H) } end,
  function(d) local r = d.sD / 2; return { Ar(0, r, r, pi / 2, 5 * pi / 2) } end,
  function(d)
    local r = d.sD / 2
    M.exige(d.hs < d.sD, "El sedimento debe ser menor que el diámetro.")
    local a, zc = asin((d.hs - r) / r), r - d.hs
    local w = r * cos(a)
    return { Ar(0, zc, r, pi / 2, pi - a), R(-w, 0, w, 0), Ar(0, zc, r, 2 * pi + a, 5 * pi / 2) }
  end,
  nil,
  function(d)                                     -- herradura estándar: arcos de radio D abajo y a los lados
    local D, r = d.sD, d.sD / 2
    local zi = D * (1 - sqrt(7)) / 4 + r          -- corte del arco del fondo con los laterales (0.0886 D)
    local xi = sqrt(D * D - (zi - D) ^ 2)
    local a, b = asin((r - zi) / D), asin(xi / D)
    return { Ar(0, r, r, pi / 2, pi), Ar(r, r, D, pi, pi + a), Ar(0, D, D, 1.5 * pi - b, 1.5 * pi + b), Ar(-r, r, D, 2 * pi - a, 2 * pi), Ar(0, r, r, 2 * pi, 2.5 * pi) }
  end,
  function(d)                                     -- ovoide: alto 1.5 D, fondo de radio D/4, lados de radio 1.5 D
    local D, a = d.sD, asin(0.6)
    return { Ar(0, D, D / 2, pi / 2, pi), Ar(D, D, 1.5 * D, pi, pi + a), Ar(0, D / 4, D / 4, pi + a, 2 * pi - a), Ar(-D, D, 1.5 * D, 2 * pi - a, 2 * pi), Ar(0, D, D / 2, 2 * pi, 2.5 * pi) }
  end,
  function(d) local r, h = d.sb / 2, d.hp; return { Ar(0, h, r, pi / 2, pi), R(-r, h, -r, 0), R(-r, 0, r, 0), R(r, 0, r, h), Ar(0, h, r, 2 * pi, 2.5 * pi) } end,
  function(d)
    M.exige(d.sB >= d.sb, "El ancho mayor B debe ser al menos b.")
    local r, b, c = d.sB / 2, d.sb / 2, d.hc
    local h = c + d.hp
    return { Ar(0, h, r, pi / 2, pi), R(-r, h, -r, c), R(-r, c, -b, 0), R(-b, 0, b, 0), R(b, 0, r, c), R(r, c, r, h), Ar(0, h, r, 2 * pi, 2.5 * pi) }
  end,
  function(d)
    M.exige(d.bt <= d.sb, "El ancho del techo no puede pasar de b.")
    local b, t, h, k = d.sb / 2, d.bt / 2, d.hp, d.hp + d.ht
    return { R(0, k, -t, k), R(-t, k, -b, h), R(-b, h, -b, 0), R(-b, 0, b, 0), R(b, 0, b, h), R(b, h, t, k), R(t, k, 0, k) }
  end,
  function(d)
    local P, L, z0, k = d.sP, {}, 1 / 0, 1
    M.exige(#P >= 3, "La sección natural necesita al menos 3 puntos.")
    for _, p in ipairs(P) do z0 = min(z0, p.z) end
    for i = 1, #P - 1 do
      local a, b = P[i], P[i + 1]
      M.exige(b.x >= a.x, "Los puntos deben ir de izquierda a derecha: revise x en la fila " .. (i + 1) .. ".")
      if i > 1 and a.k == 2 then k = k + 1 end
      local e
      local c = sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
      if a.R ~= 0 and c > 0 then
        local r = abs(a.R)
        M.exige(2 * r >= c * (1 - 1e-9), "El radio de la fila " .. i .. " es menor que media cuerda.")
        local h, sg = sqrt(max(0, r * r - c * c / 4)), a.R > 0 and 1 or -1
        local ux, uz = (b.x - a.x) / c, (b.z - a.z) / c
        local xc, zc = (a.x + b.x) / 2 - sg * uz * h, (a.z + b.z) / 2 + sg * ux * h - z0
        local a1, a2 = atan2(a.z - z0 - zc, a.x - xc), atan2(b.z - z0 - zc, b.x - xc)
        if sg > 0 then while a2 < a1 do a2 = a2 + 2 * pi end else while a2 > a1 do a2 = a2 - 2 * pi end end
        e = Ar(xc, zc, r, a1, a2)
      else e = R(a.x, a.z - z0, b.x, b.z - z0) end
      e.k, e.n = k, a.n
      L[#L + 1] = e
    end
    return L, min(P[1].z, P[#P].z) - z0, k
  end,
}
local ALTO = {                                    -- tirante máximo (nil: sin tope)
  [5] = function(d) return d.sD / 2 end, [7] = function(d) return d.sD end, [8] = function(d) return d.sD - d.hs end, [9] = function(d) return d.eH end,
  [10] = function(d) return d.sD end, [11] = function(d) return 1.5 * d.sD end, [12] = function(d) return d.hp + d.sb / 2 end,
  [13] = function(d) return d.hc + d.hp + d.sB / 2 end, [14] = function(d) return d.hp + d.ht end,
}
function S.nueva(d)
  local t = d.s or 2
  local s = setmetatable({ t = t, d = d, cerrada = t >= 7 and t ~= 15, ns = 1 }, S)
  if C[t] then
    local top
    s.L, top, s.ns = C[t](d, INF)
    s.ns = s.ns or 1
    s.ymax = top
    if t == 15 then
      s.fondo = 0
      M.exige(top > 0, "El primer y el último punto deben quedar más altos que el fondo.")
    end
  end
  if ALTO[t] then s.ymax = ALTO[t](d) end
  return s
end

-- aporte de un tramo de la cadena por debajo de y: A, P, T, I
local function recta(e, y)
  local xa, za, xb, zb = e.x1, e.z1, e.x2, e.z2
  if za >= y and zb >= y then return 0, 0, 0, 0 end
  if za > y then local f = (y - zb) / (za - zb); xa, za = xb + (xa - xb) * f, y
  elseif zb > y then local f = (y - za) / (zb - za); xb, zb = xa + (xb - xa) * f, y end
  local dx, dz, p, q = xb - xa, zb - za, y - za, y - zb
  return dx * (p + q) / 2, sqrt(dx * dx + dz * dz), dx, dx * (p * p + p * q + q * q) / 6
end
local function arcoab(h, r, a, b)                 -- integrales exactas entre los ángulos a y b, h = y - zc
  local ca, cb = cos(a), cos(b)
  local s1 = ca - cb
  local s2 = (b - a) / 2 - (sin(2 * b) - sin(2 * a)) / 4
  local s3 = (cb ^ 3 - ca ^ 3) / 3 + s1
  return -h * r * s1 + r * r * s2, r * abs(b - a), r * (cb - ca), -r / 2 * (h * h * s1 - 2 * h * r * s2 + r * r * s3)
end
local function arco(e, y)
  local h, r, a, b = y - e.zc, e.r, e.a1, e.a2
  if h >= r then return arcoab(h, r, a, b) elseif h <= -r then return 0, 0, 0, 0 end
  local w, sg = asin(h / r), 1                     -- bajo el agua: ángulos en [π - w, 2π + w] + 2πk
  if a > b then a, b, sg = b, a, -1 end
  local A, P, T, I = 0, 0, 0, 0
  for k = -2, 1 do
    local p, q = max(a, pi - w + 2 * pi * k), min(b, 2 * pi + w + 2 * pi * k)
    if q > p then local x, l, t, i = arcoab(h, r, p, q); A, P, T, I = A + sg * x, P + l, T + sg * t, I + sg * i end
  end
  return A, P, T, I
end
-- A, P, T, I (I = primer momento del área respecto a la superficie) para el tirante y
function S:geo(y)
  local d = self.d
  if y <= 0 then return 0, 0, 0, 0 end
  if self.cerrada and y > self.ymax then y = self.ymax end
  if self.t == 4 then
    local T = d.sT * sqrt(y / d.sY)
    local u = 4 * y / T
    return 2 / 3 * T * y, T / 2 * (sqrt(1 + u * u) + math.log(u + sqrt(1 + u * u)) / u), T, 4 / 15 * T * y * y
  elseif self.t == 9 then
    local a, c = d.eB / 2, d.eH / 2
    local t = min(1, max(-1, 1 - y / c))
    local f = math.acos(t)
    local h, s = -t, sin(f)
    local A1 = f - sin(2 * f) / 2
    local P, n = 0, 4
    for i = 1, n do P = P + M.gauss(function(u) return sqrt((a * cos(u)) ^ 2 + (c * sin(u)) ^ 2) end, f * (i - 1) / n, f * i / n) end
    return a * c * A1, 2 * P, 2 * a * s, a * c * c * (h * A1 + 2 / 3 * s ^ 3)
  end
  local A, P, T, I = 0, 0, 0, 0
  for _, e in ipairs(self.L) do
    local x, p, t, i
    if e.r then x, p, t, i = arco(e, y) else x, p, t, i = recta(e, y) end
    A, P, T, I = A + x, P + p, T + t, I + i
  end
  if self.cerrada and y >= self.ymax then T = 0 end
  return A, P, T, I
end
-- subsecciones entre bancos: { {A, P, T, I, n} }. n0 = rugosidad general, met = método del n compuesto
function S:partes(y, n0, met)
  local L = {}
  for k = 1, self.ns do L[k] = { A = 0, P = 0, T = 0, I = 0, sn = 0 } end
  for _, e in ipairs(self.L) do
    local x, p, t, i
    if e.r then x, p, t, i = arco(e, y) else x, p, t, i = recta(e, y) end
    if p > 0 then
      local q, n = L[e.k or 1], e.n and e.n > 0 and e.n or n0
      q.A, q.P, q.T, q.I = q.A + x, q.P + p, q.T + t, q.I + i
      q.sn = q.sn + (met == 2 and p * n * n or met == 3 and p / n or p * n ^ 1.5)
    end
  end
  for _, q in ipairs(L) do
    if q.P > 0 then
      if met == 2 then q.n = sqrt(q.sn / q.P) elseif met == 3 then q.n = q.P / q.sn else q.n = (q.sn / q.P) ^ (2 / 3) end
    end
  end
  return L
end

-- ---------------------------------------------------------------- dibujo
-- puntos del contorno {x, z, ...} con paredes de altura H
function S:puntos(H)
  local p = {}
  local d = self.d
  if self.t == 4 then
    for i = -12, 12 do local z = H * (i / 12) ^ 2; p[#p + 1] = (i < 0 and -1 or 1) * d.sT / 2 * sqrt(z / d.sY); p[#p + 1] = z end
    return p
  elseif self.t == 9 then
    for i = 0, 36 do local a = pi / 2 + 2 * pi * i / 36; p[#p + 1] = d.eB / 2 * cos(a); p[#p + 1] = d.eH / 2 * (1 + sin(a)) end
    return p
  end
  for _, e in ipairs(self.t <= 6 and C[self.t](d, H) or self.L) do
    if e.r then
      local n = max(3, math.ceil(abs(e.a2 - e.a1) / 0.13))
      for i = 0, n do local a = e.a1 + (e.a2 - e.a1) * i / n; p[#p + 1] = e.xc + e.r * cos(a); p[#p + 1] = e.zc + e.r * sin(a) end
    else p[#p + 1] = e.x1; p[#p + 1] = e.z1; p[#p + 1] = e.x2; p[#p + 1] = e.z2 end
  end
  return p
end
-- polígono del agua: el contorno recortado a la cota y
function S.mojado(p, y)
  local q = {}
  for i = 1, #p - 3, 2 do
    local xa, za, xb, zb = p[i], p[i + 1], p[i + 2], p[i + 3]
    if za <= y then q[#q + 1] = xa; q[#q + 1] = za end
    if (za < y) ~= (zb < y) and za ~= zb then q[#q + 1] = xa + (xb - xa) * (y - za) / (zb - za); q[#q + 1] = y end
  end
  if p[#p] <= y then q[#q + 1] = p[#p - 1]; q[#q + 1] = p[#p] end
  return q
end
S.FA = {                                          -- fórmulas para la memoria: A, P, T
  { "b·y", "b + 2y", "b" },
  { "b·y + (z1 + z2)·y²/2", "b + y·(√(1+z1²) + √(1+z2²))", "b + (z1 + z2)·y" },
  { "(z1 + z2)·y²/2", "y·(√(1+z1²) + √(1+z2²))", "(z1 + z2)·y" },
  { "2/3·T·y", "T/2·[√(1+u²) + ln(u+√(1+u²))/u], u = 4y/T", "T0·√(y/y0)" },
  { "D²/8·(θ - sen θ), θ = 2·acos(1 - 2y/D)", "θ·D/2", "D·sen(θ/2)" },
}
S.FA[7] = S.FA[5]
S.FA[6] = { "πD²/8 + D·(y - D/2)  (y > D/2)", "πD/2 + 2·(y - D/2)", "D" }
S.FA[9] = { "a·c·(θ/2 - sen θ/2), a, c: semiejes", "integral de arco de la elipse (Gauss)", "2a·√(1 - (1 - y/c)²)" }
function S.formulas(t) return S.FA[t] or { "∫(y - z)·dx, exacta por rectas y arcos", "suma de los tramos mojados", "ancho de la superficie libre" } end
return S
