-- core/perfil.lua - Matriz simetrica en perfil (skyline) y factorizacion LDL^T.
-- La columna j guarda las filas top[j]..j en A.c[j][1..j-top[j]+1].
--   P.crear(n, top) -> A            P.sumar(A, i, j, v)   (i, j en cualquier orden)
--   P.factorizar(A, paso) -> nneg | nil, ecuacion    (nneg = pivotes negativos, para Sturm)
--   P.resolver(A, b)   b se reemplaza por la solucion
--   P.por(A, x) -> A*x (solo antes de factorizar)    P.copia(A) -> copia
local P = {}
local abs = math.abs

function P.crear(n, top)
  local c = {}
  for j = 1, n do
    local t = {}
    for k = 1, j - top[j] + 1 do t[k] = 0 end
    c[j] = t
  end
  return { n = n, top = top, c = c }
end

function P.sumar(A, i, j, v)
  if i > j then i, j = j, i end
  local cj, k = A.c[j], i - A.top[j] + 1
  cj[k] = cj[k] + v
end

function P.copia(A)
  local c = {}
  for j = 1, A.n do
    local t, o = {}, A.c[j]
    for k = 1, #o do t[k] = o[k] end
    c[j] = t
  end
  return { n = A.n, top = A.top, c = c }
end

function P.por(A, x)
  local n, top, c, y = A.n, A.top, A.c, {}
  for j = 1, n do y[j] = 0 end
  for j = 1, n do
    local cj, m, xj = c[j], top[j] - 1, x[j]
    local s = cj[j - m] * xj
    for i = m + 1, j - 1 do
      local a = cj[i - m]
      s = s + a * x[i]
      y[i] = y[i] + a * xj
    end
    y[j] = y[j] + s
  end
  return y
end

-- Un GDL sin ninguna rigidez (diagonal 0) queda anulado (nulo[j]); si recibe carga es un mecanismo.
function P.factorizar(A, paso)
  local n, top, c = A.n, A.top, A.c
  local D, nulo, nneg = {}, {}, 0
  for j = 1, n do
    local cj, mj = c[j], top[j] - 1
    local d0 = cj[j - mj]
    for i = mj + 2, j - 1 do
      local ci, mi = c[i], top[i] - 1
      local k0 = mi > mj and mi or mj
      local s = cj[i - mj]
      for k = k0 + 1, i - 1 do s = s - ci[k - mi] * cj[k - mj] end
      cj[i - mj] = s
    end
    local d = d0
    for i = mj + 1, j - 1 do
      local t = cj[i - mj]
      if t ~= 0 then
        local l = t / D[i]
        d = d - l * t
        cj[i - mj] = l
      end
    end
    if d0 == 0 and d == 0 then
      nulo[j] = true
      d = 1
    elseif abs(d) <= 1e-10 * abs(d0) then
      return nil, j
    end
    if d < 0 then nneg = nneg + 1 end
    D[j] = d
    cj[j - mj] = d
    if paso and j % 8 == 0 then paso(j / n) end
  end
  A.D, A.nulo = D, nulo
  return nneg
end

function P.resolver(A, b)
  local n, top, c, D, nulo = A.n, A.top, A.c, A.D, A.nulo
  for j = 1, n do
    local cj, m, s = c[j], top[j] - 1, b[j]
    for i = m + 1, j - 1 do s = s - cj[i - m] * b[i] end
    b[j] = s
  end
  for j = 1, n do b[j] = nulo[j] and 0 or b[j] / D[j] end
  for j = n, 1, -1 do
    local cj, m, x = c[j], top[j] - 1, b[j]
    if x ~= 0 then
      for i = m + 1, j - 1 do b[i] = b[i] - cj[i - m] * x end
    end
  end
  return b
end

return P
