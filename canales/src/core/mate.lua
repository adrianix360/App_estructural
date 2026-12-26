-- core/mate.lua - Herramientas numéricas comunes.
local M = {}
local abs, max, min, sqrt, log, pi = math.abs, math.max, math.min, math.sqrt, math.log, math.pi
M.RAD = pi / 180
function M.err(msg) error({ msg = msg }, 0) end
function M.exige(c, msg) if not c then error({ msg = msg }, 0) end; return c end

-- raíz de f en [a, b] por bisección (nil si no hay cambio de signo)
function M.raiz(f, a, b, n)
  local fa, fb = f(a), f(b)
  if fa == 0 then return a elseif fb == 0 then return b end
  if fa * fb > 0 then return nil end
  for _ = 1, n or 60 do
    local c = (a + b) / 2
    local fc = f(c)
    if fc == 0 then return c end
    if fa * fc < 0 then b = c else a, fa = c, fc end
  end
  return (a + b) / 2
end
-- recta y = a + b x por mínimos cuadrados: a, b, r². cero = true obliga a = 0
function M.recta(xs, ys, cero)
  local n, sx, sy, sxx, sxy, syy = #xs, 0, 0, 0, 0, 0
  for i = 1, n do
    local x, y = xs[i], ys[i]
    sx, sy, sxx, sxy, syy = sx + x, sy + y, sxx + x * x, sxy + x * y, syy + y * y
  end
  if cero then
    local b = sxx > 0 and sxy / sxx or 0
    return 0, b, 1
  end
  local d = n * sxx - sx * sx
  if n < 2 or abs(d) < 1e-14 * max(1e-30, n * sxx) then return nil end
  local b = (n * sxy - sx * sy) / d
  local vy = n * syy - sy * sy
  return (sy - b * sx) / n, b, vy > 0 and (n * sxy - sx * sy) ^ 2 / (d * vy) or 1
end
-- interpolación lineal en tablas crecientes; fuera de rango usa el extremo
function M.interp(xs, ys, x)
  local n = #xs
  if x <= xs[1] then return ys[1] elseif x >= xs[n] then return ys[n] end
  for i = 2, n do
    if x <= xs[i] then return ys[i - 1] + (ys[i] - ys[i - 1]) * (x - xs[i - 1]) / (xs[i] - xs[i - 1]) end
  end
end
-- sistema lineal A x = b (Gauss con pivote)
function M.resolver(A, b)
  local n = #b
  for k = 1, n do
    local p = k
    for i = k + 1, n do if abs(A[i][k]) > abs(A[p][k]) then p = i end end
    A[k], A[p], b[k], b[p] = A[p], A[k], b[p], b[k]
    if abs(A[k][k]) < 1e-300 then return nil end
    for i = k + 1, n do
      local f = A[i][k] / A[k][k]
      for j = k, n do A[i][j] = A[i][j] - f * A[k][j] end
      b[i] = b[i] - f * b[k]
    end
  end
  for k = n, 1, -1 do
    for j = k + 1, n do b[k] = b[k] - A[k][j] * b[j] end
    b[k] = b[k] / A[k][k]
  end
  return b
end
-- polinomio de grado g por mínimos cuadrados: coeficientes c[1] + c[2] x + ...
function M.polinomio(xs, ys, g)
  local A, b = {}, {}
  for i = 1, g + 1 do
    A[i], b[i] = {}, 0
    for j = 1, g + 1 do
      local s = 0
      for k = 1, #xs do s = s + xs[k] ^ (i + j - 2) end
      A[i][j] = s
    end
    for k = 1, #xs do b[i] = b[i] + ys[k] * xs[k] ^ (i - 1) end
  end
  return M.resolver(A, b)
end
function M.simpson(f, a, b, n)
  n = n or 20
  local h, s = (b - a) / n, f(a) + f(b)
  for i = 1, n - 1 do s = s + f(a + i * h) * (i % 2 == 1 and 4 or 2) end
  return s * h / 3
end
-- Gauss-Legendre de 8 puntos
local GX = { 0.1834346424956498, 0.5255324099163290, 0.7966664774136267, 0.9602898564975363 }
local GW = { 0.3626837833783620, 0.3137066458778873, 0.2223810344533745, 0.1012285362903763 }
function M.gauss(f, a, b)
  local m, h, s = (a + b) / 2, (b - a) / 2, 0
  for i = 1, 4 do s = s + GW[i] * (f(m + h * GX[i]) + f(m - h * GX[i])) end
  return s * h
end
function M.log10(x) return log(x) / 2.302585092994046 end
-- Illinois (falsa posición corregida) en [a, b] con cambio de signo. it = tabla opcional con las iteraciones {k, x, f}
function M.illinois(f, a, b, it, fa, fb)
  fa, fb = fa or f(a), fb or f(b)
  if fa == 0 then return a elseif fb == 0 then return b end
  if fa * fb > 0 then return nil end
  local c, lado = a, 0
  for k = 1, 160 do
    c = (a * fb - b * fa) / (fb - fa)
    if not (c > min(a, b) and c < max(a, b)) or k % 12 == 0 or (k > 24 and k % 2 == 0) then c = (a + b) / 2 end
    local fc = f(c)
    if it then it[#it + 1] = { k, c, fc } end
    if fc == 0 or abs(b - a) < 1e-13 * max(1, abs(c)) then return c end
    if fc * fb < 0 then
      if abs(c - b) < 1e-14 * max(1, abs(c)) then return c end
      a, fa, b, fb, lado = b, fb, c, fc, 0
    else
      if abs(c - b) < 1e-14 * max(1, abs(c)) then return c end
      b, fb = c, fc
      fa = fa / 2
    end
  end
  return c
end
-- todas las raíces de f en [a, b] con un barrido de n tramos (cuadrático: más fino cerca de a). Devuelve { {x, signo} }
function M.raices(f, a, b, n, it)
  local L, x0, f0 = {}, a, f(a)
  for i = 1, n do
    local x = a + (b - a) * (i / n) ^ 2
    local fx = f(x)
    if f0 * fx < 0 or (fx == 0 and f0 ~= 0) then
      local t = it and #L == 0 and it or nil
      L[#L + 1] = { M.illinois(f, x0, x, t, f0, fx), f0 > 0 and 1 or -1 }
    end
    if fx ~= 0 then x0, f0 = x, fx end
  end
  return L
end
return M
