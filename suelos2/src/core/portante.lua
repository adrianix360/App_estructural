-- core/portante.lua - Capacidad portante: factores N y factores de forma, profundidad e inclinación.
local M = require("core.mate")
local P = {}
local tan, sin, cos, exp, atan, sqrt, min, max, pi, RAD = math.tan, math.sin, math.cos, math.exp, math.atan, math.sqrt, math.min, math.max, math.pi, M.RAD
P.MET = { "Terzaghi", "Ecuación general (Das)", "Meyerhof", "Hansen", "Vesic", "Skempton (φ = 0)" }
-- Nγ de Terzaghi para φ = 0, 1, ... 50° (Kumbhojkar, 1993)
local NGT = { 0, 0.01, 0.04, 0.06, 0.10, 0.14, 0.20, 0.27, 0.35, 0.44, 0.56, 0.69, 0.85, 1.04, 1.26, 1.52, 1.82, 2.18, 2.59, 3.07, 3.64, 4.31, 5.09, 6.00, 7.08, 8.34,
  9.84, 11.60, 13.70, 16.18, 19.13, 22.65, 26.87, 31.94, 38.04, 45.41, 54.36, 65.27, 78.61, 95.03, 115.31, 140.51, 171.99, 211.56, 261.60, 325.34, 407.11, 512.84, 650.67, 831.99, 1072.80 }
function P.N(f, met)
  local a = f * RAD
  if met == 6 then return 5, 1, 0 end
  if met == 1 then
    local i = math.floor(f)
    local g0, g1 = NGT[i + 1], NGT[i + 2] or NGT[i + 1]
    local ng = i < 2 and g0 + (g1 - g0) * (f - i) or g0 * (g1 / g0) ^ (f - i)
    if f < 1e-9 then return 5.7, 1, 0 end
    local nq = exp(2 * (0.75 * pi - a / 2) * tan(a)) / (2 * cos(pi / 4 + a / 2) ^ 2)
    return (nq - 1) / tan(a), nq, ng
  end
  if f < 1e-9 then return pi + 2, 1, 0 end
  local nq = tan(pi / 4 + a / 2) ^ 2 * exp(pi * tan(a))
  local ng = met == 3 and (nq - 1) * tan(1.4 * a) or met == 4 and 1.5 * (nq - 1) * tan(a) or 2 * (nq + 1) * tan(a)
  return (nq - 1) / tan(a), nq, ng
end
-- o = { met, B, L (ancho y largo efectivos), B0 = ancho real, Df, c, f, q, g, i = inclinación (°), circ, franja, local = bool }
-- devuelve qu y una tabla con N, s, d, i
function P.qu(o)
  local met, B, L, f, c = o.met, min(o.B, o.L), max(o.B, o.L), o.f, o.c
  local r = { sc = 1, sq = 1, sg = 1, dc = 1, dq = 1, dg = 1, ic = 1, iq = 1, ig = 1 }
  if met == 6 then M.exige(f < 1e-6, "Skempton solo vale para φ = 0.") end
  if o.loc then c, f = 2 / 3 * c, atan(2 / 3 * tan(f * RAD)) / RAD end
  r.c, r.f = c, f
  local nc, nq, ng = P.N(f, met)
  r.nc, r.nq, r.ng = nc, nq, ng
  local a, bl, D = f * RAD, o.franja and 0 or B / L, o.Df / (o.B0 or o.B)
  local ta = tan(a)
  local cero = f < 1e-9
  if met == 1 then
    if o.circ then r.sc, r.sg = 1.3, 0.6 elseif not o.franja then r.sc, r.sg = 1 + 0.3 * bl, 1 - 0.2 * bl end
  elseif met == 6 then r.sc, r.dc = 1 + 0.2 * bl, 1 + 0.2 * min(2.5, D)
  elseif met == 3 then
    local kp = tan(pi / 4 + a / 2) ^ 2
    r.sc, r.dc = 1 + 0.2 * kp * bl, 1 + 0.2 * sqrt(kp) * D
    if f > 10 then r.sq, r.dq = 1 + 0.1 * kp * bl, 1 + 0.1 * sqrt(kp) * D; r.sg, r.dg = r.sq, r.dq end
  else
    r.sc = 1 + bl * nq / nc
    r.sq = 1 + bl * (met == 4 and sin(a) or ta)
    r.sg = max(0.6, 1 - 0.4 * bl)
    local k = D <= 1 and D or atan(D)
    r.dq = 1 + 2 * ta * (1 - sin(a)) ^ 2 * k
    r.dc = cero and 1 + 0.4 * k or met == 2 and r.dq - (1 - r.dq) / (nc * ta) or 1 + 0.4 * k
  end
  local function suma() return c * nc * r.sc * r.dc * r.ic + o.q * nq * r.sq * r.dq * r.iq + 0.5 * o.g * B * ng * r.sg * r.dg * r.ig end
  local i = o.i or 0
  if i > 0 and met ~= 1 and met ~= 6 then
    if met == 2 or met == 3 then
      r.ic = (1 - i / 90) ^ 2; r.iq = r.ic
      r.ig = i < f and (1 - i / f) ^ 2 or 0
    else                                                -- H/V = tan i; V = qu·A' en la falla (se itera)
      local t = tan(i * RAD)
      local m = (2 + bl) / (1 + bl)
      for _ = 1, 60 do
        local qu = max(1e-9, suma())
        local ic, iq, ig
        if cero then
          local h = qu * t
          ic = met == 5 and max(0, 1 - m * h / (max(c, 1e-9) * nc)) or 0.5 + 0.5 * sqrt(max(0, 1 - h / max(c, 1e-9)))
          iq, ig = 1, 1
        else
          local k = qu * t / (qu + c / ta)
          if met == 5 then iq, ig = max(0, 1 - k) ^ m, max(0, 1 - k) ^ (m + 1) else iq, ig = max(0, 1 - 0.5 * k) ^ 5, max(0, 1 - 0.7 * k) ^ 5 end
          ic = max(0, iq - (1 - iq) / (nc * ta))
        end
        r.ic, r.iq, r.ig = (r.ic + ic) / 2, (r.iq + iq) / 2, (r.ig + ig) / 2
      end
    end
  end
  r.tc, r.tq, r.tg = c * nc * r.sc * r.dc * r.ic, o.q * nq * r.sq * r.dq * r.iq, 0.5 * o.g * B * ng * r.sg * r.dg * r.ig
  r.qu = r.tc + r.tq + r.tg
  return r.qu, r
end
-- peso unitario medio bajo la base con el agua a dw bajo ella
function P.gamma(g, gs, gw, dw, B)
  if dw <= 0 then return gs - gw elseif dw < B then return gs - gw + dw / B * (g - (gs - gw)) end
  return g
end
return P
