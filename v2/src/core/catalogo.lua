-- core/catalogo.lua: materiales y secciones calculadas por medidas (docs/modelado.md §2). Sin interfaz.
-- Unidades internas: E en kN/m2, medidas en m, A en m2, I en m4 (eje fuerte, centroidal).
--   C.materiales = { {id, nombre, E} }           C.secciones = { {id, nombre, dims = {...}} }
--   C.generar(id, d) -> { A, I, yc, h } | nil, motivo     yc = centroide desde la cara inferior
--   C.contorno(id, d) -> exterior, interior|nil   poligonos {x1,y1,...} en m (x desde el eje, y desde abajo)
local C = {}

local pi, sqrt, cos, sin = math.pi, math.sqrt, math.cos, math.sin

-- E del concreto segun 4700·√f'c (MPa)
local function concreto(fc) return 4700 * sqrt(fc) * 1000 end

C.materiales = {
  { id = "acero", nombre = "Acero", E = 200e6 },
  { id = "c21", nombre = "Concreto 21", E = concreto(21) },
  { id = "c28", nombre = "Concreto 28", E = concreto(28) },
  { id = "c35", nombre = "Concreto 35", E = concreto(35) },
  { id = "aluminio", nombre = "Aluminio", E = 70e6 },
  { id = "madera", nombre = "Madera", E = 11e6 },
}

-- dims: { clave, etiqueta, valor por omision (m) }
C.secciones = {
  { id = "rect", nombre = "Rectangular", corto = "Rect", dims = { { "b", "b base", 0.2 }, { "h", "h canto", 0.4 } } },
  { id = "circ", nombre = "Circular", corto = "Circ", dims = { { "d", "d", 0.3 } } },
  { id = "tubo", nombre = "Tubo circular", corto = "Tubo",
    dims = { { "d", "d ext.", 0.2 }, { "t", "t pared", 0.008 } } },
  { id = "tubor", nombre = "Tubo rectangular", corto = "Caja",
    dims = { { "b", "b base", 0.15 }, { "h", "h canto", 0.25 }, { "t", "t pared", 0.008 } } },
  { id = "i", nombre = "Perfil I", corto = "I",
    dims = { { "h", "h canto", 0.3 }, { "bf", "bf ala", 0.15 }, { "tf", "tf ala", 0.012 }, { "tw", "tw alma", 0.008 } } },
  { id = "t", nombre = "Perfil T", corto = "T",
    dims = { { "h", "h canto", 0.3 }, { "bf", "bf ala", 0.2 }, { "tf", "tf ala", 0.05 }, { "tw", "tw alma", 0.08 } } },
}

function C.seccion(id)
  for i = 1, #C.secciones do
    if C.secciones[i].id == id then return C.secciones[i] end
  end
end

function C.generar(id, d)
  local def = C.seccion(id)
  if not def then return nil, "Sección desconocida" end
  for i = 1, #def.dims do
    local v = d[def.dims[i][1]]
    if not (type(v) == "number" and v > 0 and v < 100) then
      return nil, "Las medidas deben ser mayores que 0"
    end
  end
  local A, I, yc, h
  if id == "rect" then
    h = d.h
    A, I, yc = d.b * h, d.b * h ^ 3 / 12, h / 2
  elseif id == "circ" then
    h = d.d
    A, I, yc = pi * h * h / 4, pi * h ^ 4 / 64, h / 2
  elseif id == "tubo" then
    if 2 * d.t >= d.d then return nil, "La pared t debe ser menor que d/2" end
    h = d.d
    local di = h - 2 * d.t
    A, I, yc = pi * (h * h - di * di) / 4, pi * (h ^ 4 - di ^ 4) / 64, h / 2
  elseif id == "tubor" then
    if 2 * d.t >= d.b or 2 * d.t >= d.h then return nil, "La pared t es demasiado gruesa" end
    h = d.h
    local bi, hi = d.b - 2 * d.t, h - 2 * d.t
    A, I, yc = d.b * h - bi * hi, (d.b * h ^ 3 - bi * hi ^ 3) / 12, h / 2
  elseif id == "i" then
    h = d.h
    if 2 * d.tf >= h then return nil, "Las alas no caben: tf debe ser menor que h/2" end
    if d.tw > d.bf then return nil, "El alma tw no puede ser más ancha que el ala" end
    local hw = h - 2 * d.tf
    A = 2 * d.bf * d.tf + hw * d.tw
    I, yc = (d.bf * h ^ 3 - (d.bf - d.tw) * hw ^ 3) / 12, h / 2
  else
    h = d.h
    if d.tf >= h then return nil, "El ala tf debe ser menor que h" end
    if d.tw > d.bf then return nil, "El alma tw no puede ser más ancha que el ala" end
    local hw = h - d.tf
    local Af, Aw = d.bf * d.tf, d.tw * hw
    A = Af + Aw
    yc = (Af * (h - d.tf / 2) + Aw * hw / 2) / A
    I = d.bf * d.tf ^ 3 / 12 + Af * (h - d.tf / 2 - yc) ^ 2 + d.tw * hw ^ 3 / 12 + Aw * (hw / 2 - yc) ^ 2
  end
  return { A = A, I = I, yc = yc, h = h }
end

local function circulo(d, y0)
  local p = {}
  for k = 0, 24 do
    local a = 2 * pi * k / 24
    p[#p + 1] = d / 2 * cos(a)
    p[#p + 1] = y0 + d / 2 * sin(a)
  end
  return p
end

local function rect(b, y0, y1)
  return { -b / 2, y0, b / 2, y0, b / 2, y1, -b / 2, y1, -b / 2, y0 }
end

function C.contorno(id, d)
  if id == "rect" then return rect(d.b, 0, d.h)
  elseif id == "circ" then return circulo(d.d, d.d / 2)
  elseif id == "tubo" then return circulo(d.d, d.d / 2), circulo(d.d - 2 * d.t, d.d / 2)
  elseif id == "tubor" then return rect(d.b, 0, d.h), rect(d.b - 2 * d.t, d.t, d.h - d.t)
  end
  local a, w, h, tf = d.bf / 2, d.tw / 2, d.h, d.tf
  if id == "i" then
    return { -a, 0, a, 0, a, tf, w, tf, w, h - tf, a, h - tf, a, h, -a, h, -a, h - tf, -w, h - tf,
             -w, tf, -a, tf, -a, 0 }
  end
  return { -w, 0, w, 0, w, h - tf, a, h - tf, a, h, -a, h, -a, h - tf, -w, h - tf, -w, 0 }
end

return C
