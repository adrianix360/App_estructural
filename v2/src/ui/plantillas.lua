-- ui/plantillas.lua - Dialogo de plantillas con vista previa. La geometria esta en core/plantillas.
--   PL.menu()                 lista de plantillas
--   PL.abrir(id)              formulario; tras crear (un paso de deshacer) llama PL.al_crear(nombre,
--                             agregado, id), que fija la interfaz (lo pone ui.herramientas)
--   PL.memoria                ultimos valores por plantilla (sesion; cargas en unidades internas)
local ED = require("ui.modelo_ed")
local D = require("ui.dialogo")
local U = require("ui.unidades")
local Res = require("ui.resultados")
local T = require("core.plantillas")

local PL = {}

local floor, min, max, abs, sqrt = math.floor, math.min, math.max, math.abs, math.sqrt

PL.memoria = {}
PL.SEPARACION = 2            -- m entre el modelo actual y el agregado a la derecha
local DESTINOS = { "Reemplazar", "Agregar der." }

-- ------------------------------------------------------------------ valores
local function etiqueta(c)
  if c.cant == "dist" then return c.etq .. " " .. U.etiqueta("dist") end
  return (c.etq:gsub("%(m%)", "(" .. U.etiqueta("long") .. ")"))
end

-- medidas por omision (escritas en m en core) en numeros redondos de la longitud elegida
local function redondas(texto)
  local k = U.redondo(1) * U.factor("long")
  return (texto:gsub("[%d%.]+", function(n) return U.num(tonumber(n) * k, 6) end))
end

-- valores del formulario (pantalla) -> valores de core (internos)
local function internos(def, v)
  local r = {}
  for i = 1, #def.campos do
    local c = def.campos[i]
    local x = v[c.id]
    if c.cant then x = U.a_interna(c.cant, x) end
    r[c.id] = x
  end
  return r
end

local function recordar(def, d, previo)
  local mem = PL.memoria[def.id] or {}
  PL.memoria[def.id] = mem
  for i = 1, #d.campos do
    local f = d.campos[i]
    if f.tipo == "opcion" then mem[f.id] = f.opt
    elseif f.tipo == "texto" then mem[f.id] = f.buf
    else
      local x = D.parse_num(f.buf)
      if x then
        local cant = def.campos[i] and def.campos[i].cant
        if cant then x = U.a_interna(cant, x) end
        mem[f.id] = x
      end
    end
  end
  mem.lu = U.lu                 -- las listas de texto quedan en esta longitud
  D.memorizar(d, mem, previo)
end

-- ------------------------------------------------------------------- unir
-- Devuelve el modelo resultante de poner `nuevo` a la derecha de `actual`
function PL.unir(actual, nuevo)
  local m = ED.copiar(actual)
  local n0 = #m.nodos
  if n0 == 0 then return ED.copiar(nuevo) end
  local x1, y0 = -math.huge, math.huge
  for i = 1, n0 do x1 = max(x1, m.nodos[i].x); y0 = min(y0, m.nodos[i].y) end
  local nx0, ny0 = math.huge, math.huge
  for i = 1, #nuevo.nodos do nx0 = min(nx0, nuevo.nodos[i].x); ny0 = min(ny0, nuevo.nodos[i].y) end
  local dx, dy = x1 + PL.SEPARACION - nx0, y0 - ny0
  for i = 1, #nuevo.nodos do
    local n = ED.copiar(nuevo.nodos[i])
    n.x, n.y = n.x + dx, n.y + dy
    if abs(n.x) > ED.MAXCOORD or abs(n.y) > ED.MAXCOORD then return nil, "Coordenada fuera de rango" end
    m.nodos[n0 + i] = n
  end
  for e = 1, #nuevo.barras do
    local b = ED.copiar(nuevo.barras[e])
    b.ni, b.nj = b.ni + n0, b.nj + n0
    m.barras[#m.barras + 1] = b
  end
  return m
end

-- ------------------------------------------------------------ vista previa
local col = require("ui.tema").col
local function r0(v) return floor(v + 0.5) end
local function linea(gc, x1, y1, x2, y2) gc:drawLine(r0(x1), r0(y1), r0(x2), r0(y2)) end

local function flecha(gc, px, py, largo)      -- vertical, punta en (px,py); largo > 0 = desde arriba
  local s = (largo > 0) and 1 or -1
  linea(gc, px, py - largo, px, py)
  linea(gc, px, py, px - 2, py - 3 * s)
  linea(gc, px, py, px + 2, py - 3 * s)
end

local function dibujar_apoyo(gc, px, py, a)
  col(gc, 20, 120, 40)
  if a.rz then
    linea(gc, px - 6, py, px + 6, py)
    for k = -6, 4, 4 do linea(gc, px + k + 3, py, px + k, py + 4) end
  else
    linea(gc, px, py, px - 4, py + 6); linea(gc, px, py, px + 4, py + 6)
    linea(gc, px - 4, py + 6, px + 4, py + 6)
    if not a.ux then linea(gc, px - 5, py + 8, px + 5, py + 8) end
  end
end

-- Dibuja el modelo dentro del rectangulo (con sitio para apoyos y flechas)
function PL.dibujar(gc, m, x, y, w, h)
  local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
  for i = 1, #m.nodos do
    local n = m.nodos[i]
    x0, x1 = min(x0, n.x), max(x1, n.x)
    y0, y1 = min(y0, n.y), max(y1, n.y)
  end
  local mx, arriba, abajo = 9, 15, 12
  local aw, ah = w - 2 * mx, h - arriba - abajo
  local dx, dy = x1 - x0, y1 - y0
  local s = 1e9
  if dx > 1e-9 then s = min(s, aw / dx) end
  if dy > 1e-9 then s = min(s, ah / dy) end
  local ox = x + mx + (aw - dx * s) / 2 - x0 * s
  local oy = y + arriba + (ah + dy * s) / 2 + y0 * s
  local function sp(n) return ox + n.x * s, oy - n.y * s end

  gc:setPen("thin", "smooth")
  -- cargas en barra (naranja): flechas cada ~14 px y linea superior
  col(gc, 225, 120, 0)
  for e = 1, #m.barras do
    local b = m.barras[e]
    local c = b.cargas[1]
    if c then
      local ax, ay = sp(m.nodos[b.ni])
      local bx, by = sp(m.nodos[b.nj])
      local largo = (c.w1 < 0) and 9 or -9
      local k = max(1, floor(sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) / 14))
      for i = 0, k do flecha(gc, ax + (bx - ax) * i / k, ay + (by - ay) * i / k - ((largo > 0) and 1 or -1), largo) end
      linea(gc, ax, ay - largo - ((largo > 0) and 1 or -1), bx, by - largo - ((largo > 0) and 1 or -1))
    end
  end
  for i = 1, #m.nodos do
    local n = m.nodos[i]
    if n.carga then
      local px, py = sp(n)
      col(gc, 225, 120, 0)
      flecha(gc, px, py, (n.carga.fy < 0) and 12 or -12)
    end
  end
  col(gc, 20, 20, 30)
  for e = 1, #m.barras do
    local b = m.barras[e]
    local ax, ay = sp(m.nodos[b.ni])
    local bx, by = sp(m.nodos[b.nj])
    linea(gc, ax, ay, bx, by)
  end
  for i = 1, #m.nodos do
    local n = m.nodos[i]
    local px, py = sp(n)
    if n.apoyo then dibujar_apoyo(gc, px, py, n.apoyo) end
    col(gc, 20, 20, 30)
    gc:fillRect(r0(px) - 1, r0(py) - 1, 3, 3)
  end
  -- rotulas de porticos (arco triarticulado)
  for e = 1, #m.barras do
    local b = m.barras[e]
    if b.tipo ~= "cercha" and b.rot_j then
      local px, py = sp(m.nodos[b.nj])
      col(gc, 255, 255, 255); gc:fillRect(r0(px) - 2, r0(py) - 2, 5, 5)
      col(gc, 200, 0, 0); gc:drawRect(r0(px) - 3, r0(py) - 3, 6, 6)
    end
  end
end

local function pie(def, v, m, total)
  local l = { #m.nodos .. " nodos, " .. #m.barras .. " barras" }
  if total > Res.MAX_NODOS then l[#l + 1] = "Más de " .. Res.MAX_NODOS .. " nodos: R" end
  if def.id == "arco" then
    local d = T.desvio(v)
    l[#l + 1] = "Poligonal: se aparta " .. U.len(d, 2) .. " " .. U.etiqueta("long") .. " del arco"
    l[#l + 1] = "(2x tramos: 1/4)"
  end
  return l
end

-- ------------------------------------------------------------------ dialogo
local function construir(def, v, destino)
  local vi = internos(def, v)
  local m, msg = T.generar(def.id, vi, ED.props)
  if not m then return nil, msg end
  local total = #m.nodos + ((destino == 2) and #ED.m.nodos or 0)
  return m, nil, vi, total
end

local function crear(def, m, destino)
  local final = m
  local agregado = destino == 2 and #ED.m.nodos > 0
  if agregado then
    local msg
    final, msg = PL.unir(ED.m, m)
    if not final then return msg end
  end
  ED.reemplazar(final)
  if PL.al_crear then PL.al_crear(def.nombre, agregado, def.id) end
  return nil
end

function PL.abrir(id)
  local def = T.buscar(id)
  if not def then return end
  local mem = D.vigente(PL.memoria[id])
  local campos = {}
  for i = 1, #def.campos do
    local c = def.campos[i]
    local val = mem[c.id]
    if val == nil then val = c.valor end
    if c.cant == "dist" then
      if mem[c.id] == nil then val = U.defecto("dist") else val = U.de_interna("dist", val) end
    elseif c.cant == "long" then
      if mem[c.id] == nil then val = U.redondo(val) end
      val = U.de_interna("long", val)
    elseif c.tipo == "lista" and (mem[c.id] == nil or mem.lu ~= U.lu) then
      val = redondas(c.valor)
    end
    campos[i] = { id = c.id, etq = etiqueta(c), valor = val, opciones = c.opciones,
                  tipo = (c.tipo == "lista") and "texto" or c.tipo, largo = (c.tipo == "lista") and 40 or nil }
  end
  campos[#campos + 1] = { id = "destino", etq = "Al crear", tipo = "opcion", opciones = DESTINOS,
                          valor = mem.destino or 1 }

  local firma, c_m, c_msg, c_pie
  local function vista(gc, x, y, w, h, d)
    local k = {}
    for i = 1, #d.campos do
      local f = d.campos[i]
      k[i] = (f.tipo == "opcion") and f.opt or f.buf
    end
    k[#k + 1] = U.ver
    k = table.concat(k, "|")
    if k ~= firma then
      firma, c_m, c_msg, c_pie = k, nil, nil, nil
      local v, msg = D.valores(d)
      if not v then c_msg = msg
      else
        local m, err, vi, total = construir(def, v, v.destino)
        if m then c_m, c_pie = m, pie(def, vi, m, total) else c_msg = err end
      end
    end
    col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
    col(gc, 150, 150, 160); gc:setPen("thin", "smooth"); gc:drawRect(x, y, w, h)
    gc:setFont("sansserif", "r", 9)
    local msg = c_msg or d.msg
    if msg then
      local l = D.ajustar(msg, w - 6)
      col(gc, 190, 0, 0)
      for i = 1, #l do gc:drawString(l[i], x + 4, y + 4 + (i - 1) * 12, "top") end
      return
    end
    local l = {}
    for i = 1, #c_pie do
      local p = D.ajustar(c_pie[i], w - 4)
      for j = 1, #p do l[#l + 1] = p[j] end
    end
    local hp = #l * 11 + 2
    PL.dibujar(gc, c_m, x, y, w, h - hp)
    gc:setFont("sansserif", "r", 7); col(gc, 60, 60, 80)
    for i = 1, #l do gc:drawString(l[i], x + 4, y + h - hp + (i - 1) * 11, "top") end
  end

  D.form({
    titulo = "Plantilla: " .. def.nombre .. ((id == "viga" or id == "portico") and " (3@5 = 5, 5, 5)" or ""),
    campos = campos,
    vista = vista,
    al_cerrar = function(d) recordar(def, d, mem) end,
    aceptar = function(v, dlg)
      local m, msg, _, total = construir(def, v, v.destino)
      if not m then return msg end
      local mm = PL.memoria[id] or {}
      PL.memoria[id] = mm
      for k, x in pairs(v) do mm[k] = x end
      local vi = internos(def, v)
      for _, c in ipairs(def.campos) do
        if c.cant then mm[c.id] = vi[c.id] end
      end
      mm.lu = U.lu
      D.memorizar(dlg, mm, mem)
      if total > Res.MAX_NODOS then
        D.menu({
          titulo = "Modelo grande",
          msg = "Quedarán " .. total .. " nodos. Con más de " .. Res.MAX_NODOS
            .. " no se recalcula solo: pulse R para resolver.",
          items = { "Crear de todos modos", "Volver" },
          ancho = 270,
          elegir = function(k)
            if k == 1 then crear(def, m, v.destino) else PL.abrir(id) end
          end,
          cancelar = function() PL.abrir(id) end,
        })
        return nil
      end
      return crear(def, m, v.destino)
    end,
  })
end

function PL.menu()
  local items = {}
  for i = 1, #T.lista do items[i] = T.lista[i].nombre end
  D.menu({
    titulo = "Plantillas",
    items = items,
    ancho = 200,
    elegir = function(k) PL.abrir(T.lista[k].id) end,
  })
end

return PL
