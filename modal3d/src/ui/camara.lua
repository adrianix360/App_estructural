-- ui/camara.lua - Camara: vista 3D en perspectiva suave y vistas planas (planta y elevaciones).
--   C.modo = "3D" | "XY" | "XZ" | "YZ"   C.plano = cota o eje de la vista plana
--   C.p(x, y, z) -> px, py, prof (mayor = mas cerca)     C.encuadrar(m)     C.zoom(f, x, y)   C.mover(dx, dy)
--   C.girar(daz, del)    C.en_plano(x, y, z)    C.ver sube con cada cambio
local C = { modo = "3D", az = -55, el = 25, s = 20, ox = 150, oy = 110, cx = 0, cy = 0, cz = 0, D = 60, ver = 0, plano = 0,
            x0 = 0, y0 = 16, w = 300, h = 180 }
local sin, cos, pi, floor = math.sin, math.cos, math.pi, math.floor
local sa, ca, se, ce

local function prep()
  local a, e = C.az * pi / 180, C.el * pi / 180
  sa, ca, se, ce = sin(a), cos(a), sin(e), cos(e)
  C.ver = C.ver + 1
end
prep()
C.prep = prep

function C.p(x, y, z)
  local m, s = C.modo, C.s
  if m == "3D" then
    x, y, z = x - C.cx, y - C.cy, z - C.cz
    -- derecha = (-sa, ca); hacia el observador = (ca ce, sa ce, se)
    local r, t = -sa * x + ca * y, ca * x + sa * y
    local up, d = z * ce - t * se, t * ce + z * se
    local k = s * C.D / (C.D - d)
    if k < 0 or k > 20 * s then k = 20 * s end
    return floor(C.ox + r * k + 0.5), floor(C.oy - up * k + 0.5), d
  elseif m == "XY" then return floor(C.ox + (x - C.cx) * s + 0.5), floor(C.oy - (y - C.cy) * s + 0.5), z
  elseif m == "XZ" then return floor(C.ox + (x - C.cx) * s + 0.5), floor(C.oy - (z - C.cz) * s + 0.5), -y end
  return floor(C.ox + (y - C.cy) * s + 0.5), floor(C.oy - (z - C.cz) * s + 0.5), x
end

function C.en_plano(x, y, z)
  local m = C.modo
  if m == "3D" then return true end
  local v = m == "XY" and z or (m == "XZ" and y or x)
  return math.abs(v - C.plano) < 1e-3
end

function C.encuadrar(m)
  local a, b = { 1 / 0, 1 / 0, 1 / 0 }, { -1 / 0, -1 / 0, -1 / 0 }
  local function pt(x, y, z)
    local p = { x, y, z }
    for d = 1, 3 do a[d], b[d] = math.min(a[d], p[d]), math.max(b[d], p[d]) end
  end
  for n = 1, #m.nudos do local o = m.nudos[n]; pt(o[1], o[2], o[3]) end
  if #m.nudos < 2 then
    for _, x in ipairs(m.ejes.x) do for _, y in ipairs(m.ejes.y) do pt(x, y, 0); pt(x, y, m.pisos[#m.pisos] and m.pisos[#m.pisos].z or 0) end end
  end
  if a[1] > b[1] then a, b = { 0, 0, 0 }, { 6, 6, 3 } end
  C.cx, C.cy, C.cz = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2
  local r = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2 + (b[3] - a[3]) ^ 2)
  C.D = math.max(3 * r, 5)
  C.s, C.ox, C.oy = 10, 0, 0
  prep()
  -- escala para que la caja quepa
  local for_ = 1
  for _ = 1, 3 do
    local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
    for i = 0, 7 do
      local x, y = C.p(i % 2 == 0 and a[1] or b[1], floor(i / 2) % 2 == 0 and a[2] or b[2], i < 4 and a[3] or b[3])
      x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
    end
    for_ = math.min((C.w - 56) / math.max(x1 - x0, 1), (C.h - 66) / math.max(y1 - y0, 1))
    C.s = math.max(0.5, math.min(C.s * for_, 400))
    C.ox = floor(C.ox + C.x0 + C.w / 2 - (x0 + x1) / 2)
    C.oy = floor(C.oy + C.y0 + C.h / 2 - (y0 + y1) / 2 + 8)
  end
  -- centrar con la escala final
  local x0, x1, y0, y1 = 1 / 0, -1 / 0, 1 / 0, -1 / 0
  for i = 0, 7 do
    local x, y = C.p(i % 2 == 0 and a[1] or b[1], floor(i / 2) % 2 == 0 and a[2] or b[2], i < 4 and a[3] or b[3])
    x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
  end
  C.ox = floor(C.ox + C.x0 + C.w / 2 - (x0 + x1) / 2)
  C.oy = floor(C.oy + C.y0 + C.h / 2 - (y0 + y1) / 2 + 8)
  C.ver = C.ver + 1
end

function C.zoom(f, x, y)
  x, y = x or C.x0 + C.w / 2, y or C.y0 + C.h / 2
  local s = math.max(0.5, math.min(C.s * f, 800))
  f = s / C.s
  C.s, C.ox, C.oy = s, floor(x + (C.ox - x) * f), floor(y + (C.oy - y) * f)
  C.ver = C.ver + 1
end
function C.mover(dx, dy) C.ox, C.oy = C.ox + dx, C.oy + dy; C.ver = C.ver + 1 end
function C.girar(a, e)
  C.az = (C.az + a) % 360
  C.el = math.max(-10, math.min(89, C.el + e))
  prep()
end
return C
