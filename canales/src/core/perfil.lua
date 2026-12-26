-- core/perfil.lua - Flujo gradualmente variado: clasificación e integración del perfil. x crece aguas abajo.
local M = require("core.mate")
local U = require("ui.unidades")
local F = require("core.flujo")
local P = {}
local abs, max, min, sqrt = math.abs, math.max, math.min, math.sqrt
-- contexto: sección, tirantes normal y crítico (alto: rama subcrítica en secciones con varios yc)
function P.ctx(d, s, alto)
  local c = { d = d, s = s, Q = d.Q, S = d.S }
  c.yc = F.yc1(d, s, d.Q, alto)
  c.yn = d.S > 0 and F.normal(d, s, d.Q, d.S)[1] or nil
  return c
end
function P.f(c, y)                                 -- dy/dx
  return (c.S - F.Sf(c.d, c.s, c.Q, y)) / (1 - F.fr2(c.d, c.s, c.Q, y))
end
function P.clase(c, y)
  local yn, yc, S = c.yn, c.yc, c.S
  if S == 0 then return y > yc and "H2" or "H3" elseif S < 0 then return y > yc and "A2" or "A3" end
  if not yn then return y > yc and "M2" or "M3" end   -- el normal no cabe: se toma mayor que la sección
  if abs(yn - yc) < 2e-3 * yc then return y > yc and "C1" or "C3" end
  if yn > yc then return y > yn and "M1" or y > yc and "M2" or "M3" end
  return y > yc and "S1" or y > yn and "S2" or "S3"
end
P.dice = { M1 = "remanso: el tirante crece hacia aguas abajo", M2 = "caída: el tirante baja hacia el crítico", M3 = "chorro que crece hacia el resalto",
  S1 = "remanso después de un resalto", S2 = "caída: del crítico hacia el normal", S3 = "chorro que crece hacia el normal", C1 = "remanso en pendiente crítica", C3 = "chorro en pendiente crítica",
  H2 = "caída en fondo horizontal", H3 = "chorro en fondo horizontal", A2 = "caída en contrapendiente", A3 = "chorro en contrapendiente" }
-- paso estándar desde (x0, y0): n tramos de largo dx (con signo). Devuelve { {x, y, z, E, Sf, V} } y si se cortó en yc
function P.estandar(c, x0, y0, z0, dx, n, paso)
  local d, s, Q, yc = c.d, c.s, c.Q, c.yc
  local function fila(x, y, z) local A = s:geo(y); return { x, y, z, F.E(d, s, Q, y), F.Sf(d, s, Q, y), Q / A } end
  local L, sub = { fila(x0, y0, z0) }, y0 >= yc
  for i = 1, n do
    local a = L[#L]
    local z = a[3] - c.S * dx
    local H = a[3] + a[4] - a[5] * dx / 2
    local function g(y) return z + F.E(d, s, Q, y) + F.Sf(d, s, Q, y) * dx / 2 - H end
    if g(yc) > 0 then return L, true end            -- no hay energía: el perfil llega al crítico
    local y = F.rama(s, g, yc, sub)
    if not y then return L, true end
    L[#L + 1] = fila(a[1] + dx, y, z)
    if paso then paso(i / n) end
  end
  return L, false
end
-- paso directo entre y1 e y2 con n tramos iguales de tirante
function P.directo(c, y1, y2, n, trap)
  local d, s, Q = c.d, c.s, c.Q
  local L, x = {}, 0
  for i = 0, n do
    local y = y1 + (y2 - y1) * i / n
    local A = s:geo(y)
    local q = { 0, y, 0, F.E(d, s, Q, y), F.Sf(d, s, Q, y), Q / A }
    q.f = trap and 1 / P.f(c, y)
    if i > 0 then
      local a = L[i]
      q.dx = trap and (a.f + q.f) / 2 * (y - a[2]) or (q[4] - a[4]) / (c.S - (q[5] + a[5]) / 2)
      x = x + q.dx
    end
    q[1], q[3] = x, -c.S * x
    L[i + 1] = q
  end
  return L
end
-- comprueba que de y1 a y2 no se cruce ni el normal ni el crítico
function P.tramo(c, y1, y2)
  M.exige(abs(y1 - y2) > 1e-9, "El tirante final debe ser distinto del inicial.")
  local a, b = min(y1, y2), max(y1, y2)
  M.exige(not (a < c.yc * (1 - 1e-9) and b > c.yc * (1 + 1e-9)), "Entre los dos tirantes está el crítico (" .. U.t("tir", c.yc) .. "): el perfil no lo cruza.")
  M.exige(not (c.yn and a <= c.yn * (1 + 1e-9) and b >= c.yn * (1 - 1e-9)), "El perfil no alcanza ni cruza el tirante normal (" .. U.t("tir", c.yn or 0) .. "); use un valor cercano, por ejemplo 1 % de diferencia.")
end
return P
