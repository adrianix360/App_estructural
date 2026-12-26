-- ui/vista.lua - Camara del lienzo (zoom/pan), rejilla y snap.
-- Pantalla: x a la derecha, y hacia abajo. Mundo: x a la derecha, y hacia arriba (m).
-- API: V.a_pantalla(x,y) -> px,py   V.a_mundo(px,py) -> x,y   V.snap(x,y) -> x,y
--      V.zoom(f,px,py)  V.pan(dx,dy)  V.encuadrar(modelo)  V.set_rect(x,y,w,h)
--      V.paso_rejilla()  V.paso_etiqueta()  V.snap_valor()  V.ciclar_snap()
local U = require("ui.unidades")

local V = {}

local floor, ceil, abs, min, max = math.floor, math.ceil, math.abs, math.min, math.max

V.rect = { x = 0, y = 22, w = 318, h = 164 }   -- area del lienzo en la ventana
V.s = 30                                       -- px por metro
V.ox, V.oy = 40, 150                           -- posicion en pantalla del origen del mundo
V.rejilla = true
V.pasos = { 0.1, 0.25, 0.5, 1, 0 }             -- en m; 0 = libre (sin snap)
-- pasos redondos en las otras longitudes (se guarda el indice, snap_i)
local PASOS = { mm = { 100, 250, 500, 1000, 0 }, cm = { 10, 25, 50, 100, 0 }, ["in"] = { 3, 6, 12, 24, 0 },
                ft = { 0.25, 0.5, 1, 2, 0 } }
function V.lista_pasos() return PASOS[U.lu] or V.pasos end
V.snap_i = 3
V.S_MIN, V.S_MAX = 4, 400
V.S_FIT = 90                                   -- tope de escala al encuadrar (px por metro)
V.auto = true                                  -- true: la vista se encuadra sola; false tras zoom o pan manual
V.grilla_on = true                             -- snap a las intersecciones de la grilla X Y del modelo
V.GTOL = 10                                    -- tolerancia de ese snap (px)

local NICE = { 0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000, 10000, 20000, 50000, 100000 }

function V.set_rect(x, y, w, h)
  V.rect.x, V.rect.y, V.rect.w, V.rect.h = x, y, w, h
end

function V.vista_inicial()
  local R = V.rect
  V.s = 30
  V.ox = R.x + 30
  V.oy = R.y + R.h - 30
  V.auto = true
end

function V.a_pantalla(x, y)
  return V.ox + x * V.s, V.oy - y * V.s
end

function V.a_mundo(px, py)
  return (px - V.ox) / V.s, (V.oy - py) / V.s
end

local function limpio(v)
  v = floor(v * 1e6 + 0.5) / 1e6
  return v + 0   -- evita -0
end
V.limpio = limpio

-- siempre en m
function V.snap_valor()
  return V.lista_pasos()[V.snap_i] / U.factor("long")
end

function V.ciclar_snap()
  V.snap_i = V.snap_i % #V.pasos + 1
  return V.snap_valor()
end

function V.fijar_snap(v)
  local p, f = V.lista_pasos(), U.factor("long")
  for i = 1, #p do
    if abs(p[i] / f - v) <= 1e-9 then V.snap_i = i; return true end
  end
  return false
end

function V.snap(x, y)
  local st = V.snap_valor()
  if st and st > 0 then
    return limpio(floor(x / st + 0.5) * st), limpio(floor(y / st + 0.5) * st)
  end
  return limpio(x * 100 / 100), limpio(y)
end

local function cercano(t, v)
  local k = 1
  for i = 2, #t do
    if abs(t[i] - v) < abs(t[k] - v) then k = i end
  end
  return k
end

-- Snap con la grilla g del modelo (puede ser nil): la interseccion a menos de GTOL px o, si no hay,
-- el snap normal. Devuelve x, y y, si se pego a la grilla, los indices de sus ejes i, j
function V.snap_m(x, y, g)
  if g and V.grilla_on then
    local i, j = cercano(g.x, x), cercano(g.y, y)
    local dx, dy = (g.x[i] - x) * V.s, (g.y[j] - y) * V.s
    if dx * dx + dy * dy <= V.GTOL * V.GTOL then return g.x[i], g.y[j], i, j end
  end
  return V.snap(x, y)
end

function V.zoom(f, px, py)
  local R = V.rect
  px = px or (R.x + R.w / 2)
  py = py or (R.y + R.h / 2)
  local ns = max(V.S_MIN, min(V.S_MAX, V.s * f))
  local k = ns / V.s
  V.ox = px - (px - V.ox) * k
  V.oy = py - (py - V.oy) * k
  V.s = ns
  V.auto = false
end

function V.pan(dx, dy)
  V.ox = V.ox + dx
  V.oy = V.oy + dy
  V.auto = false
end

-- Ajusta la camara para ver todo el modelo (con margen para apoyos y cargas)
function V.encuadrar(m)
  local R = V.rect
  local n = m and #m.nodos or 0
  local g = m and m.grilla
  if n == 0 and not g then V.vista_inicial(); return end
  local x0, y0, x1, y1 = 1e30, 1e30, -1e30, -1e30
  if g then x0, x1, y0, y1 = g.x[1], g.x[#g.x], g.y[1], g.y[#g.y] end
  for i = 1, n do
    local nd = m.nodos[i]
    if nd.x < x0 then x0 = nd.x end
    if nd.x > x1 then x1 = nd.x end
    if nd.y < y0 then y0 = nd.y end
    if nd.y > y1 then y1 = nd.y end
  end
  local dx, dy = x1 - x0, y1 - y0
  local aw, ah = V.util()
  local s = V.S_FIT
  if dx > 1e-9 then s = min(s, aw / dx) end
  if dy > 1e-9 then s = min(s, ah / dy) end
  if dx <= 1e-9 and dy <= 1e-9 then s = 30 end
  s = max(V.S_MIN, min(V.S_MAX, s))
  V.s = s
  V.ox = R.x + R.w / 2 - (x0 + x1) / 2 * s
  V.oy = R.y + R.h / 2 + (y0 + y1) / 2 * s
  V.auto = true
end

-- Rectangulo (px) que ocupan los nodos con la camara actual: x0, y0, x1, y1 | nil si no hay nodos
function V.bbox_pantalla(m)
  local n = m and #m.nodos or 0
  if n == 0 then return nil end
  local x0, y0, x1, y1 = 1e30, 1e30, -1e30, -1e30
  for i = 1, n do
    local nd = m.nodos[i]
    local sx, sy = V.a_pantalla(nd.x, nd.y)
    if sx < x0 then x0 = sx end
    if sx > x1 then x1 = sx end
    if sy < y0 then y0 = sy end
    if sy > y1 then y1 = sy end
  end
  return x0, y0, x1, y1
end

-- Anchura y altura utiles del lienzo para el encuadre (deja sitio a apoyos, cargas y cabecera)
function V.util()
  return V.rect.w - 72, V.rect.h - 92
end

-- true si conviene reencuadrar al mostrar resultados: vista automatica, algun nodo fuera del lienzo,
-- o el modelo ocupa < 40 % del ancho util y del alto util
function V.conviene_encuadrar(m)
  local x0, y0, x1, y1 = V.bbox_pantalla(m)
  if not x0 then return false end
  if V.auto then return true end
  local R = V.rect
  if x0 < R.x + 4 or x1 > R.x + R.w - 4 or y0 < R.y + 4 or y1 > R.y + R.h - 4 then return true end
  local aw, ah = V.util()
  if (x1 - x0) < 0.4 * aw and (y1 - y0) < 0.4 * ah then return true end
  return false
end

-- Paso de rejilla visible: el menor "redondo" que quede a >= 16 px
local function paso(minimo)
  local f = U.factor("long")
  for i = 1, #NICE do
    if NICE[i] * V.s / f >= minimo then return NICE[i] / f end
  end
  return NICE[#NICE] / f
end

function V.paso_rejilla()
  return paso(16)
end

-- Paso de las etiquetas numericas de los ejes (>= 44 px)
function V.paso_etiqueta()
  return paso(44)
end

-- Rango visible del mundo: x0, y0 (abajo), x1, y1 (arriba)
function V.rango_mundo()
  local R = V.rect
  local x0, y1 = V.a_mundo(R.x, R.y)
  local x1, y0 = V.a_mundo(R.x + R.w, R.y + R.h)
  return x0, y0, x1, y1
end

return V
