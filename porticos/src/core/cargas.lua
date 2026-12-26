-- core/cargas.lua - Cargas de barra convertidas a piezas en ejes locales, medidas desde el nudo i.
--   { t="w", a, b, qx, qy }  distribuida: qx y qy son polinomios en (x - a)
--   { t="P", a, px, py }     { t="M", a, m }  (m antihorario +)     { t="e", e0, k0 }  deformacion impuesta
-- Carga del modelo q = { c, b, t, ... }:
--   t="w": a, z (nil = toda la barra), w1, w2, dir, ang, proy       t="P": a, p, dir, ang      t="M": a, m
--   t="f": a, z, dir, ang, proy, fn = "par"|"sen"|"cos"|"exp"|"pol"|"lib", q0, n, k = {c0..c3}, ex, kl, kq
--   t="T": ts, ti (cambio de temperatura arriba y abajo)            t="E": dl (alargamiento), kap (curvatura)
-- dir: "G" gravedad, "X", "Y" globales, "x", "y" locales, "A" angulo ang en grados desde +X.
local X = require("core.expr")
local C = {}
local abs, cos, sin, pi = math.abs, math.cos, math.sin, math.pi

-- componentes locales de una fuerza unitaria, y factor si la intensidad se da por longitud proyectada
function C.direccion(q, c, s)
  local d, gx, gy = q.dir or "G", 0, -1
  if d == "x" then return 1, 0, 1 elseif d == "y" then return 0, 1, 1 end
  if d == "X" then gx, gy = 1, 0 elseif d == "Y" then gx, gy = 0, 1
  elseif d == "A" then local a = (q.ang or 0) * pi / 180; gx, gy = cos(a), sin(a) end
  return gx * c + gy * s, -gx * s + gy * c, q.proy and abs(c * gy - s * gx) or 1
end

-- polinomio que pasa por n puntos de f en [0, h] (nodos de Chebyshev), por diferencias divididas
local function interpolar(f, h, n)
  local x, d = {}, {}
  for i = 1, n do x[i] = h / 2 * (1 - cos((2 * i - 1) * pi / (2 * n))); d[i] = f(x[i]) end
  for k = 2, n do for i = n, k, -1 do d[i] = (d[i] - d[i - 1]) / (x[i] - x[i - k + 1]) end end
  local p = { d[n] }
  for i = n - 1, 1, -1 do                     -- p = p (x - xi) + di
    local r = { d[i] - x[i] * p[1] }
    for k = 1, #p do r[k + 1] = p[k] - x[i] * (p[k + 1] or 0) end
    p = r
  end
  return p
end
C.interpolar = interpolar

-- intensidad q(t), t desde el inicio del tramo cargado de largo l
function C.funcion(q, l)
  local q0, n = q.q0 or 0, q.n or 1
  if q.fn == "par" then return function(t) local s = t / l; return 4 * q0 * s * (1 - s) end, { 0, 4 * q0 / l, -4 * q0 / l ^ 2 } end
  if q.fn == "pol" then local k = q.k; return function(t) return k[1] + t * (k[2] + t * (k[3] + t * k[4])) end, { k[1], k[2], k[3], k[4] } end
  if q.fn == "sen" then return function(t) return q0 * sin(n * pi * t / l) end end
  if q.fn == "cos" then return function(t) return q0 * cos(n * pi * t / (2 * l)) end end
  if q.fn == "exp" then return function(t) return q0 * math.exp(-n * t / l) end end
  local f = q.comp or X.compilar(q.ex)
  if not f then return function() return 0 end end
  return function(t) return f(t * (q.kl or 1)) / (q.kq or 1) end
end

local function por(p, k) local r = {}; for i = 1, #p do r[i] = p[i] * k end; return r end

-- agrega a `lis` las piezas de la carga q en una barra de largo L y direccion (c, s)
function C.piezas(lis, q, L, c, s)
  if q.t == "T" or q.t == "E" then lis[#lis + 1] = { t = "e", T = q.t == "T" and q or nil, dl = q.dl, kap = q.kap }; return end
  if q.t == "M" then lis[#lis + 1] = { t = "M", a = math.min(q.a, L), m = q.m }; return end
  local ux, uy, k = C.direccion(q, c, s)
  if abs(ux) < 1e-14 then ux = 0 end
  if abs(uy) < 1e-14 then uy = 0 end
  if q.t == "P" then lis[#lis + 1] = { t = "P", a = math.min(q.a, L), px = q.p * ux, py = q.p * uy }; return end
  local a, b = q.a or 0, math.min(q.z or L, L)
  local l = b - a
  if l < 1e-9 then return end
  if q.t == "w" then
    local p = { q.w1, ((q.w2 or q.w1) - q.w1) / l }
    if p[2] == 0 then p[2] = nil end
    lis[#lis + 1] = { t = "w", a = a, b = b, qx = por(p, ux * k), qy = por(p, uy * k) }
    return
  end
  local f, exacto = C.funcion(q, l)
  if exacto then lis[#lis + 1] = { t = "w", a = a, b = b, qx = por(exacto, ux * k), qy = por(exacto, uy * k) }; return end
  local n = q.fn == "lib" and 12 or 4 * math.max(1, math.ceil(q.n or 1))
  if n > 24 then n = 24 end
  for i = 0, n - 1 do                         -- tramos de grado 5: error relativo cercano a 1e-7 o menor
    local t0, h = l * i / n, l / n
    local p = interpolar(function(t) return f(t0 + t) end, h, 6)
    lis[#lis + 1] = { t = "w", a = a + t0, b = a + t0 + h, qx = por(p, ux * k), qy = por(p, uy * k), apr = true }
  end
end
return C
