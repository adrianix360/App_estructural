-- core/norma.lua - Espectro de diseno: Codigo Sismico de Costa Rica 2010 (rev. 2014) o tabla del usuario.
-- cfg = { norma = "CSCR" | "tabla", zona = 1..3 (II, III, IV), sitio = 1..4, sistema = 1..5, mu, uso = 1..5 (A a E),
--         xi, comb = "CQC" | "SRSS", nm, vmin, lim (espectro propio), tabla = { {T, Sa/g}, ... }, fd (factor de deriva) }
local N = {}
N.zonas, N.sitios = { "II", "III", "IV" }, { "S1", "S2", "S3", "S4" }
-- tabla 2.3: aceleracion pico efectiva aef / g
N.aef = { { 0.20, 0.24, 0.28, 0.34 }, { 0.30, 0.33, 0.36, 0.36 }, { 0.40, 0.40, 0.44, 0.36 } }
N.mus = { 1, 1.5, 2, 3, 4, 6 }
-- tablas 4.3, 5.1, 7.1 y 7.2: mu maxima, sobrerresistencia, factor de desplazamiento y limites de deriva
N.sistemas = {
  { "Marco", mu = 6, SR = 2, alfa = 0.7, lim = 0.020, esp = 0.0125 }, { "Dual", mu = 4, SR = 2, alfa = 0.7, lim = 0.018, esp = 0.0125 },
  { "Muro", mu = 3, SR = 2, alfa = 0.7, lim = 0.010, esp = 0.0100 }, { "Voladizo", mu = 1.5, SR = 1.2, alfa = 1, lim = 0.020, esp = 0.0125 },
  { "Otros", mu = 1, SR = 1.2, alfa = 1, lim = 0.010, esp = 0.0065 } }
N.usos = { { "A Esencial", 1.25 }, { "B Riesgosa", 1.25 }, { "C Especial", 1 }, { "D Normal", 1 }, { "E Miscelánea", 0.75 } }

function N.nueva()
  return { norma = "CSCR", zona = 2, sitio = 3, sistema = 1, mu = 3, uso = 4, xi = 0.05, comb = "CQC", nm = 12,
           vmin = 0, lim = 0.014, tabla = { { 0, 0.4 }, { 0.1, 1 }, { 0.5, 1 }, { 1, 0.5 }, { 2, 0.25 }, { 4, 0.06 } }, fd = 1 }
end

function N.interpolar(t, x)
  if x <= t[1][1] then return t[1][2] end
  for i = 2, #t do
    if x <= t[i][1] then
      local a, b = t[i - 1], t[i]
      return b[1] > a[1] and a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) or b[2]
    end
  end
  return t[#t][2] * t[#t][1] / x            -- despues del ultimo punto baja como 1/T
end

local FED = require("core.fed")
local hechas = {}
-- FED de la tabla del Anexo E, lineal entre periodos; mu debe ser una de N.mus
function N.fed(c, T)
  local j, q = 1, 0
  for k = 1, #N.mus do if N.mus[k] == c.mu then j = k end end
  local id = (c.zona - 1) * 4 + c.sitio
  local t = hechas[id * 10 + j]
  if not t then
    t = {}
    for fila in FED[id]:gmatch("[^;]+") do
      local n = {}
      for v in fila:gmatch("%d+") do n[#n + 1] = tonumber(v) end
      t[#t + 1] = { n[1] / 1e4, n[j + 1] / 1000 }
    end
    hechas[id * 10 + j] = t
  end
  return N.interpolar(t, T)
end
-- parametros del codigo para esta configuracion; np = numero de pisos
function N.datos(c, np)
  local s = N.sistemas[c.sistema or 1]
  local d = { aef = N.aef[c.zona][c.sitio], I = N.usos[c.uso][2], SR = s.SR, alfa = np == 1 and 1 or s.alfa }
  d.lim = (c.uso == 1 or c.uso == 3) and s.esp or s.lim
  d.fd = d.alfa * c.mu * d.SR                 -- ec. 7-7 y 7-8
  return d
end
-- coeficiente sismico C = aef I FED / SR (ec. 5-1), en g
function N.espectro(c)
  local d = N.datos(c)
  return function(T) return d.aef * d.I * N.fed(c, T) / d.SR end
end

return N
