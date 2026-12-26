-- core/canal.lua - Secciones de canal, tirantes notables y perfil de flujo con resalto. m, s.
--   sección c = { t = 1 rectangular, 2 trapecial, 3 triangular, 4 circular ; b, z, D }
local M = require("core.mate")
local C = { g = 9.81 }
local abs, max, min, sqrt, pi, sin, cos, acos = math.abs, math.max, math.min, math.sqrt, math.pi, math.sin, math.cos, math.acos
C.TIPOS = { "Rectangular", "Trapecial", "Triangular", "Circular" }

function C.geo(c, y)                                         -- A, P, T, profundidad del centroide·A
  if c.t == 4 then
    y = min(y, c.D * 0.999999)
    local th = 2 * acos(1 - 2 * y / c.D)
    local A = c.D ^ 2 / 8 * (th - sin(th))
    local R = c.D / 2
    local T = c.D * sin(th / 2)
    return A, R * th, T, T ^ 3 / 12 + A * (y - R)              -- momento del área respecto a la superficie
  end
  local b, z = c.t == 3 and 0 or c.b, c.t == 1 and 0 or c.z
  return (b + z * y) * y, b + 2 * y * sqrt(1 + z * z), b + 2 * z * y, b * y * y / 2 + z * y ^ 3 / 3
end
function C.ymax(c) return c.t == 4 and c.D * 0.9999 or 1000 end
-- caudal uniforme. met 1 Manning (coef n), 2 Chézy (coef C)
function C.Qn(c, y, S, coef, met)
  local A, P = C.geo(c, y)
  local R = A / P
  if met == 2 then return coef * A * sqrt(R * S) end
  return A * R ^ (2 / 3) * sqrt(S) / coef
end
function C.normal(c, Q, S, coef, met)
  if S <= 0 then return nil end
  local hi
  if c.t == 4 then hi = 0.938 * c.D; if C.Qn(c, hi, S, coef, met) < Q then return nil end
  else hi = 0.1; while C.Qn(c, hi, S, coef, met) < Q do hi = hi * 2; if hi > 1e5 then return nil end end end
  return M.raiz(function(y) return C.Qn(c, y, S, coef, met) - Q end, 1e-9, hi, 80)
end
function C.critico(c, Q)
  local function f(y) local A, _, T = C.geo(c, y); return Q * Q * T / (C.g * A ^ 3) - 1 end
  local hi = c.t == 4 and c.D * 0.9999 or 0.1
  if c.t ~= 4 then while f(hi) > 0 do hi = hi * 2 end elseif f(hi) > 0 then return nil end
  local lo = hi; while f(lo) < 0 do lo = lo / 2 end
  return M.raiz(f, lo, hi, 80)
end
function C.E(c, Q, y) local A = C.geo(c, y); return y + Q * Q / (2 * C.g * A * A) end
function C.Fr(c, Q, y) local A, _, T = C.geo(c, y); return Q / A / sqrt(C.g * A / T) end
function C.M(c, Q, y) local A, _, _, m = C.geo(c, y); return Q * Q / (C.g * A) + m end    -- fuerza específica
function C.Sf(c, Q, y, coef, met) local q = C.Qn(c, y, 1, coef, met); return (Q / q) ^ 2 end
local function alto(c, yc, f) if c.t == 4 then return c.D * 0.9999 end local h = 2 * yc; while f(h) < 0 do h = 2 * h; if h > 1e6 then return nil end end return h end
function C.alterno(c, Q, y)                                  -- otro tirante con la misma energía
  local yc, E = C.critico(c, Q), C.E(c, Q, y)
  local function f(u) return C.E(c, Q, u) - E end
  if abs(y - yc) < 1e-6 * yc then return yc end
  if y > yc then local lo = yc / 2; while f(lo) < 0 do lo = lo / 2 end return M.raiz(f, lo, yc, 80) end
  local hi = alto(c, yc, f); return hi and M.raiz(f, yc, hi, 80)
end
function C.conjugado(c, Q, y)
  local yc, F = C.critico(c, Q), C.M(c, Q, y)
  local function f(u) return C.M(c, Q, u) - F end
  if abs(y - yc) < 1e-6 * yc then return yc end
  if y > yc then local lo = yc / 2; while f(lo) < 0 do lo = lo / 2 end return M.raiz(f, lo, yc, 80) end
  local hi = alto(c, yc, f); return hi and M.raiz(f, yc, hi, 80)
end

-- Perfil con Q conocido en tramos { L, S, n }: rama subcrítica desde aguas abajo, supercrítica desde aguas arriba,
-- y en cada sección manda la de mayor fuerza específica. yu, yd: tirantes en los extremos (nil: crítico)
function C.perfil(c, Q, tr, yu, yd, paso)
  local yc = C.critico(c, Q)
  M.exige(yc, "El caudal no cabe en la sección.")
  local Lt = 0
  for _, t in ipairs(tr) do Lt = Lt + t.L end
  local X, Z, nn = { 0 }, { 0 }, {}
  for _, t in ipairs(tr) do
    local n = max(12, math.ceil(120 * t.L / Lt))
    for _ = 1, n do X[#X + 1] = X[#X] + t.L / n; Z[#Z + 1] = Z[#Z] - t.S * t.L / n; nn[#X - 1] = t.n end
  end
  local N = #X
  for i = 1, N do Z[i] = Z[i] - Z[N] end
  Z[N] = 0
  local function sf(y, i) return C.Sf(c, Q, y, nn[i], 1) end
  local ymx = C.ymax(c)
  local sub, sup = {}, {}
  sub[N] = max(yc, yd or yc)
  for i = N - 1, 1, -1 do
    local dx = X[i + 1] - X[i]
    local H = Z[i + 1] + C.E(c, Q, sub[i + 1]) + sf(sub[i + 1], i) * dx / 2
    local function f(y) return Z[i] + C.E(c, Q, y) - sf(y, i) * dx / 2 - H end
    if f(yc) >= 0 then sub[i] = yc
    else
      local hi = 1.5 * max(yc, sub[i + 1])
      while f(min(hi, ymx)) < 0 do M.exige(hi < ymx, "El agua no cabe en el conducto."); hi = hi * 1.5 end
      sub[i] = M.raiz(f, yc, min(hi, ymx), 50)
    end
    if paso and i % 10 == 0 then paso(0.5 * (N - i) / N) end
  end
  sup[1] = min(yc, yu or yc)
  for i = 2, N do
    local dx = X[i] - X[i - 1]
    local H = Z[i - 1] + C.E(c, Q, sup[i - 1]) - sf(sup[i - 1], i - 1) * dx / 2
    local function f(y) return Z[i] + C.E(c, Q, y) + sf(y, i - 1) * dx / 2 - H end
    if f(yc) >= 0 then sup[i] = yc
    else
      local lo = sup[i - 1]
      while f(lo) < 0 do lo = lo * 0.7 end
      sup[i] = M.raiz(f, lo, yc, 50)
    end
    if paso and i % 10 == 0 then paso(0.5 + 0.5 * i / N) end
  end
  local y, res, reg = {}, {}, {}
  for i = 1, N do
    local s = C.M(c, Q, sup[i]) > C.M(c, Q, sub[i]) * (1 + 1e-9)
    y[i] = s and sup[i] or sub[i]
    reg[i] = s
    if i > 1 and reg[i - 1] and not s and sub[i] > yc * 1.001 and sup[i - 1] < yc * 0.98 then res[#res + 1] = { i = i, x = X[i], y1 = sup[i - 1], y2 = sub[i] } end
  end
  return { X = X, Z = Z, y = y, yc = yc, res = res, sup = reg, L = Lt }
end
-- nombre del perfil: M1, S2, etc.
function C.clase(y, yn, yc, S)
  if S == 0 then return y > yc and "H2" or "H3" elseif S < 0 then return y > yc and "A2" or "A3" end
  if not yn then return "-" end
  local L = abs(yn - yc) < 0.01 * yc and "C" or yn > yc and "M" or "S"
  if abs(y - yn) < 0.005 * yn then return "uniforme" end
  local a, b = max(yn, yc), min(yn, yc)
  return L .. (y > a and "1" or y > b and "2" or "3")
end
return C
