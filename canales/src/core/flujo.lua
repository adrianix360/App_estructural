-- core/flujo.lua - Hidráulica de una sección: conductancia, tirantes normal y crítico, energía y fuerza específica.
-- d trae la sección (core/secc) y Q, n o C, l (ley), S y al (α). Todo en m y s.
local M = require("core.mate")
local U = require("ui.unidades")
local S = require("core.secc")
local F = {}
local sqrt, abs, max, min = math.sqrt, math.abs, math.max, math.min
F.leyes = { "Manning", "Chézy" }
F.TN = { { "PVC, vidrio", 0.010 }, { "Concreto liso", 0.012 }, { "Concreto afinado", 0.013 }, { "Concreto sin afinar", 0.017 }, { "Mampostería", 0.025 },
  { "Metal corrugado", 0.024 }, { "Tierra limpia y recta", 0.022 }, { "Tierra con maleza corta", 0.027 }, { "Tierra con maleza densa", 0.035 }, { "Grava", 0.025 },
  { "Roca lisa", 0.035 }, { "Roca irregular", 0.040 }, { "Río limpio y recto", 0.030 }, { "Río con piedras y pozas", 0.045 }, { "Llanura con pasto", 0.035 }, { "Llanura con arbustos", 0.070 } }
-- campos usuales; def = valores del ejemplo; quita = claves que no van
function F.campos(def, quita)
  local L = {
    { "Q", "Caudal Q", "q", 6, pos = true },
    { "l", "Ley", F.leyes, 1 },
    { "n", "n de Manning", nil, 0.025, pos = true, max = 1, si = function(d) return d.l == 1 end, valores = F.TN, desc = "V: tabla de valores" },
    { "C", "C de Chézy", "chezy", 50, pos = true, si = function(d) return d.l == 2 end },
    { "S", "Pendiente S0", nil, 0.015, desc = "Pendiente del fondo, m/m" },
    { "al", "α Coriolis", nil, 1, min = 1, max = 3 },
  }
  local T = {}
  for _, c in ipairs(L) do
    if def and def[c[1]] ~= nil then c[4] = def[c[1]] end
    if not (quita and quita:find("," .. c[1] .. ",", 1, true)) then T[#T + 1] = c end
  end
  return T
end
function F.une(...) local T = {}; for _, L in ipairs({ ... }) do for _, c in ipairs(L) do T[#T + 1] = c end end; return T end

-- conductancia K (Q = K·√S), α, β y subsecciones
function F.K(d, s, y)
  if s.t == 15 then
    local L = s:partes(y, d.n or 0.03, d.nc or 1)
    local K, A, a, b = 0, 0, 0, 0
    for _, q in ipairs(L) do
      if q.A > 0 and q.P > 0 then
        q.R = q.A / q.P
        q.K = d.l == 2 and d.C * q.A * sqrt(q.R) or q.A * q.R ^ (2 / 3) / q.n
        K, A, a, b = K + q.K, A + q.A, a + q.K ^ 3 / q.A ^ 2, b + q.K ^ 2 / q.A
      else q.K = 0 end
    end
    if K <= 0 then return 0, 1, 1, L end
    return K, a * A * A / K ^ 3, b * A / K ^ 2, L
  end
  local A, P = s:geo(y)
  if A <= 0 then return 0, 1, 1 end
  return d.l == 2 and d.C * A * sqrt(A / P) or A * (A / P) ^ (2 / 3) / d.n, 1, 1
end
local function crit(d, s) return s.t == 15 and s.ns > 1 and d.cr or 1 end
function F.alfa(d, s, y) if crit(d, s) == 2 then local _, a = F.K(d, s, y); return a end; return d.al or 1 end
function F.beta(d, s, y) if crit(d, s) == 3 then local _, _, b = F.K(d, s, y); return b end; return 1 end
function F.E(d, s, Q, y) local A = s:geo(y); return y + F.alfa(d, s, y) * Q * Q / (2 * U.g() * A * A) end
function F.M(d, s, Q, y) local A, _, _, I = s:geo(y); return F.beta(d, s, y) * Q * Q / (U.g() * A) + I end
function F.Sf(d, s, Q, y) local K = F.K(d, s, y); return (Q / K) ^ 2 end
-- cuadrado del número de Froude, según el criterio elegido
function F.fr2(d, s, Q, y)
  local A, _, T = s:geo(y)
  local c = crit(d, s)
  if c == 1 then return (d.al or 1) * Q * Q * T / (U.g() * A ^ 3) end
  local h = max(1e-6, 1e-4 * y)
  if c == 2 then return 1 - (F.E(d, s, Q, y + h) - F.E(d, s, Q, y - h)) / (2 * h) end
  return 1 - (F.M(d, s, Q, y + h) - F.M(d, s, Q, y - h)) / (2 * h * A)
end
function F.regimen(fr) return abs(fr - 1) < 5e-4 and "crítico" or fr < 1 and "subcrítico" or "supercrítico" end
function F.tope(s) return s.ymax and s.ymax * (s.cerrada and 0.99999 or 1) end
-- altura desde la que f (positiva cerca del fondo) ya cambió de signo, en canales sin tope
local function abre(s, f)
  if s.ymax then return F.tope(s) end
  local y = 0.25
  while f(y) > 0 and y < 5000 do y = y * 2 end
  return y
end
-- tirantes normales: lista creciente; Kmax si el caudal no cabe
function F.normal(d, s, Q, S0, it)
  if S0 <= 0 then return {} end
  local K0 = Q / sqrt(S0)
  local function f(y) return K0 - F.K(d, s, y) end
  local top = abre(s, f)
  if not s.ymax then
    local y = M.illinois(f, top > 0.25 and top / 2 or 1e-9, top, it)
    return { y }
  end
  local L = {}
  if s.cerrada then                                -- K crece hasta un máximo cerca del techo y luego baja
    local _, yp = F.capacidad(d, s, 1)
    local fp, ft = f(yp), f(top)
    if fp <= 0 then
      L[1] = M.illinois(f, 1e-6 * top, yp, it)
      if ft > 0 then L[2] = M.illinois(f, yp, top) end
    end
    return L
  end
  for _, r in ipairs(M.raices(f, 1e-5 * top, top, s.t == 15 and 80 or 12, it)) do L[#L + 1] = r[1] end
  return L
end
function F.capacidad(d, s, S0)                    -- caudal máximo de una sección con tope y su tirante
  local n, ym, Km = 60, 0, 0
  local top = F.tope(s)
  for i = 1, n do local K = F.K(d, s, top * i / n); if K > Km then ym, Km = top * i / n, K end end
  local a, b = max(0, ym - top / n), min(top, ym + top / n)
  for _ = 1, 40 do
    local p, q = a + 0.382 * (b - a), a + 0.618 * (b - a)
    if F.K(d, s, p) > F.K(d, s, q) then b = q else a = p end
  end
  local y = (a + b) / 2
  Km = max(Km, (F.K(d, s, y)))
  return Km * sqrt(max(0, S0)), y
end
-- tirantes críticos (mínimos de E o de M): lista creciente
function F.critico(d, s, Q, it)
  -- (Fr² - 1)/(Fr² + 1): mismo cero que Fr² = 1 y acotada entre -1 y 1
  local function f(y) local q = F.fr2(d, s, Q, y); return q > 0 and (q - 1) / (q + 1) or -1 end
  local top = abre(s, f)
  if not s.ymax then return { (M.illinois(f, top > 0.25 and top / 2 or 1e-4 * top, top, it)) } end
  local a = 1e-3 * top
  while f(a) < 0 and a > 1e-7 * top do a = a / 4 end
  local L = {}
  for _, r in ipairs(M.raices(f, a, top, s.t == 15 and 60 or 24, it)) do if r[2] > 0 then L[#L + 1] = r[1] end end
  return L
end
-- solución de g(y) = 0 en la rama sub (y > yc) o super (y < yc); nil si no hay
function F.rama(s, g, yc, sub)
  if sub then
    local b = F.tope(s)
    if b then return M.illinois(g, yc, b) end
    b = 2 * yc
    local ga = g(yc)
    if ga == 0 then return yc end
    while g(b) * ga > 0 and b < 1e5 do b = 2 * b end
    return M.illinois(g, yc, b)
  end
  local a = yc / 2
  local gb = g(yc)
  if gb == 0 then return yc end
  while g(a) * gb > 0 and a > 1e-7 * yc do a = a / 2 end
  return M.illinois(g, a, yc)
end
-- conjugado: el otro tirante con la misma fuerza específica
function F.conjugado(d, s, Q, y, yc)
  local M0 = F.M(d, s, Q, y)
  return F.rama(s, function(x) return F.M(d, s, Q, x) - M0 end, yc, y < yc)
end
function F.alterno(d, s, Q, y, yc)
  local E0 = F.E(d, s, Q, y)
  return F.rama(s, function(x) return F.E(d, s, Q, x) - E0 end, yc, y < yc)
end

-- ---------------------------------------------------------------- escritura de resultados
local function u(c, v) return U.n(c, v) end
function F.escribe_geo(r, s, y, sub)              -- geometría en la memoria
  local A, P, T, I = s:geo(y)
  local f = S.formulas(s.t)
  local k = sub or ""
  r:ec("A" .. k, f[1], nil, A, "area"); r:ec("P" .. k, f[2], nil, P, "tir"); r:ec("T" .. k, f[3], nil, T, "tir")
  r:ec("R" .. k, "A/P", u("area", A) .. "/" .. u("tir", P), A / P, "tir")
  if T > 0 then r:ec("Dh" .. k, "A/T", u("area", A) .. "/" .. u("tir", T), A / T, "tir") end
  return A, P, T, I
end
-- propiedades y flujo en el tirante y: resultados y memoria. sinm = sin memoria
function F.resumen(r, d, s, Q, y, tit, sinm)
  local A, P, T, I = s:geo(y)
  if not sinm then
    r:tit((tit or "Sección") .. ", y = " .. U.t("tir", y))
    F.escribe_geo(r, s, y)
  end
  r:sec(tit or "Sección")
  r:dato("y", y, "tir"); r:dato("A", A, "area"); r:dato("P", P, "tir"); r:dato("T", T, "tir"); r:dato("R = A/P", A / P, "tir")
  if T > 0 then r:dato("Dh = A/T", A / T, "tir") end
  r:dato("ȳ", I / A, "tir", "centroide bajo la superficie")
  if not Q then return end
  local g, V = U.g(), Q / A
  local fr = sqrt(max(0, F.fr2(d, s, Q, y)))
  local al = F.alfa(d, s, y)
  r:dato("V", V, "vel"); r:dato("Froude", fr, nil, F.regimen(fr)); r:dato("V²/2g", al * V * V / 2 / g, "tir"); r:dato("E", F.E(d, s, Q, y), "tir")
  r:dato("M", F.M(d, s, Q, y), "prim", "fuerza específica")
  if not sinm then
    r:ec("V", "Q/A", u("q", Q) .. "/" .. u("area", A), V, "vel")
    if crit(d, s) == 1 then r:ec("Fr", "V/√(g·Dh/α)", nil, fr) else r:ec("Fr", crit(d, s) == 2 and "√(1 - dE/dy), con α(y)" or "√(1 - (dM/dy)/A), con β(y)", nil, fr) end
    r:ec("E", "y + α·V²/(2g)", u("tir", y) .. " + " .. u("tir", al * V * V / 2 / g), F.E(d, s, Q, y), "tir")
  end
  return fr
end
-- tabla de subsecciones de una sección natural
function F.subsecciones(r, d, s, y, Q)
  if s.t ~= 15 then return end
  local K, a, b, L = F.K(d, s, y)
  local T = {}
  for i, q in ipairs(L) do
    T[i] = { i, u("area", q.A), u("tir", q.P), u("tir", q.R or 0), d.l == 2 and "-" or U.num(q.n or 0, 4), U.num(q.K, 4), Q and u("q", Q * q.K / K) or "-" }
  end
  r:sec("Subsecciones"); r:tit("Subsecciones, y = " .. U.t("tir", y))
  r:tabla({ "Sub.", "A", "P", "R", "n", "K", "Q" }, T)
  r:dato("α", a); r:dato("β", b)
  r:ec("α", "Σ(K³/A²)/(ΣK³/ΣA²)", nil, a); r:ec("β", "Σ(K²/A)/(ΣK²/ΣA)", nil, b)
end
function F.iteraciones(r, it, nom, cant)
  if #it == 0 then return end
  local T = {}
  for i, q in ipairs(it) do if i <= 12 then T[i] = { q[1], U.n(cant or "tir", q[2], 7), U.num(q[3], 3) } end end
  r:txt("Iteraciones por falsa posición corregida (Illinois):")
  r:tabla({ "k", (nom or "y") .. " (" .. U.et(cant or "tir") .. ")", "f" }, T, "m")
end
-- S0 con signo, avisos comunes
function F.normal1(d, s, Q, S0)                   -- el menor tirante normal o nil
  local L = F.normal(d, s, Q, S0)
  return L[1], L[2]
end
function F.yc1(d, s, Q, alto)                     -- un crítico: el más bajo, o el más alto si alto
  local L = F.critico(d, s, Q)
  M.exige(#L > 0, "No hay tirante crítico dentro de la sección: el caudal no cabe.")
  return alto and L[#L] or L[1], L
end
return F
