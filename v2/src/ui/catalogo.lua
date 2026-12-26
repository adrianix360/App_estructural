-- ui/catalogo.lua - Dialogo "Material y sección" con vista previa. Geometria en core/catalogo.
--   CAT.abrir(props, aplicar)  props = {mat, E} actuales; aplicar(p) recibe {E, A, I, h, sec, mat}
--   CAT.memoria                ultimas medidas por seccion (sesion, en m)
local D = require("ui.dialogo")
local U = require("ui.unidades")
local C = require("core.catalogo")

local CAT = {}

local floor, min, max = math.floor, math.min, math.max

CAT.memoria = {}

local function dims_de(def, v)
  local d = {}
  for i = 1, #def.dims do
    local k = def.dims[i][1]
    d[k] = U.a_interna("canto", v[k])
  end
  return d
end

-- nombre corto de la seccion en las unidades vigentes: "Rect 20x40 cm"
function CAT.nombre(def, d)
  local t = {}
  for i = 1, #def.dims do t[i] = U.num(U.de_interna("canto", d[def.dims[i][1]]), 3) end
  return def.corto .. " " .. table.concat(t, "x") .. " " .. U.etiqueta("canto")
end

-- propiedades que resultan de los valores del formulario, o nil, motivo
function CAT.calcular(def, v)
  local d = dims_de(def, v)
  local s, msg = C.generar(def.id, d)
  if not s then return nil, msg end
  if v.E < 0 then return nil, "E no puede ser negativo" end
  local mat = C.materiales[v.mat]
  local E = mat.E
  local nombre = mat.nombre
  if v.E > 0 then E, nombre = U.a_interna("E", v.E), nil end     -- E escrito a mano
  return { E = E, A = s.A, I = s.I, h = s.h, yc = s.yc, sec = CAT.nombre(def, d), mat = nombre,
           ks = C.kappa(def.id, d) }, nil, d
end

local col = require("ui.tema").col

local function poligono(gc, p, sp)
  local q = {}
  for i = 1, #p, 2 do
    q[i], q[i + 1] = sp(p[i], p[i + 1])
  end
  return q
end

local function dibujar(gc, def, d, p, x, y, w, h)
  local ext, int = C.contorno(def.id, d)
  local ancho = 0
  for i = 1, #ext, 2 do ancho = max(ancho, 2 * math.abs(ext[i])) end
  local lineas = {
    "A=" .. U.txt("A", p.A),
    "I=" .. U.txt("I", p.I),
    "yc=" .. U.txt("canto", p.yc) .. "  h=" .. U.txt("canto", p.h),
    "E=" .. U.txt("E", p.E),
  }
  local hp = #lineas * 11 + 2
  local aw, ah = w - 20, h - hp - 10
  local k = min(aw / ancho, ah / p.h)
  local cx, y0 = x + w / 2, y + 5 + (ah + p.h * k) / 2
  local function sp(px, py) return floor(cx + px * k + 0.5), floor(y0 - py * k + 0.5) end
  col(gc, 185, 195, 215); gc:fillPolygon(poligono(gc, ext, sp))
  col(gc, 20, 40, 90); gc:drawPolyLine(poligono(gc, ext, sp))
  if int then
    col(gc, 255, 255, 255); gc:fillPolygon(poligono(gc, int, sp))
    col(gc, 20, 40, 90); gc:drawPolyLine(poligono(gc, int, sp))
  end
  -- eje centroidal
  local ex, ey = sp(0, p.yc)
  col(gc, 200, 0, 0)
  for i = -floor(ancho * k / 2) - 6, floor(ancho * k / 2) + 2, 7 do gc:drawLine(ex + i, ey, ex + i + 4, ey) end
  gc:setFont("sansserif", "r", 7); col(gc, 30, 30, 50)
  for i = 1, #lineas do gc:drawString(lineas[i], x + 4, y + h - hp + (i - 1) * 11, "top") end
end

local function formulario(def, props, aplicar)
  local mem = D.vigente(CAT.memoria[def.id])
  local nombres, imat = {}, CAT.memoria.mat or 1
  for i = 1, #C.materiales do
    nombres[i] = C.materiales[i].nombre
    if C.materiales[i].nombre == props.mat then imat = i end
  end
  local campos = {
    { id = "mat", etq = "Material", tipo = "opcion", opciones = nombres, valor = imat },
    { id = "E", etq = "E (0=mat.)", valor = 0 },
  }
  for i = 1, #def.dims do
    local k = def.dims[i]
    campos[#campos + 1] = { id = k[1], etq = k[2] .. " (" .. U.etiqueta("canto") .. ")",
                            valor = U.de_interna("canto", mem[k[1]] or U.canto_def(k[3])) }
  end

  local function vista(gc, x, y, w, h, d)
    col(gc, 255, 255, 255); gc:fillRect(x, y, w, h)
    col(gc, 150, 150, 160); gc:setPen("thin", "smooth"); gc:drawRect(x, y, w, h)
    local v, msg = D.valores(d)
    local p, dims
    if v then p, msg, dims = CAT.calcular(def, v) end
    msg = d.msg or msg
    if not p then
      gc:setFont("sansserif", "r", 9); col(gc, 190, 0, 0)
      local l = D.ajustar(msg, w - 6)
      for i = 1, #l do gc:drawString(l[i], x + 4, y + 4 + (i - 1) * 12, "top") end
      return
    end
    dibujar(gc, def, dims, p, x, y, w, h)
  end

  D.form({
    titulo = "Sección: " .. def.nombre,
    campos = campos,
    vista = vista,
    aceptar = function(v, dlg)
      local p, msg, d = CAT.calcular(def, v)
      if not p then return msg end
      D.memorizar(dlg, d, mem)
      CAT.memoria[def.id] = d
      CAT.memoria.mat = v.mat
      p.yc = nil
      return aplicar(p)
    end,
  })
end

function CAT.abrir(props, aplicar)
  local items = {}
  for i = 1, #C.secciones do items[i] = C.secciones[i].nombre end
  D.menu({
    titulo = "Catálogo: tipo de sección",
    items = items,
    ancho = 230,
    elegir = function(k) formulario(C.secciones[k], props, aplicar) end,
  })
end

return CAT
