-- core/seccion.lua - Propiedades de la seccion por su forma (m). Todas se arman con rectangulos o circulos.
--   S.props(s) -> { A, I, Av, h, yb }    yb = del centroide a la fibra inferior
-- s = { forma, b, h, tf, tw, gir = true (girada 90 grados) }  o  { forma = "datos", A, I, Av, h }
local S = {}
S.formas = { "rect", "circ", "tubo", "cajon", "I", "T", "C", "L", "datos" }
S.nombres = { rect = "Rectangular", circ = "Circular", tubo = "Tubo circular", cajon = "Cajón", I = "Perfil I / H", T = "Perfil T", C = "Canal C", L = "Angular L", datos = "Por A e I" }

-- lista de rectangulos { ancho, alto, x del centro, y del centro }
function S.partes(s)
  local b, h, tf, tw = s.b, s.h, s.tf or 0, s.tw or 0
  if s.forma == "I" then return { { b, tf, 0, tf / 2 }, { tw, h - 2 * tf, 0, h / 2 }, { b, tf, 0, h - tf / 2 } }
  elseif s.forma == "T" then return { { tw, h - tf, 0, (h - tf) / 2 }, { b, tf, 0, h - tf / 2 } }
  elseif s.forma == "C" then return { { b, tf, b / 2, tf / 2 }, { tw, h - 2 * tf, tw / 2, h / 2 }, { b, tf, b / 2, h - tf / 2 } }
  elseif s.forma == "L" then return { { b, tf, b / 2, tf / 2 }, { tw, h - tf, tw / 2, (h + tf) / 2 } } end
  return { { b, h, 0, h / 2 } }
end

function S.props(s)
  local pi = math.pi
  if s.forma == "datos" then return { A = s.A, I = s.I, Av = s.Av and s.Av > 0 and s.Av or nil, h = s.h or 0.3, yb = (s.h or 0.3) / 2 } end
  if s.forma == "circ" or s.forma == "tubo" then
    local d = s.h
    local d1 = s.forma == "tubo" and d - 2 * s.tw or 0
    local A = pi * (d * d - d1 * d1) / 4
    return { A = A, I = pi * (d ^ 4 - d1 ^ 4) / 64, Av = A * (d1 > 0 and 0.5 or 0.9), h = d, yb = d / 2 }
  end
  if s.forma == "cajon" then
    local b, h = s.gir and s.h or s.b, s.gir and s.b or s.h
    local tf, tw = s.gir and s.tw or s.tf, s.gir and s.tf or s.tw
    return { A = b * h - (b - 2 * tw) * (h - 2 * tf), I = (b * h ^ 3 - (b - 2 * tw) * (h - 2 * tf) ^ 3) / 12, Av = 2 * tw * h, h = h, yb = h / 2 }
  end
  local A, x, y = 0, 0, 0
  local P = S.partes(s)
  for i = 1, #P do local p = P[i]; local a = p[1] * p[2]; A, x, y = A + a, x + a * p[3], y + a * p[4] end
  x, y = x / A, y / A
  local Ix, Iy, xm = 0, 0, 1 / 0
  for i = 1, #P do
    local p = P[i]
    local a = p[1] * p[2]
    Ix = Ix + p[1] * p[2] ^ 3 / 12 + a * (p[4] - y) ^ 2
    Iy = Iy + p[2] * p[1] ^ 3 / 12 + a * (p[3] - x) ^ 2
    xm = math.min(xm, p[3] - p[1] / 2)
  end
  local r = s.forma == "rect"
  if s.gir then
    return { A = A, I = Iy, Av = r and A * 5 / 6 or (s.forma == "I" or s.forma == "C") and 2 * s.b * s.tf or s.b * s.tf, h = s.b, yb = x - xm }
  end
  return { A = A, I = Ix, Av = r and A * 5 / 6 or s.h * s.tw, h = s.h, yb = y }
end

-- nil si las medidas sirven; si no, el motivo
function S.revisar(s)
  if s.forma == "datos" then return not (s.A > 0 and s.I > 0) and "A e I deben ser mayores que 0" or nil end
  if s.h <= 0 or s.b <= 0 then return "Las medidas deben ser mayores que 0" end
  if s.forma == "rect" or s.forma == "circ" then return end
  if s.tw <= 0 or s.tf <= 0 then return "Los espesores deben ser mayores que 0" end
  local dos = (s.forma == "T" or s.forma == "L") and 1 or 2
  if s.forma == "tubo" then return 2 * s.tw >= s.h and "El espesor no cabe en el tubo" or nil end
  if dos * s.tf >= s.h or (s.forma == "cajon" and 2 or 1) * s.tw >= s.b then return "Los espesores no caben en la sección" end
end
return S
