-- ui/tema.lua - El unico modulo que llama a setColorRGB. Los demas dan el color del tema claro.
--   T.col(gc, r, g, b)    claro: ese color; oscuro: su traduccion (tabla y, si falta, regla)
--   T.fijo(gc, r, g, b)   igual en los dos temas (texto blanco sobre barra de titulo o seleccion)
--   T.poner(oscuro)       cambia de tema (preferencia del documento; no es parte del modelo)
local T = { oscuro = false }

local floor = math.floor

-- { claro r, g, b,   oscuro r, g, b }
local TABLA = {
  -- superficies
  { 255, 255, 255, 18, 20, 26 }, { 247, 247, 252, 30, 33, 42 }, { 236, 238, 244, 32, 35, 45 },
  { 226, 229, 236, 36, 40, 51 }, { 200, 204, 215, 24, 26, 33 }, { 225, 225, 232, 40, 44, 56 },
  { 222, 226, 232, 62, 68, 84 }, { 190, 218, 255, 24, 46, 86 }, { 205, 228, 255, 34, 56, 98 },
  { 208, 226, 250, 30, 52, 88 }, { 185, 195, 215, 46, 58, 88 }, { 120, 120, 135, 0, 0, 0 },
  -- textos, barras, nodos y apoyos
  { 0, 0, 0, 240, 242, 246 }, { 20, 20, 20, 232, 234, 240 }, { 25, 25, 35, 228, 230, 238 },
  { 20, 20, 32, 240, 242, 248 }, { 20, 20, 30, 218, 222, 234 }, { 30, 30, 42, 218, 222, 234 },
  { 30, 30, 50, 218, 222, 234 }, { 60, 60, 80, 190, 194, 210 }, { 55, 55, 68, 180, 186, 204 },
  { 90, 90, 110, 170, 175, 195 }, { 20, 40, 90, 150, 170, 215 },
  -- rejilla (tenue), ejes, bordes y grises
  { 234, 234, 238, 40, 43, 53 }, { 140, 140, 152, 125, 130, 148 }, { 120, 120, 132, 160, 164, 180 },
  { 150, 150, 160, 150, 154, 170 }, { 150, 155, 170, 112, 118, 142 }, { 190, 190, 202, 105, 108, 124 },
  -- seleccion y acentos
  { 0, 105, 230, 80, 165, 255 }, { 90, 150, 235, 70, 130, 205 }, { 0, 80, 160, 125, 185, 255 },
  { 0, 90, 200, 120, 180, 255 }, { 0, 90, 190, 35, 112, 215 }, { 0, 70, 140, 55, 116, 200 },
  -- cargas, verdes, errores y grilla
  { 225, 100, 0, 255, 145, 40 }, { 225, 120, 0, 255, 155, 50 }, { 0, 140, 50, 70, 205, 115 },
  { 20, 120, 40, 90, 200, 110 }, { 190, 0, 0, 255, 110, 110 }, { 200, 0, 0, 255, 90, 90 },
  { 110, 185, 180, 60, 140, 135 }, { 0, 110, 105, 100, 210, 200 },
  -- diagramas N, V, M, deformada y reacciones, y el rayado de N, V, M
  { 140, 50, 190, 200, 135, 255 }, { 215, 30, 30, 255, 105, 105 }, { 20, 70, 225, 90, 165, 255 },
  { 0, 150, 60, 70, 210, 125 }, { 205, 0, 165, 255, 90, 230 },
  { 214, 184, 232, 128, 94, 165 }, { 244, 176, 176, 165, 80, 84 }, { 172, 194, 248, 70, 105, 180 },
}

local OSCURO = {}
for i = 1, #TABLA do
  local c = TABLA[i]
  OSCURO[c[1] * 65536 + c[2] * 256 + c[3]] = { c[4], c[5], c[6] }
end

-- color sin papel definido: los claros se vuelven superficie oscura y los oscuros se aclaran
local function regla(r, g, b)
  local y = 0.3 * r + 0.6 * g + 0.1 * b
  local function f(v)
    if y > 170 then return floor(v * 0.12 + 12) end
    if y < 140 then return floor(v + (255 - v) * 0.55) end
    return v
  end
  return { f(r), f(g), f(b) }
end

function T.col(gc, r, g, b)
  if T.oscuro then
    local k = r * 65536 + g * 256 + b
    local c = OSCURO[k]
    if not c then c = regla(r, g, b); OSCURO[k] = c end     -- se calcula una sola vez
    r, g, b = c[1], c[2], c[3]
  end
  gc:setColorRGB(r, g, b)
end

function T.fijo(gc, r, g, b) gc:setColorRGB(r, g, b) end

function T.poner(oscuro) T.oscuro = oscuro and true or false end

return T
