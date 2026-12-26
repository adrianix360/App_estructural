-- ui/grilla.lua - Dialogo "Grilla X Y" con vista previa. La grilla queda en m.grilla (ui.modelo_ed).
--   GR.abrir()   tras aceptar (un paso de deshacer) llama GR.al_cambiar(puesta), que fija ui.herramientas
--   GR.texto(posiciones) -> separaciones como lista ("2@5, 4")
local ED = require("ui.modelo_ed")
local D = require("ui.dialogo")
local T = require("core.plantillas")
local U = require("ui.unidades")

local GR = {}

local floor, min = math.floor, math.min
local ACCIONES = { "Aplicar", "Quitar" }

function GR.texto(pos)
  local out, ant, n = {}, nil, 0
  local function volcar()
    if n > 0 then out[#out + 1] = (n > 1) and (n .. "@" .. ant) or ant end
  end
  for i = 2, #pos do
    local s = ED.fmt((pos[i] - pos[i - 1]) * U.factor("long"), 6)
    if s == ant then n = n + 1
    else volcar(); ant, n = s, 1 end
  end
  volcar()
  return table.concat(out, ", ")
end

-- valores del formulario -> modelo auxiliar con la grilla | nil, motivo
local function construir(v)
  local sx, msg = T.leer_lista(v.x, "X")
  if not sx then return nil, msg end
  local sy
  sy, msg = T.leer_lista(v.y, "Y")
  if not sy then return nil, msg end
  local m = {}
  local ok
  local f = U.factor("long")
  ok, msg = ED.set_grilla(m, sx, sy, v.x0 / f, v.y0 / f)
  if not ok then return nil, msg end
  return m.grilla, nil, sx, sy
end

local function r0(v) return floor(v + 0.5) end

-- Dibuja la grilla a escala dentro del rectangulo, con los rotulos arriba y a la izquierda
function GR.dibujar(gc, g, x, y, w, h)
  local izq, arr, mar = 16, 14, 8
  local aw, ah = w - izq - mar, h - arr - mar
  local dx, dy = g.x[#g.x] - g.x[1], g.y[#g.y] - g.y[1]
  local s = min(aw / dx, ah / dy)
  local ox = x + izq + (aw - dx * s) / 2
  local oy = y + arr + (ah + dy * s) / 2
  local x1, y1 = r0(ox + dx * s), r0(oy - dy * s)
  gc:setPen("thin", "smooth")
  gc:setFont("sansserif", "r", 7)
  local ult = -100
  for i = 1, #g.x do
    local px = r0(ox + (g.x[i] - g.x[1]) * s)
    gc:setColorRGB(110, 185, 180); gc:drawLine(px, y1, px, r0(oy))
    if px - ult >= 9 then
      local t = ED.eje_x(i)
      gc:setColorRGB(0, 110, 105); gc:drawString(t, px - floor(gc:getStringWidth(t) / 2), y1 - 11, "top")
      ult = px
    end
  end
  ult = 1e9
  for j = 1, #g.y do
    local py = r0(oy - (g.y[j] - g.y[1]) * s)
    gc:setColorRGB(110, 185, 180); gc:drawLine(r0(ox), py, x1, py)
    if ult - py >= 9 then
      local t = ED.eje_y(j)
      gc:setColorRGB(0, 110, 105); gc:drawString(t, r0(ox) - 3 - gc:getStringWidth(t), py - 5, "top")
      ult = py
    end
  end
end

function GR.abrir()
  local g = ED.m.grilla
  local f, uL = U.factor("long"), U.etiqueta("long")
  local function sep(m) return "2@" .. U.num(U.redondo(m) * f, 6) end
  local campos = {
    { id = "x", etq = "Sep. X (" .. uL .. ")", tipo = "texto", largo = 120, valor = g and GR.texto(g.x) or sep(5) },
    { id = "y", etq = "Sep. Y (" .. uL .. ")", tipo = "texto", largo = 120, valor = g and GR.texto(g.y) or sep(3) },
    { id = "x0", etq = "Origen X", valor = g and g.x[1] * f or 0 },
    { id = "y0", etq = "Origen Y", valor = g and g.y[1] * f or 0 },
  }
  if g then campos[5] = { id = "acc", etq = "Grilla", tipo = "opcion", opciones = ACCIONES, valor = 1 } end

  local firma, c_g, c_msg, c_pie
  local function vista(gc, x, y, w, h, d)
    local k = {}
    for i = 1, #d.campos do
      local f = d.campos[i]
      k[i] = (f.tipo == "opcion") and f.opt or f.buf
    end
    k = table.concat(k, "|")
    if k ~= firma then
      firma, c_g, c_msg, c_pie = k, nil, nil, nil
      local v, msg = D.valores(d)
      if not v then c_msg = msg
      elseif v.acc == 2 then c_pie = "Se quitará la grilla"
      else
        local gg, err = construir(v)
        if gg then c_g, c_pie = gg, #gg.x .. " x " .. #gg.y .. " ejes" else c_msg = err end
      end
    end
    gc:setColorRGB(255, 255, 255); gc:fillRect(x, y, w, h)
    gc:setColorRGB(150, 150, 160); gc:setPen("thin", "smooth"); gc:drawRect(x, y, w, h)
    local msg = c_msg or d.msg
    if msg then
      gc:setFont("sansserif", "r", 9); gc:setColorRGB(190, 0, 0)
      local l = D.ajustar(msg, w - 6)
      for i = 1, #l do gc:drawString(l[i], x + 4, y + 4 + (i - 1) * 12, "top") end
      return
    end
    if c_g then GR.dibujar(gc, c_g, x, y, w, h - 14) end
    gc:setFont("sansserif", "r", 7); gc:setColorRGB(60, 60, 80)
    gc:drawString(c_pie, x + 4, y + h - 12, "top")
  end

  D.form({
    titulo = "Grilla X Y (3@5 = 5, 5, 5)",
    campos = campos,
    vista = vista,
    aceptar = function(v)
      if v.acc == 2 then
        local ok, msg = ED.hacer(ED.quitar_grilla)
        if not ok then return msg end
        if GR.al_cambiar then GR.al_cambiar(false) end
        return nil
      end
      local gg, msg, sx, sy = construir(v)
      if not gg then return msg end
      local ok
      ok, msg = ED.hacer(function(m)
        local f = U.factor("long")
        return ED.set_grilla(m, sx, sy, v.x0 / f, v.y0 / f)
      end)
      if not ok then return msg end
      if GR.al_cambiar then GR.al_cambiar(true) end
      return nil
    end,
  })
end

return GR
