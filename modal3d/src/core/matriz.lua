-- core/matriz.lua - Matrices densas pequenas: producto, inversa, autovalores (Jacobi).
local M = {}
local abs, sqrt = math.abs, math.sqrt

function M.nueva(n, m)
  local a = {}
  for i = 1, n do
    local f = {}
    for j = 1, m or n do f[j] = 0 end
    a[i] = f
  end
  return a
end

function M.por(A, B)
  local n, m, p, C = #A, #B[1], #B, {}
  for i = 1, n do
    local Ai, f = A[i], {}
    for j = 1, m do
      local s = 0
      for k = 1, p do s = s + Ai[k] * B[k][j] end
      f[j] = s
    end
    C[i] = f
  end
  return C
end

function M.tras(A)
  local T = {}
  for j = 1, #A[1] do
    local f = {}
    for i = 1, #A do f[i] = A[i][j] end
    T[j] = f
  end
  return T
end

function M.vec(A, x)
  local y = {}
  for i = 1, #A do
    local s, f = 0, A[i]
    for j = 1, #x do s = s + f[j] * x[j] end
    y[i] = s
  end
  return y
end

-- Inversa por Gauss-Jordan con pivoteo; nil si es singular.
function M.inversa(A)
  local n, W = #A, {}
  for i = 1, n do
    local f = {}
    for j = 1, n do f[j] = A[i][j]; f[n + j] = (i == j) and 1 or 0 end
    W[i] = f
  end
  for k = 1, n do
    local p = k
    for i = k + 1, n do if abs(W[i][k]) > abs(W[p][k]) then p = i end end
    if abs(W[p][k]) < 1e-300 then return nil end
    W[k], W[p] = W[p], W[k]
    local fk, d = W[k], W[k][k]
    for j = 1, 2 * n do fk[j] = fk[j] / d end
    for i = 1, n do
      local fi = W[i]
      local g = fi[k]
      if i ~= k and g ~= 0 then for j = k, 2 * n do fi[j] = fi[j] - g * fk[j] end end
    end
  end
  local R = {}
  for i = 1, n do
    local f = {}
    for j = 1, n do f[j] = W[i][n + j] end
    R[i] = f
  end
  return R
end

-- Autovalores y autovectores de A simetrica (Jacobi ciclico). A se destruye.
-- Devuelve w (ascendente) y V con V[i][k] = componente i del vector k.
function M.jacobi(A, paso)
  local n = #A
  local V = M.nueva(n)
  for i = 1, n do V[i][i] = 1 end
  for ciclo = 1, 40 do
    local fuera, diag = 0, 0
    for i = 1, n do
      diag = diag + A[i][i] * A[i][i]
      for j = i + 1, n do fuera = fuera + A[i][j] * A[i][j] end
    end
    if fuera <= 1e-26 * diag or fuera == 0 then break end
    for p = 1, n - 1 do
      for q = p + 1, n do
        local apq = A[p][q]
        if apq * apq > 1e-34 * abs(A[p][p] * A[q][q]) then
          local th = (A[q][q] - A[p][p]) / (2 * apq)
          local t = 1 / (abs(th) + sqrt(th * th + 1))
          if th < 0 then t = -t end
          local c = 1 / sqrt(t * t + 1)
          local s = t * c
          for k = 1, n do
            local f = A[k]
            local a, b = f[p], f[q]
            f[p], f[q] = c * a - s * b, s * a + c * b
          end
          local fp, fq = A[p], A[q]
          for k = 1, n do
            local a, b = fp[k], fq[k]
            fp[k], fq[k] = c * a - s * b, s * a + c * b
          end
          for k = 1, n do
            local f = V[k]
            local a, b = f[p], f[q]
            f[p], f[q] = c * a - s * b, s * a + c * b
          end
        end
      end
      if paso then paso() end
    end
  end
  local ord = {}
  for i = 1, n do ord[i] = i end
  table.sort(ord, function(a, b) return A[a][a] < A[b][b] end)
  local w, X = {}, M.nueva(n)
  for k = 1, n do
    w[k] = A[ord[k]][ord[k]]
    for i = 1, n do X[i][k] = V[i][ord[k]] end
  end
  return w, X
end

return M
