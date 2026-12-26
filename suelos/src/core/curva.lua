-- core/curva.lua - Curva granulometrica: interpolacion semilogaritmica, D10, D30, D60, Cu, Cc y regresiones.
local C = {}
local log = math.log
-- p = { {mm, pasa}.. } de mayor a menor abertura
function C.pasa(p, d)
  for i = 1, #p do if math.abs(p[i][1] - d) < 1e-9 then return p[i][2], true end end
  if #p == 0 then return nil end
  if d > p[1][1] then return p[1][2] >= 99.999 and 100 or nil end
  for i = 1, #p - 1 do
    local a, b = p[i], p[i + 1]
    if d < a[1] and d > b[1] then return b[2] + (a[2] - b[2]) * log(d / b[1]) / log(a[1] / b[1]) end
  end
  return p[#p][2] <= 0 and 0 or nil
end
-- abertura para un % que pasa, con el tramo usado; nil si la curva no llega
function C.D(p, q)
  for i = 1, #p - 1 do
    local a, b = p[i], p[i + 1]
    if a[2] >= q and b[2] <= q and a[2] > b[2] then
      return math.exp(log(b[1]) + (log(a[1]) - log(b[1])) * (q - b[2]) / (a[2] - b[2])), a, b
    end
  end
end
function C.coef(p)
  local d10, d30, d60 = C.D(p, 10), C.D(p, 30), C.D(p, 60)
  return { d10 = d10, d30 = d30, d60 = d60, cu = d10 and d60 and d60 / d10, cc = d10 and d30 and d60 and d30 * d30 / (d10 * d60) }
end
-- minimos cuadrados de grado n; devuelve coeficientes c0..cn y el error medio cuadratico. Centra x para no perder cifras.
function C.ajuste(x, y, n)
  local m, x0 = #x, 0
  for i = 1, m do x0 = x0 + x[i] / m end
  local A = {}
  for i = 0, n do
    A[i + 1] = {}
    for j = 0, n do local s = 0; for k = 1, m do s = s + (x[k] - x0) ^ (i + j) end; A[i + 1][j + 1] = s end
    local s = 0; for k = 1, m do s = s + y[k] * (x[k] - x0) ^ i end; A[i + 1][n + 2] = s
  end
  for c = 1, n + 1 do
    local p = c
    for r = c + 1, n + 1 do if math.abs(A[r][c]) > math.abs(A[p][c]) then p = r end end
    A[c], A[p] = A[p], A[c]
    if math.abs(A[c][c]) < 1e-12 then return nil end
    for r = 1, n + 1 do if r ~= c then local f = A[r][c] / A[c][c]; for k = c, n + 2 do A[r][k] = A[r][k] - f * A[c][k] end end end
  end
  local b = {}
  for i = 1, n + 1 do b[i] = A[i][n + 2] / A[i][i] end
  local function f(v) local s, d = 0, v - x0; for i = n + 1, 1, -1 do s = s * d + b[i] end; return s end
  local e = 0
  for k = 1, m do e = e + (f(x[k]) - y[k]) ^ 2 / m end
  return f, math.sqrt(e), b, x0
end
return C
