-- ui/modelo_ed.lua - Edicion del modelo estructural (formato de docs/arquitectura.md §4).
-- Operaciones puras sobre un modelo `m` + estado de la sesion: ED.m (modelo actual),
-- pila de deshacer/rehacer (instantaneas, max 30), propiedades globales y biblioteca.
-- Unidades internas: kN, m (E en kN/m2, A en m2, I en m4). Ver ED.GPA, ED.CM2, ED.CM4.
-- Las funciones que pueden fallar devuelven nil, "mensaje en espanol".
local CALC = require("core.calculo")
local VAR = require("core.variable")

local U = require("ui.unidades")
local ED = {}

local floor, abs, sqrt = math.floor, math.abs, math.sqrt

local TOL = 1e-6
ED.MAXCOORD = 10000
ED.MAX_UNDO = 30
ED.MAX_BIB = 10

-- Factores de conversion de la UI a unidades internas
ED.GPA = 1e6      -- 1 GPa = 1e6 kN/m2
ED.CM2 = 1e-4     -- 1 cm2 = 1e-4 m2
ED.CM4 = 1e-8     -- 1 cm4 = 1e-8 m4

ED.PROPS_DEFECTO = { E = 200 * 1e6, A = 100 * 1e-4, I = 10000 * 1e-8, tipo = "portico" }
ED.props = { E = ED.PROPS_DEFECTO.E, A = ED.PROPS_DEFECTO.A, I = ED.PROPS_DEFECTO.I, tipo = "portico" }

ED.on_cambio = nil     -- callback tras cualquier cambio del modelo (lo fija la UI)

-- ------------------------------------------------------------ utilidades
function ED.copiar(v)
  if type(v) ~= "table" then return v end
  local c = {}
  for k, x in pairs(v) do c[k] = ED.copiar(x) end
  return c
end

-- Numero corto: hasta `dec` decimales sin ceros finales ("2.5", "10", "-0.25")
function ED.fmt(v, dec)
  local s = string.format("%." .. (dec or 2) .. "f", v)
  if s:find(".", 1, true) then
    s = s:gsub("0+$", "")
    s = s:gsub("%.$", "")
  end
  if s == "-0" then s = "0" end
  return s
end

function ED.nuevo()
  return { ver = 1, nodos = {}, barras = {} }
end

function ED.resumen(m)
  return #m.nodos, #m.barras
end

local function num(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

-- ------------------------------------------------------------- grilla X Y
-- m.grilla = { x = {posiciones}, y = {posiciones}, x0, y0 } (m, crecientes). Solo dibujo y snap.
ED.MAX_EJES = 21
local EJE_X, EJE_Y = {}, {}
for i = 1, ED.MAX_EJES do EJE_X[i], EJE_Y[i] = string.char(64 + i), tostring(i) end
function ED.eje_x(i) return EJE_X[i] end
function ED.eje_y(j) return EJE_Y[j] end

local function posiciones(o, sep)
  local t = { o }
  for i = 1, #sep do
    if not (num(sep[i]) and sep[i] > 0) then return nil end
    t[i + 1] = floor((t[i] + sep[i]) * 1e6 + 0.5) / 1e6
  end
  return t
end

local function ejes_validos(t)
  if type(t) ~= "table" or #t < 1 or #t > ED.MAX_EJES then return false end
  for i = 1, #t do
    if not num(t[i]) or abs(t[i]) > ED.MAXCOORD or (i > 1 and t[i] <= t[i - 1]) then return false end
  end
  return true
end

-- sx, sy = listas de separaciones; (x0, y0) = posicion del eje A y del eje 1
function ED.set_grilla(m, sx, sy, x0, y0)
  if not (num(x0) and num(y0)) then return nil, "Origen no válido" end
  local x, y = posiciones(x0, sx), posiciones(y0, sy)
  if not (x and y) then return nil, "Las separaciones deben ser positivas" end
  if not (ejes_validos(x) and ejes_validos(y)) then return nil, "Grilla fuera de rango (máx. " .. U.len(ED.MAXCOORD, 8) .. " " .. U.lu .. ")" end
  m.grilla = { x = x, y = y, x0 = x0, y0 = y0 }
  return true
end

function ED.quitar_grilla(m)
  if not m.grilla then return nil, "El modelo no tiene grilla" end
  m.grilla = nil
  return true
end

-- ------------------------------------------------------------------ nodos
function ED.nodo_cerca(m, x, y, tol)
  tol = tol or TOL
  local best, bd = nil, tol * tol
  for i = 1, #m.nodos do
    local n = m.nodos[i]
    local d = (n.x - x) ^ 2 + (n.y - y) ^ 2
    if d <= bd then best, bd = i, d end
  end
  return best
end

-- Devuelve indice, creado. Si ya hay un nodo en (x,y) devuelve ese (creado=false).
function ED.agregar_nodo(m, x, y)
  if not (num(x) and num(y)) then return nil, "Coordenadas no validas" end
  if abs(x) > ED.MAXCOORD or abs(y) > ED.MAXCOORD then
    return nil, "Coordenada fuera de rango (max " .. U.len(ED.MAXCOORD, 8) .. " " .. U.lu .. ")"
  end
  local i = ED.nodo_cerca(m, x, y, TOL)
  if i then return i, false end
  m.nodos[#m.nodos + 1] = { x = x, y = y }
  return #m.nodos, true
end

function ED.mover_nodo(m, i, x, y)
  local n = m.nodos[i]
  if not n then return nil, "El nodo no existe" end
  if not (num(x) and num(y)) then return nil, "Coordenadas no validas" end
  if abs(x) > ED.MAXCOORD or abs(y) > ED.MAXCOORD then
    return nil, "Coordenada fuera de rango (max " .. U.len(ED.MAXCOORD, 8) .. " " .. U.lu .. ")"
  end
  local j = ED.nodo_cerca(m, x, y, TOL)
  if j and j ~= i then return nil, "Ya existe un nodo en esa posicion" end
  n.x, n.y = x, y
  return true
end

function ED.borrar_nodo(m, i)
  if not m.nodos[i] then return nil, "El nodo no existe" end
  for e = #m.barras, 1, -1 do
    local b = m.barras[e]
    if b.ni == i or b.nj == i then table.remove(m.barras, e) end
  end
  table.remove(m.nodos, i)
  for e = 1, #m.barras do
    local b = m.barras[e]
    if b.ni > i then b.ni = b.ni - 1 end
    if b.nj > i then b.nj = b.nj - 1 end
  end
  return true
end

-- ----------------------------------------------------------------- barras
function ED.barra_existe(m, i, j)
  for e = 1, #m.barras do
    local b = m.barras[e]
    if (b.ni == i and b.nj == j) or (b.ni == j and b.nj == i) then return e end
  end
  return nil
end

function ED.longitud(m, e)
  local b = m.barras[e]
  local a, c = m.nodos[b.ni], m.nodos[b.nj]
  return sqrt((c.x - a.x) ^ 2 + (c.y - a.y) ^ 2)
end

function ED.agregar_barra(m, i, j, props)
  if not (m.nodos[i] and m.nodos[j]) then return nil, "Selecciona dos nodos existentes" end
  if i == j then return nil, "Selecciona dos nodos distintos" end
  if ED.barra_existe(m, i, j) then return nil, "La barra ya existe" end
  local p = props or ED.props
  m.barras[#m.barras + 1] = {
    ni = i, nj = j, tipo = p.tipo or "portico",
    E = p.E or ED.props.E, A = p.A or ED.props.A, I = p.I or ED.props.I,
    rot_i = false, rot_j = false, cargas = {},
    rel = p.rel, EI = p.EI, sec = p.sec, h = p.h, mat = p.mat,
    ks = p.ks, kappa = p.kappa, nu = p.nu, G = p.G,
  }
  return #m.barras
end

function ED.borrar_barra(m, e)
  if not m.barras[e] then return nil, "La barra no existe" end
  table.remove(m.barras, e)
  return true
end

-- Tras mover/editar nodos: recorta las cargas que quedaron fuera de la barra
function ED.ajustar_cargas(m, e)
  local b = m.barras[e]
  if not b then return false end
  local L = ED.longitud(m, e)
  local cambio = false
  for k = #b.cargas, 1, -1 do
    local c = b.cargas[k]
    if c.t == "T" or c.t == "err" then
      -- temperatura y error de fabricacion afectan a toda la barra: no tienen posicion
    elseif c.t == "w" or c.t == "wp" or c.t == "m" then
      local a, bb = c.a, c.b
      if c.a > L then c.a = L end
      if c.b > L then c.b = L end
      if c.b - c.a < 1e-9 then table.remove(b.cargas, k); cambio = true
      elseif a ~= c.a or bb ~= c.b then cambio = true end
    else
      if c.a > L then c.a = L; cambio = true end
    end
  end
  return cambio
end

function ED.ajustar_todas(m)
  local n = 0
  for e = 1, #m.barras do
    if ED.ajustar_cargas(m, e) then n = n + 1 end
  end
  return n
end

ED.MSG_RESORTE = "La barra resorte no admite cargas de barra"

-- ------------------------------------------------- modelo de calculo
-- ED.calculo(m): el modelo basico que reciben el solver, los metodos y los diagramas (la misma m
-- si no hay barras especiales). Se guarda hasta el siguiente cambio (ED.cambio).
ED.rev = 0
local ult_m, ult_rev, ult_r
function ED.calculo(m)
  m = m or ED.m
  if not CALC.hace_falta(m) then return m end
  if m ~= ult_m or ED.rev ~= ult_rev then
    ult_m, ult_rev, ult_r = m, ED.rev, CALC.traducir(m)
  end
  return ult_r
end

-- Modelo de calculo sin cortante (metodos que no lo incluyen)
local sv_de, sv_r
function ED.calculo_sv(m)
  local mc = ED.calculo(m)
  if not mc.hay_V then return mc end
  if mc ~= sv_de then sv_de, sv_r = mc, CALC.sin_cortante(mc) end
  return sv_r
end

local DIRS = { GY = true, GX = true, L = true, LX = true }

-- Valida una carga de barra; devuelve true o nil, msg
function ED.validar_carga(m, e, c)
  local b = m.barras[e]
  if not b then return nil, "La barra no existe" end
  if b.tipo == "resorte" then return nil, ED.MSG_RESORTE end
  local L = ED.longitud(m, e)
  local Ls = ED.fmt(L * U.factor("long"), 2)
  if c.t == "P" then
    if not (num(c.a) and num(c.p)) then return nil, "Valores no validos" end
    if c.a < -1e-9 or c.a > L + 1e-9 then return nil, "La posicion debe estar entre 0 y " .. Ls .. " " .. U.lu end
    if c.p == 0 then return nil, "La carga no puede ser cero" end
    if not DIRS[c.dir] then return nil, "Direccion no valida" end
  elseif c.t == "M" then
    if not (num(c.a) and num(c.m)) then return nil, "Valores no validos" end
    if c.a < -1e-9 or c.a > L + 1e-9 then return nil, "La posicion debe estar entre 0 y " .. Ls .. " " .. U.lu end
    if c.m == 0 then return nil, "El momento no puede ser cero" end
  elseif c.t == "Pi" then
    if not (num(c.a) and num(c.p) and num(c.ang)) then return nil, "Valores no validos" end
    if c.a < -1e-9 or c.a > L + 1e-9 then return nil, "La posicion debe estar entre 0 y " .. Ls .. " " .. U.lu end
    if c.p == 0 then return nil, "La carga no puede ser cero" end
    if c.ang < -360 or c.ang > 360 then return nil, "Ángulo entre -360 y 360" end
  elseif c.t == "m" then
    if not (num(c.a) and num(c.b) and num(c.m)) then return nil, "Valores no validos" end
    if c.a < -1e-9 or c.b > L + 1e-9 then return nil, "El tramo debe estar entre 0 y " .. Ls .. " " .. U.lu end
    if c.b - c.a < 1e-6 then return nil, "El tramo debe tener b mayor que a" end
    if c.m == 0 then return nil, "El momento no puede ser cero" end
  elseif c.t == "err" then
    if not num(c.d) then return nil, "Valores no validos" end
    if c.d == 0 then return nil, "El error δ no puede ser cero" end
    if abs(c.d) > 0.1 * L then return nil, "δ demasiado grande para esta barra" end
  elseif c.t == "w" or c.t == "wp" then
    if not (num(c.a) and num(c.b) and num(c.w1) and num(c.w2)) then return nil, "Valores no validos" end
    if c.a < -1e-9 or c.b > L + 1e-9 then return nil, "El tramo debe estar entre 0 y " .. Ls .. " " .. U.lu end
    if c.b - c.a < 1e-6 then return nil, "El tramo debe tener b mayor que a" end
    if c.w1 == 0 and c.w2 == 0 then return nil, "La carga no puede ser cero" end
    if c.t == "wp" then
      if c.proy ~= "H" and c.proy ~= "V" then return nil, "Proyección no válida" end
    elseif not DIRS[c.dir] then return nil, "Direccion no valida" end
  elseif c.t == "T" then
    if not (num(c.du) and num(c.dg)) then return nil, "Valores no validos" end
    if c.alfa ~= nil and not (num(c.alfa) and c.alfa > 0) then return nil, "alfa debe ser mayor que 0" end
    if c.du == 0 and c.dg == 0 then return nil, "La variacion de temperatura no puede ser cero" end
    if c.dg ~= 0 and not (num(c.h) and c.h > 0) then
      return nil, "Con gradiente (dg) el canto h debe ser mayor que 0"
    end
  else
    return nil, "Tipo de carga desconocido"
  end
  return true
end

-- Al escribir la carga: ademas, la proyeccion no puede ser nula. No se exige al abrir un modelo
-- (al mover un nodo la barra puede quedar vertical u horizontal y la carga vale cero)
local function validar_nueva(m, e, c)
  local ok, msg = ED.validar_carga(m, e, c)
  if ok and c.t == "wp" then
    local b = m.barras[e]
    local p, q, L = m.nodos[b.ni], m.nodos[b.nj], ED.longitud(m, e)
    local d = abs(c.proy == "H" and (q.x - p.x) or (q.y - p.y))
    if d <= 1e-9 * L then
      return nil, c.proy == "H" and "Barra vertical: sin proyección horizontal"
        or "Barra horizontal: sin proyección vertical"
    end
  end
  return ok, msg
end

function ED.agregar_carga_barra(m, e, c)
  local ok, msg = validar_nueva(m, e, c)
  if not ok then return nil, msg end
  local b = m.barras[e]
  if c.a and c.a < 0 then c.a = 0 end
  b.cargas[#b.cargas + 1] = c
  return true
end

-- Sustituye la carga k de la barra e (validada); la original queda intacta si falla
function ED.reemplazar_carga_barra(m, e, k, c)
  local b = m.barras[e]
  if not (b and b.cargas[k]) then return nil, "La carga ya no existe" end
  local ok, msg = validar_nueva(m, e, c)
  if not ok then return nil, msg end
  if c.a and c.a < 0 then c.a = 0 end
  b.cargas[k] = c
  return true
end

function ED.borrar_carga_barra(m, e, k)
  local b = m.barras[e]
  if not (b and b.cargas[k]) then return nil, "La carga ya no existe" end
  table.remove(b.cargas, k)
  return true
end

-- Divide la barra e en el punto a (m desde el nodo i) creando un nodo. La primera mitad conserva el
-- indice e y la rotula i; la segunda (barra nueva, al final) conserva la rotula j. Cargas: P y M van al
-- tramo que las contiene (si caen justo en el corte pasan al nodo nuevo como carga nodal; igual Pi);
-- w, wp y m se recortan (w y wp interpolan w1/w2); el error de fabricacion se reparte segun el largo;
-- T se copia a ambas. Una barra "cercha" pasa a "portico" con extremos articulados (equivalente); sin
-- cargas en el vano conserva "cercha" en ambas mitades.
-- Devuelve nodo_nuevo, barra_nueva | nil, msg.
local MINSEG, EPSA = 1e-3, 1e-6
function ED.dividir_barra(m, e, a)
  local b = m.barras[e]
  if not b then return nil, "La barra no existe" end
  if not num(a) then return nil, "Posicion no valida" end
  local L = ED.longitud(m, e)
  if a < MINSEG or a > L - MINSEG then return nil, "Demasiado cerca de un nodo: usa el nodo existente" end
  local na, nb = m.nodos[b.ni], m.nodos[b.nj]
  local f = a / L
  local x, y = na.x + (nb.x - na.x) * f, na.y + (nb.y - na.y) * f
  if ED.nodo_cerca(m, x, y, TOL) then return nil, "Ya hay un nodo en ese punto" end
  local cb, sb = (nb.x - na.x) / L, (nb.y - na.y) / L
  local cargas0 = b.cargas
  m.nodos[#m.nodos + 1] = { x = x, y = y }
  local nn = #m.nodos
  local nuevo = ED.copiar(b)
  local c1, c2 = {}, {}
  local fx, fy, mz = 0, 0, 0
  for k = 1, #b.cargas do
    local c = b.cargas[k]
    if c.t == "P" or c.t == "M" or c.t == "Pi" then
      if abs(c.a - a) <= EPSA then
        if c.t == "M" then mz = mz + c.m
        elseif c.t == "Pi" then
          local x, y = CALC.componentes(c.p, c.ang)
          fx, fy = fx + x, fy + y
        elseif c.dir == "GX" then fx = fx + c.p
        elseif c.dir == "L" then fx = fx - sb * c.p; fy = fy + cb * c.p
        elseif c.dir == "LX" then fx = fx + cb * c.p; fy = fy + sb * c.p
        else fy = fy + c.p end
      elseif c.a < a then c1[#c1 + 1] = ED.copiar(c)
      else
        local q = ED.copiar(c); q.a = c.a - a; c2[#c2 + 1] = q
      end
    elseif c.t == "err" then      -- el error se reparte en proporcion al largo (misma deformacion)
      local q1, q2 = ED.copiar(c), ED.copiar(c)
      q1.d, q2.d = c.d * a / L, c.d * (L - a) / L
      c1[#c1 + 1] = q1
      c2[#c2 + 1] = q2
    elseif c.t == "w" or c.t == "wp" or c.t == "m" then
      if c.b <= a + 1e-9 then c1[#c1 + 1] = ED.copiar(c)
      elseif c.a >= a - 1e-9 then
        local q = ED.copiar(c); q.a, q.b = c.a - a, c.b - a; c2[#c2 + 1] = q
      else
        local q1 = ED.copiar(c); q1.b = a
        local q2 = ED.copiar(c); q2.a, q2.b = 0, c.b - a
        if c.t ~= "m" then
          local ws = c.w1 + (c.w2 - c.w1) * (a - c.a) / (c.b - c.a)
          q1.w2, q2.w1 = ws, ws
        end
        if q1.b - q1.a > 1e-6 then c1[#c1 + 1] = q1 end
        if q2.b - q2.a > 1e-6 then c2[#c2 + 1] = q2 end
      end
    else
      c1[#c1 + 1] = ED.copiar(c)
      c2[#c2 + 1] = ED.copiar(c)
    end
  end
  if fx ~= 0 or fy ~= 0 or mz ~= 0 then
    local nd = m.nodos[nn]
    nd.carga = { fx = fx, fy = fy, mz = mz }
  end
  nuevo.ni, nuevo.nj = nn, b.nj
  nuevo.rot_i, nuevo.rot_j = false, b.rot_j and true or false
  nuevo.cargas = c2
  b.nj, b.rot_j, b.cargas = nn, false, c1
  if b.tipo == "resorte" then      -- dos resortes en serie que equivalen al original
    nuevo.k, b.k = b.k * L / (L - a), b.k * L / a
  end
  if b.tipo == "cercha" then
    -- sin cargas P/M/w sigue siendo cercha en ambas mitades (dos barras colineales sin una tercera
    -- en el nodo nuevo son un mecanismo hasta conectarlo: el clasificador lo avisa). Con cargas en el
    -- vano pasa a portico con extremos articulados (equivalente y estable)
    local con_cargas = false
    for k = 1, #cargas0 do
      local t = cargas0[k].t
      if t ~= "T" and t ~= "err" then con_cargas = true end
    end
    if con_cargas then
      b.tipo, nuevo.tipo = "portico", "portico"
      b.rot_i, nuevo.rot_j = true, true
    end
  end
  m.barras[#m.barras + 1] = nuevo
  return nn, #m.barras
end

-- ------------------------------------------------------- seccion variable
-- Motivo por el que la barra no admite seccion variable, o nil. directa = solo inercias.
function ED.motivo_variable(b, directa)
  if not b then return "La barra no existe" end
  if b.tipo == "resorte" then return "La barra resorte no tiene sección" end
  if b.tipo == "rigida" then return "La barra rígida no se deforma: no aplica" end
  if b.tipo == "cercha" then return "Cercha: solo axial. Pásela a marco con rótulas" end
  if b.rel and not directa then return "EI relativo: use «Solo inercias»" end
  return nil
end

-- Divide la barra e en d.n barras prismaticas (core/variable.lua). d.sec = "directa": hi, hj, hc son
-- inercias (multiplos de EI si la barra es de EI relativo) y A no cambia. La barra e queda en el
-- tramo del nodo i; los demas tramos y los nodos nuevos van al final, en orden de i a j. Cada tramo
-- se llama "k/n nombre". Devuelve { barras, nodos } | nil, msg (sin tocar el modelo).
function ED.seccion_variable(m, e, d)
  local b = m.barras[e]
  local directa = d.sec == "directa"
  local msg = ED.motivo_variable(b, directa)
  if msg then return nil, msg end
  local L = ED.longitud(m, e)
  local ok, err = VAR.validar(d, L)
  if not ok then return nil, err end
  local tramos = VAR.tramos(d, L)
  local na, nb = m.nodos[b.ni], m.nodos[b.nj]
  for k = 1, #tramos do
    if tramos[k].b - tramos[k].a < VAR.MINSEG then return nil, "Tramos demasiado cortos: menos tramos" end
    if k > 1 then
      local f = tramos[k].a / L
      local i = ED.nodo_cerca(m, na.x + (nb.x - na.x) * f, na.y + (nb.y - na.y) * f, TOL)
      if i then return nil, "El nodo " .. i .. " está sobre la barra" end
    end
  end
  local barras, nodos, cur = { e }, {}, e
  for k = 2, #tramos do
    local nn, nueva = ED.dividir_barra(m, cur, tramos[k].a - tramos[k - 1].a)
    if not nn then return nil, nueva end
    nodos[#nodos + 1], barras[k], cur = nn, nueva, nueva
  end
  for k = 1, #tramos do
    local q, t = m.barras[barras[k]], tramos[k]
    if q.rel then q.EI = t.I else q.I = t.I end
    if directa then q.h = nil else q.A, q.h, q.ks = t.A, t.h, t.ks end
    q.sec = k .. "/" .. #tramos .. " " .. (d.nombre or "Var")
    if not directa then      -- el gradiente termico usa el canto de cada tramo
      for _, c in ipairs(q.cargas) do
        if c.t == "T" and c.dg ~= 0 then c.h = t.h end
      end
    end
  end
  return { barras = barras, nodos = nodos }
end

-- ------------------------------------------------- marco / cercha (v1.1)
-- Barra rigida o resorte: los cambios globales de tipo no la tocan
function ED.especial(b) return b.tipo == "rigida" or b.tipo == "resorte" end

-- Fija el tipo de TODAS las barras del modelo m. "cercha" ya implica extremos articulados; "portico"
-- (marco) deja nudos rigidos (sin rotulas). Devuelve cuantas barras cambiaron.
function ED.convertir_todo(m, tipo)
  tipo = (tipo == "cercha") and "cercha" or "portico"
  local n = 0
  for e = 1, #m.barras do
    local b = m.barras[e]
    if not ED.especial(b) then
      if b.tipo ~= tipo or b.rot_i or b.rot_j then n = n + 1 end
      b.tipo = tipo
      b.rot_i, b.rot_j = false, false
    end
  end
  return n
end

-- Cambia el modo de dibujo (tipo de las barras nuevas): "portico" (marco) | "cercha"
function ED.set_tipo(tipo)
  ED.props.tipo = (tipo == "cercha") and "cercha" or "portico"
  return ED.props.tipo
end

-- true si el modelo parece una cercha dibujada como marco: todas las barras son porticos sin rotulas,
-- sin cargas en barra, sin momento nodal, sin apoyo que restrinja el giro, >= 3 barras, y la copia
-- convertida a cercha no es inestable
function ED.parece_cercha(m)
  if #m.barras < 3 then return false end
  for e = 1, #m.barras do
    local b = m.barras[e]
    if b.tipo ~= "portico" or b.rot_i or b.rot_j or #b.cargas > 0 then return false end
  end
  for i = 1, #m.nodos do
    local n = m.nodos[i]
    if n.carga and n.carga.mz and n.carga.mz ~= 0 then return false end
    local a = n.apoyo
    if a and (a.rz or (a.kr or 0) > 0) then return false end
  end
  local ok, S = pcall(require, "core.solver")
  if not ok or type(S) ~= "table" then return false end
  local c = ED.copiar(m)
  ED.convertir_todo(c, "cercha")
  local ok2, cl = pcall(S.clasificar, CALC.traducir(c))
  return ok2 and type(cl) == "table" and cl.tipo ~= "inestable"
end

-- ------------------------------------------------------------- propiedades
-- Copia de `p` (props globales o datos del catalogo) a la barra los campos de seccion y EI relativo
function ED.aplicar_props(b, p)
  b.E, b.A, b.I = p.E, p.A, p.I
  b.rel, b.EI, b.sec, b.h, b.mat = p.rel, p.EI, p.sec, p.h, p.mat
  b.ks, b.kappa, b.nu, b.G = p.ks, p.kappa, p.nu, p.G
end

-- ---------------------------------------------- deformacion por cortante
-- Opcion del modelo (Timoshenko). Apagada: m.cortante = nil.
function ED.set_cortante(m, si)
  m.cortante = si and true or nil
  return true
end

-- Datos de la barra: 0 o nil = automatico
function ED.set_datos_cortante(b, kappa, nu, G)
  kappa, nu, G = kappa or 0, nu or 0, G or 0
  if not (num(kappa) and num(nu) and num(G)) then return nil, "Valores no validos" end
  if kappa < 0 or kappa > 1 then return nil, "κ debe estar entre 0 y 1" end
  if nu < 0 or nu > 0.5 then return nil, "ν debe estar entre 0 y 0.5" end
  if G < 0 then return nil, "G no puede ser negativo" end
  b.kappa = kappa > 0 and kappa or nil
  b.nu = nu > 0 and nu or nil
  b.G = G > 0 and G or nil
  return true
end

-- ----------------------------------------------------------------- apoyos
function ED.apoyo_nuevo(tipo)
  local a = { ux = false, uy = false, rz = false, kx = 0, ky = 0, kr = 0, dx = 0, dy = 0, drz = 0 }
  if tipo == "articulado" then a.ux, a.uy = true, true
  elseif tipo == "rodilloX" then a.uy = true            -- libre en X, restringe Y
  elseif tipo == "rodilloY" then a.ux = true            -- libre en Y, restringe X
  elseif tipo == "empotrado" then a.ux, a.uy, a.rz = true, true, true
  elseif tipo == "guiaX" then a.uy, a.rz = true, true   -- guia horizontal: permite ux
  elseif tipo == "guiaY" then a.ux, a.rz = true, true   -- guia vertical (en pared): permite uy
  end
  return a
end

ED.angulo_plano = CALC.angulo

-- Rodillo cuyo plano forma `ang` grados con la horizontal. 0 = rodillo normal, 90 = en pared.
function ED.set_rodillo_inclinado(m, i, ang)
  local n = m.nodos[i]
  if not n then return nil, "El nodo no existe" end
  if not num(ang) or ang < -360 or ang > 360 then return nil, "Ángulo no válido" end
  ang = CALC.angulo(ang)
  if abs(ang) < 1e-9 then n.apoyo = ED.apoyo_nuevo("rodilloX")
  elseif abs(ang - 90) < 1e-9 then n.apoyo = ED.apoyo_nuevo("rodilloY")
  else
    local a = ED.apoyo_nuevo("libre")
    a.ang, a.dn = ang, 0
    n.apoyo = a
  end
  return true
end

-- Asentamiento del rodillo inclinado, perpendicular a su plano (m)
function ED.set_asentamiento_inclinado(m, i, dn)
  local n = m.nodos[i]
  if not (n and n.apoyo and n.apoyo.ang) then return nil, "El nodo no tiene rodillo inclinado" end
  if not num(dn) then return nil, "Valores no validos" end
  n.apoyo.dn = dn
  return true
end

-- "libre" | "articulado" | "rodilloX" | "rodilloY" | "empotrado" | "guiaX" | "guiaY" | "inclinado"
-- | "resorte" | "otro"
function ED.apoyo_tipo(a)
  if not a then return "libre" end
  if a.ang then return "inclinado" end
  local resorte = (a.kx or 0) > 0 or (a.ky or 0) > 0 or (a.kr or 0) > 0
  local ux, uy, rz = a.ux and true or false, a.uy and true or false, a.rz and true or false
  if resorte then
    if not (ux or uy or rz) then return "resorte" end
    return "otro"
  end
  if ux and uy and rz then return "empotrado" end
  if ux and uy and not rz then return "articulado" end
  if uy and not ux and not rz then return "rodilloX" end
  if ux and not uy and not rz then return "rodilloY" end
  if uy and rz and not ux then return "guiaX" end
  if ux and rz and not uy then return "guiaY" end
  if ux or uy or rz then return "otro" end
  return "libre"
end

function ED.set_apoyo_tipo(m, i, tipo)
  local n = m.nodos[i]
  if not n then return nil, "El nodo no existe" end
  if tipo == "libre" then n.apoyo = nil else n.apoyo = ED.apoyo_nuevo(tipo) end
  return true
end

function ED.set_resorte(m, i, kx, ky, kr)
  local n = m.nodos[i]
  if not n then return nil, "El nodo no existe" end
  if not (num(kx) and num(ky) and num(kr)) or kx < 0 or ky < 0 or kr < 0 then
    return nil, "Las rigideces deben ser numeros >= 0"
  end
  if kx == 0 and ky == 0 and kr == 0 then
    return nil, "Ingresa al menos una rigidez mayor que 0"
  end
  local a = ED.apoyo_nuevo("libre")
  a.kx, a.ky, a.kr = kx, ky, kr
  n.apoyo = a
  return true
end

function ED.set_asentamiento(m, i, dx, dy, drz)
  local n = m.nodos[i]
  if not n or not n.apoyo then return nil, "Primero asigna un apoyo a este nodo" end
  if not (num(dx) and num(dy) and num(drz)) then return nil, "Valores no validos" end
  n.apoyo.dx, n.apoyo.dy, n.apoyo.drz = dx, dy, drz
  return true
end

function ED.set_carga_nodo(m, i, fx, fy, mz)
  local n = m.nodos[i]
  if not n then return nil, "El nodo no existe" end
  if not (num(fx) and num(fy) and num(mz)) then return nil, "Valores no validos" end
  if fx == 0 and fy == 0 and mz == 0 then n.carga = nil
  else
    local c, v = { fx = fx, fy = fy, mz = mz }, n.carga
    -- si no cambian Fx ni Fy, se conserva como se escribio (P y angulo)
    if v and v.ang and abs(v.fx - fx) + abs(v.fy - fy) <= 1e-9 * (abs(fx) + abs(fy)) then
      c.fx, c.fy, c.p, c.ang = v.fx, v.fy, v.p, v.ang
    end
    n.carga = c
  end
  return true
end

-- Carga nodal dada por P y angulo (grados desde X); se guardan junto a sus componentes
function ED.set_carga_nodo_polar(m, i, p, ang, mz)
  if not (num(p) and num(ang)) or ang < -360 or ang > 360 then return nil, "Ángulo no válido" end
  local fx, fy = CALC.componentes(p, ang)
  if m.nodos[i] then m.nodos[i].carga = nil end
  local ok, msg = ED.set_carga_nodo(m, i, fx, fy, mz)
  if ok and p ~= 0 then
    local c = m.nodos[i].carga
    c.p, c.ang = p, ang
  end
  return ok, msg
end

-- ---------------------------------------------------- normalizar / validar
-- Devuelve un modelo nuevo y completo a partir de una tabla guardada, o nil, msg.
function ED.normalizar(t)
  if type(t) ~= "table" or type(t.nodos) ~= "table" or type(t.barras) ~= "table" then
    return nil, "Modelo invalido"
  end
  local m = ED.nuevo()
  m.cortante = t.cortante and true or nil
  local g = t.grilla
  if type(g) == "table" and ejes_validos(g.x) and ejes_validos(g.y) then
    m.grilla = { x = ED.copiar(g.x), y = ED.copiar(g.y), x0 = g.x[1], y0 = g.y[1] }
  end
  for i = 1, #t.nodos do
    local n = t.nodos[i]
    if type(n) ~= "table" or not num(n.x) or not num(n.y) then return nil, "Nodo " .. i .. " invalido" end
    local nn = { x = n.x, y = n.y }
    if type(n.apoyo) == "table" then
      local a = ED.apoyo_nuevo("libre")
      a.ux, a.uy, a.rz = n.apoyo.ux and true or false, n.apoyo.uy and true or false, n.apoyo.rz and true or false
      for _, k in ipairs({ "kx", "ky", "kr", "dx", "dy", "drz" }) do
        if num(n.apoyo[k]) then a[k] = n.apoyo[k] end
      end
      if num(n.apoyo.ang) then
        a.ux, a.uy, a.rz = false, false, false
        a.kx, a.ky, a.kr = 0, 0, 0
        a.ang, a.dn = n.apoyo.ang, num(n.apoyo.dn) and n.apoyo.dn or 0
      end
      nn.apoyo = a
    end
    if type(n.carga) == "table" then
      local c = { fx = num(n.carga.fx) and n.carga.fx or 0, fy = num(n.carga.fy) and n.carga.fy or 0,
                  mz = num(n.carga.mz) and n.carga.mz or 0 }
      local p, ang = n.carga.p, n.carga.ang
      if num(p) and num(ang) then
        local x, y = CALC.componentes(p, ang)
        if abs(x - c.fx) + abs(y - c.fy) <= 1e-6 * abs(p) then c.p, c.ang = p, ang end
      end
      if c.fx ~= 0 or c.fy ~= 0 or c.mz ~= 0 then nn.carga = c end
    end
    m.nodos[i] = nn
  end
  for e = 1, #t.barras do
    local b = t.barras[e]
    if type(b) ~= "table" or not m.nodos[b.ni] or not m.nodos[b.nj] or b.ni == b.nj then
      return nil, "Barra " .. e .. " invalida"
    end
    local tipo = (b.tipo == "cercha") and "cercha" or "portico"
    if b.tipo == "rigida" then tipo = "rigida"
    elseif b.tipo == "resorte" and num(b.k) and b.k > 0 then tipo = "resorte" end
    local nb = {
      ni = b.ni, nj = b.nj,
      tipo = tipo,
      E = (num(b.E) and b.E > 0) and b.E or ED.props.E,
      A = (num(b.A) and b.A > 0) and b.A or ED.props.A,
      I = (num(b.I) and b.I > 0) and b.I or ED.props.I,
      rot_i = b.rot_i and true or false, rot_j = b.rot_j and true or false, cargas = {},
    }
    if num(b.k) and b.k > 0 then nb.k = b.k end
    if num(b.EI) and b.EI > 0 then nb.EI = b.EI; nb.rel = b.rel and true or nil end
    if num(b.h) and b.h > 0 then nb.h = b.h end
    if type(b.sec) == "string" then nb.sec = b.sec end
    if type(b.mat) == "string" then nb.mat = b.mat end
    if num(b.ks) and b.ks > 0 and b.ks <= 1 then nb.ks = b.ks end
    if num(b.kappa) and b.kappa > 0 and b.kappa <= 1 then nb.kappa = b.kappa end
    if num(b.nu) and b.nu > 0 and b.nu <= 0.5 then nb.nu = b.nu end
    if num(b.G) and b.G > 0 then nb.G = b.G end
    m.barras[e] = nb
  end
  for e = 1, #t.barras do
    local cs = t.barras[e].cargas
    if type(cs) == "table" then
      for k = 1, #cs do
        local c = ED.copiar(cs[k])
        if type(c) == "table" and ED.validar_carga(m, e, c) then
          local b = m.barras[e]
          b.cargas[#b.cargas + 1] = c
        end
      end
    end
  end
  return m
end

-- ------------------------------------------------------ deshacer / rehacer
local undo, redo = {}, {}
ED.m = ED.nuevo()

local function cambio()
  ED.rev = ED.rev + 1
  if ED.on_cambio then ED.on_cambio() end
end
ED.cambio = cambio

local function limpiar_redo()
  redo = {}
end

-- Guarda una instantanea del modelo actual (llamar ANTES de modificarlo)
function ED.snap()
  undo[#undo + 1] = ED.copiar(ED.m)
  if #undo > ED.MAX_UNDO then table.remove(undo, 1) end
  limpiar_redo()
end

-- Retira la ultima instantanea y restaura ese estado sin crear "rehacer" (cancelar un gesto)
function ED.cancelar_snap()
  local s = table.remove(undo)
  if s then ED.m = s; cambio() end
end

-- Aplica fn(modelo) con instantanea previa. fn devuelve true (hubo cambio) o nil, msg.
-- Si falla, el modelo queda como estaba. Devuelve true | nil, msg.
function ED.hacer(fn)
  local antes = ED.copiar(ED.m)
  local ok, msg = fn(ED.m)
  if not ok then
    ED.m = antes
    return nil, msg
  end
  undo[#undo + 1] = antes
  if #undo > ED.MAX_UNDO then table.remove(undo, 1) end
  limpiar_redo()
  cambio()
  return true
end

function ED.puede_deshacer() return #undo > 0 end
function ED.puede_rehacer() return #redo > 0 end
function ED.n_undo() return #undo, #redo end

function ED.deshacer()
  if #undo == 0 then return nil, "No hay nada que deshacer" end
  redo[#redo + 1] = ED.m
  ED.m = table.remove(undo)
  cambio()
  return true
end

function ED.rehacer()
  if #redo == 0 then return nil, "No hay nada que rehacer" end
  undo[#undo + 1] = ED.m
  ED.m = table.remove(redo)
  cambio()
  return true
end

function ED.reiniciar_historial()
  undo, redo = {}, {}
end

-- Sustituye todo el modelo (Nuevo, Abrir, Ejemplos) de forma deshacible
function ED.reemplazar(m)
  return ED.hacer(function() ED.m = m; return true end)
end

-- --------------------------------------------------------------- biblioteca
ED.bib = {}   -- { {nombre=, modelo=}, ... }

function ED.nombres()
  local t = {}
  for i = 1, #ED.bib do t[i] = ED.bib[i].nombre end
  return t
end

function ED.nombre_libre()
  local k = 1
  while true do
    local nom = "Modelo" .. k
    local libre = true
    for i = 1, #ED.bib do if ED.bib[i].nombre == nom then libre = false end end
    if libre then return nom end
    k = k + 1
  end
end

function ED.guardar_como(nombre)
  nombre = (nombre or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if nombre == "" then return nil, "Escribe un nombre" end
  if #nombre > 14 then return nil, "Nombre demasiado largo (max 14)" end
  for i = 1, #ED.bib do
    if ED.bib[i].nombre == nombre then
      ED.bib[i].modelo = ED.copiar(ED.m)
      return true, "reemplazado"
    end
  end
  if #ED.bib >= ED.MAX_BIB then return nil, "Biblioteca llena (max 10): borra un modelo guardado" end
  ED.bib[#ED.bib + 1] = { nombre = nombre, modelo = ED.copiar(ED.m) }
  return true
end

function ED.abrir(nombre)
  for i = 1, #ED.bib do
    if ED.bib[i].nombre == nombre then
      local m, msg = ED.normalizar(ED.bib[i].modelo)
      if not m then return nil, msg end
      return ED.reemplazar(m)
    end
  end
  return nil, "No existe el modelo '" .. tostring(nombre) .. "'"
end

function ED.borrar_guardado(nombre)
  for i = 1, #ED.bib do
    if ED.bib[i].nombre == nombre then table.remove(ED.bib, i); return true end
  end
  return nil, "No existe el modelo"
end

-- --------------------------------------------------------- (de)serializar
-- Datos planos para el documento (on.save): modelo, propiedades globales y biblioteca
function ED.serializar(m)
  return ED.copiar(m or ED.m)
end

function ED.deserializar(t)
  return ED.normalizar(t)
end

function ED.exportar()
  return { ver = 1, modelo = ED.serializar(ED.m), props = ED.copiar(ED.props), bib = ED.copiar(ED.bib) }
end

function ED.importar(t)
  if type(t) ~= "table" then return nil, "Datos invalidos" end
  if type(t.props) == "table" then
    local p = t.props
    if num(p.E) and p.E > 0 then ED.props.E = p.E end
    if num(p.A) and p.A > 0 then ED.props.A = p.A end
    if num(p.I) and p.I > 0 then ED.props.I = p.I end
    ED.props.tipo = (p.tipo == "cercha") and "cercha" or "portico"
    ED.props.EI = (num(p.EI) and p.EI > 0) and p.EI or nil
    ED.props.rel = (ED.props.EI and p.rel) and true or nil
    ED.props.h = (num(p.h) and p.h > 0) and p.h or nil
    ED.props.sec = (type(p.sec) == "string") and p.sec or nil
    ED.props.mat = (type(p.mat) == "string") and p.mat or nil
  end
  ED.bib = {}
  if type(t.bib) == "table" then
    for i = 1, #t.bib do
      local b = t.bib[i]
      if type(b) == "table" and type(b.nombre) == "string" and ED.normalizar(b.modelo) and #ED.bib < ED.MAX_BIB then
        ED.bib[#ED.bib + 1] = { nombre = b.nombre, modelo = ED.copiar(b.modelo) }
      end
    end
  end
  local m = ED.normalizar(t.modelo)
  if not m then m = ED.nuevo() end
  ED.m = m
  ED.reiniciar_historial()
  cambio()
  return true
end

-- ----------------------------------------------------------------- ejemplos
ED.ejemplos = { "Viga apoyada", "Voladizo", "Viga continua", "Cercha", "Portal" }

local function barra(m, i, j, tipo)
  local e = ED.agregar_barra(m, i, j, ED.PROPS_DEFECTO)
  if tipo then m.barras[e].tipo = tipo end
  return e
end

local function carga_w(m, e, w, dir)
  ED.agregar_carga_barra(m, e, { t = "w", a = 0, b = ED.longitud(m, e), w1 = w, w2 = w, dir = dir or "GY" })
end

local CONSTRUCTORES = {
  ["Viga apoyada"] = function(m)
    local a = ED.agregar_nodo(m, 0, 0)
    local b = ED.agregar_nodo(m, 6, 0)
    local e = barra(m, a, b)
    ED.set_apoyo_tipo(m, a, "articulado")
    ED.set_apoyo_tipo(m, b, "rodilloX")
    carga_w(m, e, -10)
  end,
  ["Voladizo"] = function(m)
    local a = ED.agregar_nodo(m, 0, 0)
    local b = ED.agregar_nodo(m, 4, 0)
    barra(m, a, b)
    ED.set_apoyo_tipo(m, a, "empotrado")
    ED.set_carga_nodo(m, b, 0, -10, 0)
  end,
  ["Viga continua"] = function(m)
    local a = ED.agregar_nodo(m, 0, 0)
    local b = ED.agregar_nodo(m, 5, 0)
    local c = ED.agregar_nodo(m, 10, 0)
    local e1 = barra(m, a, b)
    local e2 = barra(m, b, c)
    ED.set_apoyo_tipo(m, a, "articulado")
    ED.set_apoyo_tipo(m, b, "rodilloX")
    ED.set_apoyo_tipo(m, c, "rodilloX")
    carga_w(m, e1, -8)
    carga_w(m, e2, -8)
  end,
  ["Cercha"] = function(m)
    local n1 = ED.agregar_nodo(m, 0, 0)
    local n2 = ED.agregar_nodo(m, 3, 0)
    local n3 = ED.agregar_nodo(m, 6, 0)
    local n4 = ED.agregar_nodo(m, 1.5, 2)
    local n5 = ED.agregar_nodo(m, 4.5, 2)
    barra(m, n1, n2, "cercha"); barra(m, n2, n3, "cercha"); barra(m, n4, n5, "cercha")
    barra(m, n1, n4, "cercha"); barra(m, n4, n2, "cercha"); barra(m, n2, n5, "cercha")
    barra(m, n5, n3, "cercha")
    ED.set_apoyo_tipo(m, n1, "articulado")
    ED.set_apoyo_tipo(m, n3, "rodilloX")
    ED.set_carga_nodo(m, n4, 0, -10, 0)
    ED.set_carga_nodo(m, n5, 0, -10, 0)
  end,
  ["Portal"] = function(m)
    local n1 = ED.agregar_nodo(m, 0, 0)
    local n2 = ED.agregar_nodo(m, 0, 4)
    local n3 = ED.agregar_nodo(m, 6, 4)
    local n4 = ED.agregar_nodo(m, 6, 0)
    barra(m, n1, n2); local viga = barra(m, n2, n3); barra(m, n3, n4)
    ED.set_apoyo_tipo(m, n1, "empotrado")
    ED.set_apoyo_tipo(m, n4, "empotrado")
    ED.set_carga_nodo(m, n2, 20, 0, 0)
    carga_w(m, viga, -10)
  end,
}

function ED.ejemplo(nombre)
  local f = CONSTRUCTORES[nombre]
  if not f then return nil, "Ejemplo desconocido" end
  local m = ED.nuevo()
  f(m)
  return m
end

return ED
