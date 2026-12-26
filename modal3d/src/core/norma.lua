-- core/norma.lua - Espectro de diseno: Codigo Sismico de Costa Rica 2010 (rev. 2014) o tabla del usuario.
-- cfg = { norma = "CSCR" | "tabla", zona = 1..3 (II, III, IV), sitio = 1..4, mu, SR, I, uso = "A".."E",
--         xi, comb = "CQC" | "SRSS", nm, vmin, alfa, lim, tabla = { {T, Sa/g}, ... }, fd (factor de deriva) }
local N = {}
N.zonas, N.sitios = { "II", "III", "IV" }, { "S1", "S2", "S3", "S4" }
-- tabla 2.3: aceleracion pico efectiva aef / g
N.aef = { { 0.20, 0.24, 0.28, 0.34 }, { 0.30, 0.33, 0.36, 0.36 }, { 0.40, 0.40, 0.44, 0.36 } }
N.mus = { 1, 1.5, 2, 3, 4, 6 }
N.usos = { { "A Esencial", 1.25 }, { "B Riesgosa", 1.25 }, { "C Especial", 1 }, { "D Normal", 1 }, { "E Miscelánea", 0.75 } }

function N.nueva()
  return { norma = "CSCR", zona = 2, sitio = 3, mu = 3, SR = 2, uso = 4, xi = 0.05, comb = "CQC", nm = 12,
           vmin = 0, alfa = 1, lim = 0.014, tabla = { { 0, 0.4 }, { 0.1, 1 }, { 0.5, 1 }, { 1, 0.5 }, { 2, 0.25 }, { 4, 0.06 } }, fd = 1 }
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

return N
