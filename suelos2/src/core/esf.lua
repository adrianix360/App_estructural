-- core/esf.lua - Incremento de esfuerzo vertical en un semiespacio: Boussinesq (1), Westergaard (2) y 2:1 (3).
-- Carga = { t =, q =, x =, y =, b =, l =, P = polígono }. z hacia abajo, z > 0.
local M = require("core.mate")
local E = {}
local pi, sqrt, atan, abs, max, log = math.pi, math.sqrt, math.atan, math.abs, math.max, math.log
E.TIPOS = { "Puntual", "Lineal", "Franja", "Franja triangular", "Terraplén", "Rectángulo", "Círculo", "Anillo", "Polígono" }
local NU, ETA2, ETA                                   -- Westergaard: η² = (1 - 2ν)/(2 - 2ν)
function E.poisson(nu) NU = nu; ETA2 = (1 - 2 * nu) / (2 - 2 * nu); ETA = sqrt(ETA2) end
E.poisson(0)

-- esquina de un rectángulo a x b: factor de influencia
function E.esquina(a, b, z, met)
  if a == 0 or b == 0 then return 0 end
  local s = (a < 0) ~= (b < 0) and -1 or 1
  a, b = abs(a), abs(b)
  local m, n = a / z, b / z
  if met == 2 then
    local k = sqrt(ETA2 * (1 / (m * m) + 1 / (n * n)) + ETA2 * ETA2 / (m * m * n * n))
    return s * (pi / 2 - atan(k)) / (2 * pi)
  end
  local v, w = m * m + n * n + 1, m * m * n * n
  local r = 2 * m * n * sqrt(v)
  local t = atan(r / (v - w))
  if v - w < 0 then t = t + pi elseif v == w then t = pi / 2 end
  return s * (r / (v + w) * (v + 1) / v + t) / (4 * pi)
end
-- franja con carga que varía linealmente de q1 (en x1) a q2 (en x2); x, z del punto
function E.franja(x1, x2, q1, q2, x, z, met)
  if x2 - x1 < 1e-9 then return 0 end
  local a, b = x1 - x, x2 - x
  local k = (q2 - q1) / (x2 - x1)
  local c = q1 - k * a                                 -- q(t) = c + k t
  local I0, I1
  if met == 2 then
    local h = ETA * z
    I0 = (atan(b / h) - atan(a / h)) / pi
    I1 = h / (2 * pi) * log((h * h + b * b) / (h * h + a * a))
  else
    local function f(t) return (atan(t / z) + t * z / (z * z + t * t)) / pi end
    local function g(t) return -z ^ 3 / (pi * (z * z + t * t)) end
    I0, I1 = f(b) - f(a), g(b) - g(a)
  end
  return c * I0 + k * I1
end
-- área cualquiera: integral de contorno de F(r)(x dy - y dx), F(r) = [1 - g(r/z)]/r²
local function F(r2, z, met)
  local s = r2 / (z * z)
  if met == 2 then
    if s < 1e-8 then return 1 / (2 * ETA2 * z * z) end
    return (1 - ETA / sqrt(ETA2 + s)) / r2
  end
  if s < 1e-8 then return 1.5 / (z * z) end
  return (1 - (1 + s) ^ -1.5) / r2
end
function E.poligono(P, x, y, z, met)
  local n, s = #P / 2, 0
  for i = 1, n do
    local j = i % n + 1
    local ax, ay = P[2 * i - 1] - x, P[2 * i] - y
    local dx, dy = P[2 * j - 1] - x - ax, P[2 * j] - y - ay
    local L2 = dx * dx + dy * dy
    if L2 > 0 then
      local k = ax * dy - ay * dx                      -- constante en cada lado
      local L = sqrt(L2)
      local p = abs(k) / L
      local t0 = -(ax * dx + ay * dy) / L2             -- pie de la perpendicular
      -- cambio t = t0 + (h/L) sinh(w): suaviza el pico cerca del pie
      local h = sqrt(p * p + z * z)
      local function as(u) return log(u + sqrt(u * u + 1)) end
      local w0, w1 = as(-t0 * L / h), as((1 - t0) * L / h)
      if k ~= 0 then
        local np = max(1, math.ceil((w1 - w0) / 1.6))
        for q = 1, np do
          s = s + k * M.gauss(function(w)
            local e = math.exp(w)
            local sh, ch = (e - 1 / e) / 2, (e + 1 / e) / 2
            local d = h * sh
            return F(p * p + d * d, z, met) * h / L * ch
          end, w0 + (w1 - w0) * (q - 1) / np, w0 + (w1 - w0) * q / np)
        end
      end
    end
  end
  return s / (2 * pi)
end
function E.circulo(R, r, z, met)                       -- r = distancia al centro
  if R <= 0 then return 0 end
  if r < 1e-9 * R then return R * R * F(R * R, z, met) end
  local n = max(32, math.min(160, math.ceil(24 * R / z)))
  local s = 0
  for i = 1, n do
    local t = 2 * pi * (i - 0.5) / n
    local c = math.cos(t)
    s = s + F(R * R + r * r - 2 * R * r * c, z, met) * (R * R - R * r * c)
  end
  return s / n
end
function E.area(P)
  local n, a, cx, cy = #P / 2, 0, 0, 0
  for i = 1, n do
    local j = i % n + 1
    local k = P[2 * i - 1] * P[2 * j] - P[2 * j - 1] * P[2 * i]
    a = a + k; cx = cx + k * (P[2 * i - 1] + P[2 * j - 1]); cy = cy + k * (P[2 * i] + P[2 * j])
  end
  a = a / 2
  if a == 0 then return 0, 0, 0 end
  return abs(a), cx / (6 * a), cy / (6 * a)
end
local function dentro(d, l) return abs(d) <= l / 2 + 1e-9 end
local function dos_uno(c, x, y, z)
  local t, q, dx, dy, b, l = c.t, c.q, x - c.x, y - c.y, c.b, c.l
  if t == 1 then return dentro(dx, z) and dentro(dy, z) and q / (z * z) or 0
  elseif t == 2 then return dentro(dx, z) and q / z or 0
  elseif t == 3 then return dentro(dx, b + z) and q * b / (b + z) or 0
  elseif t == 4 then return dentro(dx, abs(b) + z) and q * abs(b) / 2 / (abs(b) + z) or 0
  elseif t == 5 then local w = b + 2 * l; return dentro(dx, w + z) and q * (b + l) / (w + z) or 0
  elseif t == 6 then return dentro(dx, b + z) and dentro(dy, l + z) and q * b * l / ((b + z) * (l + z)) or 0
  elseif t == 7 or t == 8 then
    local a = t == 8 and b * b - l * l or b * b
    return sqrt(dx * dx + dy * dy) <= (b + z) / 2 and q * a / (b + z) ^ 2 or 0
  end
  local a, cx, cy = E.area(c.P)
  local s = sqrt(a)
  return dentro(x - cx, s + z) and dentro(y - cy, s + z) and q * a / (s + z) ^ 2 or 0
end
-- esfuerzo de una carga en (x, y, z)
function E.uno(c, x, y, z, met)
  if z < 1e-6 then z = 1e-6 end
  if met == 3 then return dos_uno(c, x, y, z) end
  local t, q, dx, dy, b, l = c.t, c.q, x - c.x, y - c.y, c.b, c.l
  if t == 1 then
    local s = (dx * dx + dy * dy) / (z * z)
    if met == 2 then return q / (2 * pi * z * z) * ETA / (ETA2 + s) ^ 1.5 end
    return 3 * q / (2 * pi * z * z) / (1 + s) ^ 2.5
  elseif t == 2 then
    local s = (dx / z) ^ 2
    if met == 2 then return q / (pi * z) * ETA / (ETA2 + s) end
    return 2 * q / (pi * z) / (1 + s) ^ 2
  elseif t == 3 then return E.franja(-b / 2, b / 2, q, q, dx, z, met)
  elseif t == 4 then
    if b < 0 then return E.franja(b / 2, -b / 2, q, 0, dx, z, met) end
    return E.franja(-b / 2, b / 2, 0, q, dx, z, met)
  elseif t == 5 then
    return E.franja(-b / 2 - l, -b / 2, 0, q, dx, z, met) + E.franja(-b / 2, b / 2, q, q, dx, z, met) + E.franja(b / 2, b / 2 + l, q, 0, dx, z, met)
  elseif t == 6 then
    local a1, a2, b1, b2 = b / 2 - dx, b / 2 + dx, l / 2 - dy, l / 2 + dy
    return q * (E.esquina(a1, b1, z, met) + E.esquina(a1, b2, z, met) + E.esquina(a2, b1, z, met) + E.esquina(a2, b2, z, met))
  elseif t == 7 then return q * E.circulo(b / 2, sqrt(dx * dx + dy * dy), z, met)
  elseif t == 8 then
    local r = sqrt(dx * dx + dy * dy)
    return q * (E.circulo(b / 2, r, z, met) - E.circulo(l / 2, r, z, met))
  end
  return q * abs(E.poligono(c.P, x, y, z, met))
end
function E.total(C, x, y, z, met)
  local s = 0
  for i = 1, #C do s = s + E.uno(C[i], x, y, z, met) end
  return s
end
return E
