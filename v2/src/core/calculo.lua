-- core/calculo.lua: traduce las barras especiales (docs/modelado.md §2) al modelo basico.
--   C.hace_falta(m) -> bool
--   C.traducir(m)   -> m si no hay nada que traducir; si no, un modelo nuevo (nodos compartidos;
--                      barras y nodos conservan su numero)
-- Barra "rigida": A e I de calculo = 1e4 x las mayores (en EA y EI) de las demas barras.
-- Barra "resorte" (k en kN/m): biarticulada con E·A = k·L, sin cargas de barra.
-- EI relativo (barra de marco con rel = true, EI = n): E = 1, I = n, EA = 1e4·EI/L².
-- Rodillo inclinado (apoyo.ang en grados: 0 = suelo, 90 = pared; apoyo.dn = asentamiento
-- perpendicular al plano, + segun la normal (-sen, cos)): biela biarticulada muy rigida segun la
-- normal, con su nodo base articulado, agregados AL FINAL. En 0 y 90 grados no hace falta biela.
--   mc.bielas = { {nodo, barra, base, nx, ny, ang} }, mc.nn0, mc.nb0 (nodos y barras del usuario)
--   C.vista(res, mc) -> resultados solo con lo del usuario (vista.full = res)
--   C.nombrar(msg, mc) -> msg sin nombrar la biela ni su nodo
-- Cargas ricas (§4): "Pi" {a, p, ang (grados desde X)}, "wp" {a, b, w1, w2, proy = "H"|"V"} (por metro
-- horizontal en GY o vertical en GX) y "err" {d} (barra d m mas larga). Se traducen a P, w y T; la
-- lista mc.origen = { {barra, k, c, desde, hasta} } dice de que carga del usuario sale cada basica.
--   C.basicas(c, L, cs, sn) -> lista de cargas basicas de una carga (la misma si ya es basica)
-- El modelo traducido lleva mc.rel (todo en EI relativo: desplazamientos y giros ×1/EI) y
-- mc.error (mensaje) si no se puede calcular.
-- Cortante (m.cortante): las barras de marco (no rigidas ni de EI relativo) reciben GAs = G·κ·A y
-- cor = {k, nu, G}; mc.hay_V lo dice. mc.sin_V = motivo si alguna no puede.
--   C.sin_cortante(mc) -> el mismo modelo de calculo sin GAs (para los metodos que no lo incluyen)
local CAT = require("core.catalogo")

local C = {}

local sqrt, max, abs = math.sqrt, math.max, math.abs
local sin, cos, rad = math.sin, math.cos, math.rad

C.FACTOR_RIGIDA = 1e4
C.FACTOR_AXIAL = 1e4
-- rigidez de la biela / rigidez maxima que puede oponer la estructura en el nodo segun la normal.
-- S.resolver no la suma a K (no pierde cifras); el tope lo ponen los metodos que si la arman.
C.FACTOR_BIELA = 4e7
C.LARGO_BIELA = 1

-- angulo en (-90, 90]
function C.angulo(a)
  a = a % 180
  if a > 90 then a = a - 180 end
  return a
end

local function es_rel(b) return b.rel and b.tipo == "portico" and (b.EI or 0) > 0 end

local RICAS = { Pi = true, wp = true, err = true }
C.RICAS = RICAS

local function tiene_ricas(b)
  local cs = b.cargas
  if cs then
    for k = 1, #cs do
      if RICAS[cs[k].t] then return true end
    end
  end
  return false
end

-- componentes (x, y) de una fuerza p a ang grados desde X, sin ruido de redondeo
function C.componentes(p, ang)
  local x, y = p * cos(rad(ang)), p * sin(rad(ang))
  local tol = 1e-12 * abs(p)
  if abs(x) <= tol then x = 0 end
  if abs(y) <= tol then y = 0 end
  return x, y
end

function C.basicas(q, L, cs, sn)
  if q.t == "Pi" then
    local x, y = C.componentes(q.p, q.ang)
    local t = {}
    if x ~= 0 then t[#t + 1] = { t = "P", a = q.a, p = x, dir = "GX" } end
    if y ~= 0 then t[#t + 1] = { t = "P", a = q.a, p = y, dir = "GY" } end
    return t
  elseif q.t == "wp" then
    -- metros de proyeccion por metro de barra
    local k, dir = abs(cs), "GY"
    if q.proy == "V" then k, dir = abs(sn), "GX" end
    if k <= 1e-9 then return {} end
    return { { t = "w", a = q.a, b = q.b, w1 = q.w1 * k, w2 = (q.w2 or q.w1) * k, dir = dir } }
  elseif q.t == "err" then
    -- deformacion impuesta eps = d/L, como una temperatura con alfa = 1
    return { { t = "T", du = q.d / L, dg = 0, alfa = 1, err = q.d } }
  end
  return { q }
end

function C.hace_falta(m)
  if m.cortante then return true end
  local barras = m.barras
  for e = 1, #barras do
    local b = barras[e]
    if b.tipo == "rigida" or b.tipo == "resorte" or es_rel(b) or tiene_ricas(b) then return true end
  end
  for i = 1, #m.nodos do
    local a = m.nodos[i].apoyo
    if a and a.ang then return true end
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

-- Cota superior de la rigidez de la estructura en el nodo i segun (nx,ny): bloque de traslacion
-- de la diagonal de K (la rigidez condensada nunca la supera). Las barras rigidas cuentan 2000x las demas
-- (no 1e4x): con mas, los metodos que arman K con la biela la ven singular.
local function rigidez_nodo(mc, i, nx, ny)
  local knn, traza = 0, 0
  for e = 1, #mc.barras do
    local b = mc.barras[e]
    local L = (b.ni == i or b.nj == i) and largo(mc, b) or 0
    if L > 0 then
      local p, q = mc.nodos[b.ni], mc.nodos[b.nj]
      local c, s = (q.x - p.x) / L, (q.y - p.y) / L
      local ka = (b.E or 0) * (b.A or 0) / L
      local kt = (b.tipo == "portico") and 12 * (b.E or 0) * (b.I or 0) / L ^ 3 or 0
      if b.rigida then ka, kt = ka * 2000 / C.FACTOR_RIGIDA, kt * 2000 / C.FACTOR_RIGIDA end
      local a = (c * nx + s * ny) ^ 2
      knn = knn + ka * a + kt * (1 - a)
      traza = traza + ka + kt
    end
  end
  local k = max(knn, 1e-3 * traza)
  return (k > 0) and k or 1
end

local function inclinados(m, mc)
  local nodos, hay = {}, false
  for i = 1, #m.nodos do
    nodos[i] = m.nodos[i]
    local a = nodos[i].apoyo
    if a and a.ang then hay = true end
  end
  if not hay then return end
  mc.nodos = nodos
  local nn0, nb0 = #m.nodos, #mc.barras
  local conectado = {}
  for e = 1, nb0 do
    local b = mc.barras[e]
    conectado[b.ni], conectado[b.nj] = true, true
  end
  local bielas = {}
  for i = 1, nn0 do
    local a = m.nodos[i].apoyo
    if a and a.ang then
      local ang, dn = C.angulo(a.ang), a.dn or 0
      local n = copia(m.nodos[i])
      nodos[i] = n
      if abs(ang) < 1e-9 then
        n.apoyo = { ux = false, uy = true, rz = false, dy = dn }
      elseif abs(ang - 90) < 1e-9 then
        n.apoyo = { ux = true, uy = false, rz = false, dx = -dn }
      else
        n.apoyo = nil
        -- sin barras no se agrega la biela: el nodo sigue suelto y el solver lo dice
        if conectado[i] then
          local nx, ny = -sin(rad(ang)), cos(rad(ang))
          local Lb = C.LARGO_BIELA
          local E = mc.rel and 1 or (mc.barras[1].E or 2e8)
          local k = C.FACTOR_BIELA * rigidez_nodo(mc, i, nx, ny)
          local base, e = #nodos + 1, #mc.barras + 1
          nodos[base] = { x = n.x - Lb * nx, y = n.y - Lb * ny,
            apoyo = { ux = true, uy = true, rz = false, dx = dn * nx, dy = dn * ny } }
          mc.barras[e] = { ni = base, nj = i, tipo = "cercha", E = E, A = k * Lb / E, I = 1e-4,
            rot_i = true, rot_j = true, cargas = {}, biela = true }
          bielas[#bielas + 1] = { nodo = i, barra = e, base = base, nx = nx, ny = ny, ang = ang }
        end
      end
    end
  end
  if #bielas > 0 then mc.bielas, mc.nn0, mc.nb0 = bielas, nn0, nb0 end
end

function C.sin_cortante(mc)
  local s = copia(mc)
  s.hay_V, s.barras = nil, {}
  for e, b in ipairs(mc.barras) do
    if b.GAs then
      local q = copia(b)
      q.GAs, q.cor = nil, nil
      s.barras[e] = q
    else
      s.barras[e] = b
    end
  end
  return s
end

-- Resultados sin las bielas: la reaccion del nodo base pasa al nodo del rodillo (rx, ry, R, ang)
function C.vista(res, mc)
  if not mc.bielas then return res end
  local v = copia(res)
  v.full = res
  v.d, v.barras, v.reac = {}, {}, {}
  for i = 1, mc.nn0 do v.d[i], v.reac[i] = res.d[i], res.reac[i] end
  for e = 1, mc.nb0 do v.barras[e] = res.barras[e] end
  for _, q in ipairs(mc.bielas) do
    local r = res.reac[q.base]
    if r then
      local R = r.rx * q.nx + r.ry * q.ny
      v.reac[q.nodo] = { rx = R * q.nx, ry = R * q.ny, mz = 0, R = R, ang = q.ang, nx = q.nx, ny = q.ny }
    end
  end
  return v
end

function C.nombrar(msg, mc)
  if not (mc.bielas and msg) then return msg end
  for _, q in ipairs(mc.bielas) do
    msg = msg:gsub("([Nn]odo) " .. q.base .. "%f[%D]", "%1 " .. q.nodo)
    msg = msg:gsub("([Bb]arra) " .. q.barra .. "%f[%D]", "rodillo del nodo " .. q.nodo)
  end
  return msg
end

local MEZCLA = "No mezcle barras con EI relativo y barras con E, A, I reales: ponga EI relativo en todas las "
  .. "de marco (las de cercha necesitan E·A real)"
local REAL = "Con EI relativo no se admiten asentamientos ni temperatura (ni error de fabricación): "
  .. "use E, A, I reales"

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
    if tiene_ricas(q) then
      if q == b then q = copia(b) end
      local L = largo(m, b)
      local p, z = m.nodos[b.ni], m.nodos[b.nj]
      local lista = {}
      mc.origen = mc.origen or {}
      for k = 1, #b.cargas do
        local c = b.cargas[k]
        local desde = #lista + 1
        if L > 0 or not RICAS[c.t] then
          for _, x in ipairs(C.basicas(c, L, (z.x - p.x) / L, (z.y - p.y) / L)) do lista[#lista + 1] = x end
        end
        if RICAS[c.t] then
          mc.origen[#mc.origen + 1] = { barra = e, k = k, c = c, desde = desde, hasta = #lista }
        end
      end
      q.cargas = lista
    end
    if m.cortante and q.tipo == "portico" and not q.rigida then
      if es_rel(b) then
        mc.sin_V = "EI relativo no tiene E ni A: sin cortante."
      else
        local cor = CAT.cortante_de(q)
        if q == b then q = copia(b) end
        q.cor, q.GAs = cor, cor.G * cor.k * q.A
        mc.hay_V = true
      end
    end
    mc.barras[e] = q
  end
  mc.rel = rel or nil
  inclinados(m, mc)
  if rel then
    mc.rel = true
    for i = 1, #m.nodos do
      local a = m.nodos[i].apoyo
      if a and ((a.ang and (a.dn or 0) ~= 0) or (a.ux and (a.dx or 0) ~= 0) or (a.uy and (a.dy or 0) ~= 0) or (a.rz and (a.drz or 0) ~= 0)) then
        mc.error = mc.error or REAL
      end
    end
    for e = 1, #barras do
      local cs = barras[e].cargas
      if cs and barras[e].tipo ~= "resorte" then
        for k = 1, #cs do
          if cs[k].t == "T" or cs[k].t == "err" then mc.error = mc.error or REAL end
        end
      end
    end
  end
  return mc
end

return C
