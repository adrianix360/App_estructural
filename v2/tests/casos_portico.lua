-- tests/casos_portico.lua: porticos rectangulares de prueba (metodos aproximados, docs §19-§22).
-- C.portico{ L = {vanos}, H = {pisos}, base = "emp"|"art"|{por eje}, w = n | function(piso, vano),
--            I = function(es_viga, piso, j), invertir = true, desorden = semilla } -> modelo
local C = {}
local E, A = 2e8, 0.01

function C.portico(op)
  local nv, np = #op.L, #op.H
  local x, y = { 0 }, { 0 }
  for j = 1, nv do x[j + 1] = x[j] + op.L[j] end
  for k = 1, np do y[k + 1] = y[k] + op.H[k] end
  local nodos, id = {}, {}
  for k = 0, np do
    id[k] = {}
    for i = 1, nv + 1 do
      local n = { x = x[i], y = y[k + 1] }
      if k == 0 then
        local b = type(op.base) == "table" and op.base[i] or op.base or "emp"
        n.apoyo = b == "emp" and { ux = true, uy = true, rz = true } or { ux = true, uy = true }
      end
      nodos[#nodos + 1] = n
      id[k][i] = #nodos
    end
  end
  local barras = {}
  local function barra(a, b, viga, k, j)
    local I = op.I and op.I(viga, k, j) or 1e-4
    barras[#barras + 1] = { ni = a, nj = b, E = E, A = A, I = I, cargas = {} }
    return barras[#barras]
  end
  for k = 1, np do
    for i = 1, nv + 1 do barra(id[k - 1][i], id[k][i], false, k, i) end
    for j = 1, nv do
      local b = barra(id[k][j], id[k][j + 1], true, k, j)
      local w = op.w or 10
      if type(w) == "function" then w = w(k, j) end
      if w ~= 0 then b.cargas[1] = { t = "w", a = 0, b = op.L[j], w1 = -w, w2 = -w, dir = "GY" } end
    end
  end
  if op.invertir then
    -- cada dos barras, al reves (la carga "GY" no cambia de sentido)
    for e = 1, #barras, 2 do barras[e].ni, barras[e].nj = barras[e].nj, barras[e].ni end
  end
  if op.desorden then
    local s = op.desorden
    local function azar(n) s = (s * 75 + 74) % 65537; return s % n + 1 end
    local pos = {}
    for i = 1, #nodos do pos[i] = i end
    for i = #nodos, 2, -1 do local j = azar(i); pos[i], pos[j] = pos[j], pos[i] end
    local nuevos = {}
    for i, n in ipairs(nodos) do nuevos[pos[i]] = n end
    nodos = nuevos
    for _, b in ipairs(barras) do b.ni, b.nj = pos[b.ni], pos[b.nj] end
    for i = #barras, 2, -1 do local j = azar(i); barras[i], barras[j] = barras[j], barras[i] end
  end
  return { nodos = nodos, barras = barras }
end

local function variado(viga, k, j) return (viga and 2e-4 or 1e-4) * (1 + 0.3 * k + 0.17 * j) end

C.orden = { "1x1", "2x1", "2x2", "3x3", "6x2", "distintos", "bases mixtas", "invertidas y desorden" }
C.casos = {
  ["1x1"] = C.portico{ L = { 6 }, H = { 4 } },
  ["2x1"] = C.portico{ L = { 5, 7 }, H = { 3.5 }, base = "art", I = variado },
  ["2x2"] = C.portico{ L = { 5, 6 }, H = { 3.5, 3 }, I = variado },
  ["3x3"] = C.portico{ L = { 6, 6, 6 }, H = { 3, 3, 3 } },
  ["6x2"] = C.portico{ L = { 4, 5, 6, 4, 5, 6 }, H = { 4, 3 }, I = variado },
  ["distintos"] = C.portico{ L = { 3, 8, 4.5 }, H = { 5, 2.8, 3.2, 3 }, I = variado,
    w = function(k, j) return (k == 2 and j == 2) and 0 or 4 + 3 * k + j end },
  ["bases mixtas"] = C.portico{ L = { 6, 4, 5 }, H = { 4, 3 }, base = { "emp", "art", "art", "emp" }, I = variado },
  ["invertidas y desorden"] = C.portico{ L = { 5, 7, 4 }, H = { 4, 3, 3 }, base = { "art", "emp", "emp", "art" },
    I = variado, invertir = true, desorden = 12345, w = function(k, j) return 5 + k * j end },
}

return C
