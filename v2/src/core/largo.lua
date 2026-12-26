-- core/largo.lua: longitud y temperatura vigentes (las fija ui.unidades; por omision m y °C) y el
-- paso de un modelo de calculo (kN, m, °C) a esas unidades, para que la memoria opere en ellas.
--   u = unidad de longitud, f = unidades por metro, T = unidad de temperatura
--   M.modelo(mc) -> mc si no hay nada que convertir; si no, una copia en kN, u y T
--                   (con EI relativo, E e I se conservan: desplazamientos = valor/EI en kN y u)
local M = { u = "m", f = 1, T = "°C" }

local function copia(t)
  local c = {}
  for k, v in pairs(t) do c[k] = v end
  return c
end

local function por(t, k, s)
  if t[k] then t[k] = t[k] * s end
end

function M.modelo(mc)
  local f, g = M.f, M.T == "°F" and 1.8 or 1
  if f == 1 and g == 1 then return mc end
  local f2, rel = f * f, mc.rel
  local m = copia(mc)
  m.nodos, m.barras = {}, {}
  for i, n in ipairs(mc.nodos) do
    local q = copia(n)
    q.x, q.y = n.x * f, n.y * f
    if n.carga then
      q.carga = copia(n.carga)
      por(q.carga, "mz", f)
    end
    local a = n.apoyo
    if a then
      a = copia(a)
      por(a, "kx", 1 / f); por(a, "ky", 1 / f); por(a, "kr", f)
      por(a, "dx", f); por(a, "dy", f); por(a, "dn", f)
      q.apoyo = a
    end
    m.nodos[i] = q
  end
  for e, b in ipairs(mc.barras) do
    local q = copia(b)
    if rel then
      por(q, "A", 1 / f2)
    else
      por(q, "E", 1 / f2); por(q, "A", f2); por(q, "I", f2 * f2); por(q, "G", 1 / f2)
    end
    por(q, "h", f); por(q, "k", 1 / f)
    if q.cor then
      q.cor = copia(q.cor)
      por(q.cor, "G", 1 / f2)
    end
    q.cargas = {}
    for i, c in ipairs(b.cargas or {}) do
      local x = copia(c)
      por(x, "a", f); por(x, "b", f)
      if x.t == "w" then por(x, "w1", 1 / f); por(x, "w2", 1 / f)
      elseif x.t == "M" then por(x, "m", f)
      elseif x.t == "T" then
        por(x, "h", f)
        if x.err then x.err = x.err * f                  -- du = d/L ya es adimensional
        else
          por(x, "du", g); por(x, "dg", g)
          x.alfa = (x.alfa or 1.2e-5) / g
        end
      end
      q.cargas[i] = x
    end
    m.barras[e] = q
  end
  return m
end

return M
