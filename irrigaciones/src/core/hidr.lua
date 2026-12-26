-- core/hidr.lua - Hidraulica basica: canales, tuberias, resalto y utilidades numericas. Todo en m, s y kN.
local U = require("core.unid")
local H = {}
local sqrt, max, min, pi = math.sqrt, math.max, math.min, math.pi

H.MES = { "Ene", "Feb", "Mar", "Abr", "May", "Jun", "Jul", "Ago", "Set", "Oct", "Nov", "Dic" }
H.M1 = { "E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D" }
H.DIAS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }

-- raiz de f creciente o decreciente entre a y b (con cambio de signo); nil si no hay
function H.raiz(f, a, b)
  local fa, fb = f(a), f(b)
  if fa == 0 then return a elseif fb == 0 then return b end
  if fa ~= fa or fb ~= fb or fa * fb > 0 then return nil end
  for _ = 1, 70 do
    local m = (a + b) / 2
    local fm = f(m)
    if fa * fm <= 0 then b = m else a, fa = m, fm end
  end
  return (a + b) / 2
end
-- redondeo hacia arriba a un multiplo
function H.arriba(v, m) return math.ceil(v / m - 1e-9) * m end

-- ------------------------------------------------------------- canal trapezoidal: b, z, y
function H.sec(b, z, y) return (b + z * y) * y, b + 2 * y * sqrt(1 + z * z), b + 2 * z * y end      -- area, perimetro, espejo
function H.manning(b, z, y, n, S) local A, P = H.sec(b, z, y); return A * (A / P) ^ (2 / 3) * sqrt(S) / n end
local function crece(f) local y = 1; while f(y) < 0 and y < 1e4 do y = y * 2 end; return H.raiz(f, 1e-9, y) end
function H.yn(Q, b, z, n, S) return crece(function(y) return H.manning(b, z, y, n, S) - Q end) end
function H.yc(Q, b, z) return crece(function(y) local A, _, T = H.sec(b, z, y); return sqrt(U.g * A ^ 3 / T) - Q end) end
function H.E(Q, b, z, y) local A = H.sec(b, z, y); return y + (Q / A) ^ 2 / (2 * U.g) end
function H.F(Q, b, z, y) local A, _, T = H.sec(b, z, y); return Q / A / sqrt(U.g * A / T) end
-- estado de un canal en flujo normal
function H.canal(Q, b, z, n, S)
  local y = H.yn(Q, b, z, n, S)
  local A, P, T = H.sec(b, z, y)
  local v = Q / A
  return { y = y, A = A, P = P, T = T, v = v, hv = v * v / 2 / U.g, E = y + v * v / 2 / U.g, F = v / sqrt(U.g * A / T), yc = H.yc(Q, b, z) }
end

-- tirante supercritico rectangular con energia E y caudal unitario q; nil si E no alcanza
function H.y1(E, q, fi)
  fi = fi or 1
  local yc = (q * q / U.g) ^ (1 / 3)
  local function f(y) return y + (q / (fi * y)) ^ 2 / (2 * U.g) - E end
  if f(yc) > 0 then return nil end
  return H.raiz(f, 1e-6, yc)
end
function H.y2(y1, F) return y1 / 2 * (sqrt(1 + 8 * F * F) - 1) end

-- ------------------------------------------------------------- tuberias
H.PULG = { 2, 3, 4, 6, 8, 10, 12, 15, 18, 21, 24, 27, 30, 33, 36, 42, 48, 54, 60, 66, 72, 78, 84, 96, 108, 120 }
-- menor diametro comercial (pulgadas de la lista) mayor o igual que D en metros
function H.comercial(D, lista)
  for _, p in ipairs(lista or H.PULG) do if p * 0.0254 >= D - 1e-6 then return p * 0.0254, p end end
  return D, nil
end
-- pendiente de friccion: Hazen-Williams, Manning y Darcy (Colebrook)
function H.hazen(Q, D, C) return 10.674 * Q ^ 1.852 / (C ^ 1.852 * D ^ 4.871) end
function H.mann_t(Q, D, n) return 10.294 * n * n * Q * Q / D ^ (16 / 3) end
H.NU = 1.0e-6
function H.fcole(v, D, e, nu)
  local Re = v * D / (nu or H.NU)
  if Re < 2000 then return 64 / Re, Re end
  local x = 7
  for _ = 1, 30 do x = -2 * math.log(e / D / 3.7 + 2.51 * x / Re) / math.log(10) end
  return 1 / (x * x), Re
end
function H.darcy(Q, D, e) local v = 4 * Q / (pi * D * D); local f, Re = H.fcole(v, D, e); return f * v * v / (2 * U.g * D), f, Re end

-- factor de Christiansen para N salidas; m = exponente del caudal; medio = primera salida a media separacion
function H.christ(N, m, medio)
  local F = 1 / (m + 1) + 1 / (2 * N) + sqrt(m - 1) / (6 * N * N)
  if medio then F = (2 * N * F - 1) / (2 * N - 1) end
  return F
end
-- presiones a lo largo de un lateral con caudal igual en cada salida.
-- J(q): pendiente de friccion; s: separacion; s1: distancia a la primera; p0: presion en la entrada; dz: desnivel total (+ sube)
function H.lateral(N, q, s, s1, p0, dz, J)
  local L = s1 + (N - 1) * s
  local p, x, pts, xs = p0, 0, {}, {}
  for i = 1, N do
    local d = i == 1 and s1 or s
    p = p - J((N - i + 1) * q) * d - dz * d / L
    x = x + d
    pts[i], xs[i] = p, x
  end
  return pts, xs, L
end

-- poza segun el numero de Froude (USBR). Devuelve tipo, factor de tirante de aguas abajo y longitud
function H.poza(op, F, v1, y1, y2)
  local t = op
  if op == 1 then t = F < 1.7 and 0 or F < 2.5 and 2 or F < 4.5 and 5 or v1 <= 18 and 4 or 3 end
  if t == 0 then return "sin poza", 1, 0, "0" end
  if t == 2 then return "Resalto libre 6(y2 − y1)", 1, 6 * (y2 - y1), "6 (y2 − y1)" end
  if t == 3 then return "USBR tipo II", 1.05, 4.3 * y2, "4.3 y2" end
  if t == 4 then return "USBR tipo III", 1, 2.7 * y2, "2.7 y2" end
  if t == 5 then return "USBR tipo IV", 1.1, 6.1 * y2, "6.1 y2" end
  return "SAF", 1, 4.5 * y2 / F ^ 0.76, "4.5 y2/F1^0.76"
end
H.POZAS = { "Según Froude", "6 (y2 − y1)", "USBR tipo II", "USBR tipo III", "USBR tipo IV", "SAF" }
return H
