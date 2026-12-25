-- core/calculo.lua: traduce las barras especiales (docs/modelado.md §2) al modelo basico.
--   C.hace_falta(m) -> bool
--   C.traducir(m)   -> m si no hay nada que traducir; si no, un modelo nuevo (nodos compartidos;
--                      barras y nodos conservan su numero)
-- Barra "rigida": A e I de calculo = 1e4 x las mayores (en EA y EI) de las demas barras.
-- Barra "resorte" (k en kN/m): biarticulada con E·A = k·L, sin cargas de barra.
-- EI relativo (barra de marco con rel = true, EI = n): E = 1, I = n, EA = 1e4·EI/L².
-- El modelo traducido lleva mc.rel (todo en EI relativo: desplazamientos y giros ×1/EI) y
-- mc.error (mensaje) si no se puede calcular.
local C = {}

local sqrt, max = math.sqrt, math.max

C.FACTOR_RIGIDA = 1e4
C.FACTOR_AXIAL = 1e4

local function es_rel(b) return b.rel and b.tipo == "portico" and (b.EI or 0) > 0 end

function C.hace_falta(m)
  local barras = m.barras
  for e = 1, #barras do
    local b = barras[e]
    if b.tipo == "rigida" or b.tipo == "resorte" or es_rel(b) then return true end
  end
  return false
end

local function largo(m, b)
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  if not (a and c) then return 0 end
  return sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
end

local function copia(t)
  local c = {}
  for k, v in pairs(t) do c[k] = v end
  return c
end

local MEZCLA = "No mezcle barras con EI relativo y barras con E, A, I reales: ponga EI relativo en todas las "
  .. "de marco (las de cercha necesitan E·A real)"
local REAL = "Con EI relativo no se admiten asentamientos ni temperatura: use E, A, I reales"

function C.traducir(m)
  if not C.hace_falta(m) then return m end
  local barras = m.barras
  local nrel, nreal = 0, 0
  local EAmax, EImax = 0, 0
  for e = 1, #barras do
    local b = barras[e]
    if es_rel(b) then
      nrel = nrel + 1
      local L = largo(m, b)
      if L > 0 then EAmax = max(EAmax, C.FACTOR_AXIAL * b.EI / (L * L)) end
      EImax = max(EImax, b.EI)
    elseif b.tipo == "portico" or b.tipo == "cercha" then
      nreal = nreal + 1
      EAmax = max(EAmax, (b.E or 0) * (b.A or 0))
      if b.tipo == "portico" then EImax = max(EImax, (b.E or 0) * (b.I or 0)) end
    end
  end
  local mc = copia(m)
  mc.barras = {}
  local rel = nrel > 0
  if rel and nreal > 0 then mc.error = MEZCLA end
  for e = 1, #barras do
    local b = barras[e]
    local q = b
    if es_rel(b) then
      local L = largo(m, b)
      q = copia(b)
      q.E, q.I = 1, b.EI
      q.A = (L > 0) and C.FACTOR_AXIAL * b.EI / (L * L) or 1
      q.rel = nil
    elseif b.tipo == "resorte" then
      q = copia(b)
      q.tipo, q.resorte = "cercha", true
      q.E = rel and 1 or b.E
      q.A = (b.k or 0) * largo(m, b) / q.E
      q.rot_i, q.rot_j, q.cargas, q.rel = false, false, {}, nil
    elseif b.tipo == "rigida" then
      q = copia(b)
      -- con rotula en los dos extremos es una biela rigida (barra de cercha)
      q.tipo = (b.rot_i and b.rot_j) and "cercha" or "portico"
      q.rigida, q.rel = true, nil
      q.E = rel and 1 or b.E
      -- sin otras barras con que comparar, se usan las propias de la barra
      local EA = (EAmax > 0) and EAmax or (b.E * b.A)
      local EI = (EImax > 0) and EImax or (b.E * b.I)
      q.A, q.I = C.FACTOR_RIGIDA * EA / q.E, C.FACTOR_RIGIDA * EI / q.E
    end
    mc.barras[e] = q
  end
  if rel then
    mc.rel = true
    for i = 1, #m.nodos do
      local a = m.nodos[i].apoyo
      if a and ((a.ux and (a.dx or 0) ~= 0) or (a.uy and (a.dy or 0) ~= 0) or (a.rz and (a.drz or 0) ~= 0)) then
        mc.error = mc.error or REAL
      end
    end
    for e = 1, #barras do
      local cs = barras[e].cargas
      if cs and barras[e].tipo ~= "resorte" then
        for k = 1, #cs do
          if cs[k].t == "T" then mc.error = mc.error or REAL end
        end
      end
    end
  end
  return mc
end

return C
