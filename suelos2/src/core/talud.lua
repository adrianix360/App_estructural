-- core/talud.lua - Dovelas sobre superficie circular: Fellenius, Bishop simplificado y Janbu simplificado.
-- m = { X, Y = superficie (x creciente); e = { {yi, yd, g, gs, c, f}.. } (base de cada estrato en los extremos, la última sin límite);
--       ax, ay = línea de agua (nil si no hay); ru; gw; q, q1, q2 = sobrecarga entre q1 y q2; kh }
local M = require("core.mate")
local T = {}
local sqrt, asin, sin, cos, tan, abs, max, min, RAD = math.sqrt, math.asin, math.sin, math.cos, math.tan, math.abs, math.max, math.min, M.RAD
T.MET = { "Bishop simplificado", "Fellenius", "Janbu simplificado" }

local function ysup(m, x)
  local X, Y = m.X, m.Y
  for i = 2, #X do if x <= X[i] or i == #X then return Y[i - 1] + (Y[i] - Y[i - 1]) * (x - X[i - 1]) / (X[i] - X[i - 1]) end end
end
T.ysup = ysup
function T.ybase(m, i, x)
  local e, n = m.e[i], #m.X
  return e.yi + (e.yd - e.yi) * (x - m.X[1]) / (m.X[n] - m.X[1])
end
function T.yagua(m, x) return m.ax and min(M.interp(m.ax, m.ay, x), ysup(m, x)) or nil end
function T.preparar(m)
  for _, e in ipairs(m.e) do e.t = tan(e.f * RAD) end
  return m
end
-- cruces del arco inferior con la superficie: devuelve x1, x2 de la cuerda más ancha con suelo encima
local function cruces(m, xc, yc, R)
  local X, Y, c = m.X, m.Y, {}
  for i = 2, #X do
    local ax, ay, dx, dy = X[i - 1], Y[i - 1], X[i] - X[i - 1], Y[i] - Y[i - 1]
    local A, B, C = dx * dx + dy * dy, 2 * (dx * (ax - xc) + dy * (ay - yc)), (ax - xc) ^ 2 + (ay - yc) ^ 2 - R * R
    local D = B * B - 4 * A * C
    if D > 0 then
      D = sqrt(D)
      for s = -1, 1, 2 do
        local t = (-B + s * D) / (2 * A)
        if t > 1e-9 and t <= 1 + 1e-9 and ay + t * dy <= yc + 1e-9 then c[#c + 1] = ax + t * dx end
      end
    end
  end
  if #c < 2 then return end
  table.sort(c)
  local a, b, w = nil, nil, 0
  for i = 2, #c do
    local x = (c[i - 1] + c[i]) / 2
    local d = R * R - (x - xc) ^ 2
    if c[i] - c[i - 1] > w and d > 0 and yc - sqrt(d) < ysup(m, x) then a, b, w = c[i - 1], c[i], c[i] - c[i - 1] end
  end
  return a, b
end
-- dovelas de un círculo; devuelve la lista y el signo del deslizamiento
function T.dovelas(m, xc, yc, R, n)
  local a, b = cruces(m, xc, yc, R)
  if not a or b - a < 1e-6 then return end
  local L, w, sg, hm = {}, (b - a) / n, 0, 0
  local ne = #m.e
  for i = 1, n do
    local x = a + (i - 0.5) * w
    local yt = ysup(m, x)
    local yb = yc - sqrt(max(0, R * R - (x - xc) ^ 2))
    local h = max(0, yt - yb)
    if h > hm then hm = h end
    local yw = m.ax and min(M.interp(m.ax, m.ay, x), yt) or nil
    local W, My, top, ec = 0, 0, yt, m.e[ne]
    for k = 1, ne do
      local e = m.e[k]
      local bot = k == ne and yb or max(yb, min(top, T.ybase(m, k, x)))
      if bot < top then
        local sec = yw and max(0, top - max(yw, bot)) or top - bot
        local sat = top - bot - sec
        local p = sec * e.g + sat * e.gs
        W = W + p; My = My + p * (top + bot) / 2
        ec = e
      end
      top = bot
      if top <= yb + 1e-12 then break end
    end
    local yg = W > 0 and My / W or yb
    local Ws = W * w
    if m.q and m.q ~= 0 and x >= m.q1 and x <= m.q2 then W = W + m.q end
    W = W * w
    local u = m.ru and m.ru * Ws / w or yw and max(0, yw - yb) * m.gw or 0
    local s = (x - xc) / R
    L[i] = { x = x, b = w, W = W, Ws = Ws, u = u, c = ec.c, t = ec.t, f = ec.f, s = s, k = sqrt(max(1e-12, 1 - s * s)), yt = yt, yb = yb, yg = yg }
    sg = sg + W * s
  end
  return L, sg >= 0 and 1 or -1, hm
end
-- factor de seguridad. met: 1 Bishop, 2 Fellenius, 3 Janbu (con f0)
function T.fs(m, L, sg, xc, yc, R, met)
  local kh, D, N = m.kh or 0, 0, 0
  for i = 1, #L do
    local d = L[i]
    local s = d.s * sg
    if met == 3 then D = D + d.W * s / d.k + kh * d.Ws else D = D + d.W * s + kh * d.Ws * (yc - d.yg) / R end
    local l = d.b / d.k
    N = N + d.c * l + max(0, d.W * d.k - d.u * l - kh * d.Ws * s) * d.t
  end
  if D <= 1e-9 then return nil end
  local F = N / D
  if met == 2 then return F end
  if F <= 1e-6 then F = 1 end
  local ok = false
  for _ = 1, 60 do
    local S = 0
    for i = 1, #L do
      local d = L[i]
      local ma = d.k + d.s * sg * d.t / F
      if ma < 0.15 then ma = 0.15 end                   -- evita la división por valores casi nulos en el pie
      local r = (d.c * d.b + max(0, d.W - d.u * d.b) * d.t) / ma
      S = S + (met == 3 and r / d.k or r)
    end
    local Fn = S / D
    if abs(Fn - F) < 1e-6 * F then F = Fn; ok = true; break end
    F = Fn
    if F ~= F or F > 1e4 or F <= 0 then return nil end
  end
  if not ok then return nil end
  if met == 3 then
    -- f0: d/L de la cuerda y b1 según el tipo de suelo en la base
    local a, b = L[1], L[#L]
    local dx, dy = b.x - a.x, b.yb - a.yb
    local Lc, dm, cc, ff = sqrt(dx * dx + dy * dy), 0, false, false
    for i = 1, #L do
      local d = L[i]
      dm = max(dm, abs(dx * (d.yb - a.yb) - dy * (d.x - a.x)) / Lc)
      if d.c > 0 then cc = true end; if d.t > 0 then ff = true end
    end
    local b1 = not ff and 0.69 or not cc and 0.31 or 0.5
    local z = dm / Lc
    local f0 = 1 + b1 * (z - 1.4 * z * z)
    return F * f0, f0
  end
  return F
end
-- búsqueda del mínimo. o = { x0, x1, y0, y1, nx, ny, radios = fn(xc, yc) -> lista, hmin, met, n }
function T.buscar(m, o, paso)
  local best, mapa = { F = 1 / 0 }, {}
  local function prueba(xc, yc)
    local mf
    for _, R in ipairs(o.radios(xc, yc)) do
      if R > 0 then
        local L, sg, h = T.dovelas(m, xc, yc, R, o.n)
        if L and h >= o.hmin then
          local F = T.fs(m, L, sg, xc, yc, R, o.met)
          if F and F > 0 then
            if not mf or F < mf then mf = F end
            if F < best.F then best = { F = F, xc = xc, yc = yc, R = R } end
          end
        end
      end
    end
    return mf
  end
  local dx, dy = (o.x1 - o.x0) / max(1, o.nx - 1), (o.y1 - o.y0) / max(1, o.ny - 1)
  for j = 1, o.ny do
    for i = 1, o.nx do
      local xc, yc = o.x0 + (i - 1) * dx, o.y0 + (j - 1) * dy
      local F = prueba(xc, yc)
      if F then mapa[#mapa + 1] = { xc, yc, F } end
      paso(0.75 * ((j - 1) * o.nx + i) / (o.nx * o.ny))
    end
  end
  if best.F == 1 / 0 then return nil end
  if o.afinar then
    local hx, hy = dx / 2, dy / 2
    for k = 1, 14 do
      local bx, by, F0 = best.xc, best.yc, best.F
      for i = -1, 1 do for j = -1, 1 do if i ~= 0 or j ~= 0 then prueba(bx + i * hx, by + j * hy); paso(0.75 + 0.2 * k / 14) end end end
      if best.F >= F0 - 1e-7 then hx, hy = hx / 2, hy / 2 end
    end
  end
  return best, mapa
end
return T
