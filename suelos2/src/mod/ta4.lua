-- mod/ta4.lua - Número de estabilidad de Taylor (círculo de fricción) y coeficientes m', n' de Bishop y Morgenstern, calculados.
local M = require("core.mate")
local T = require("core.talud")
local U = require("ui.unidades")
local G = require("ui.graf")
local sin, cos, tan, sqrt, max, min, asin, atan, RAD, pi = math.sin, math.cos, math.tan, math.sqrt, math.max, math.min, math.asin, math.atan, M.RAD, math.pi
local K = {}
-- círculo por el pie: cuerda a i con la horizontal, semiángulo t; H = γ = 1. Devuelve c/(γH) necesario
function K.pie(b, f, i, t, D)
  local si, ci, st, ct = sin(i), cos(i), sin(t), cos(t)
  local Lc = 1 / si
  local R = Lc / (2 * st)
  local xc, yc = Lc / 2 * ci - R * ct * si, Lc / 2 * si + R * ct * ci
  if D and yc - R < -(D - 1) - 1e-9 and xc > 0 then return nil end
  local A1 = R * R * (t - st * ct)
  local cg = 2 * R * st ^ 3 / (3 * (t - st * ct))
  local x1 = xc + cg * si
  local xb, xt = cos(b) / sin(b), ci / si
  local A2 = (xt - xb) / 2
  local W = A1 + A2
  local dx = (A1 * x1 + A2 * (xb + xt) / 3) / W - xc
  -- K: la resultante no es tangente al círculo de fricción sino a uno algo mayor (presión senoidal en el arco, Taylor)
  local Kr = math.abs(t - pi / 2) < 1e-3 and 4 / pi or (1 - (2 * t / pi) ^ 2) / ct
  local a, s = R * t / st, R * sin(f) * Kr
  if dx <= s then return nil end
  if s == 0 then return W * dx / (a * Lc), xc, yc, R end
  local q, p = a * a - s * s, dx * a - s * s * si
  local d = p * p - q * (dx * dx - s * s)
  if d < 0 or q <= 0 then return nil end
  return W * (p - sqrt(d)) / q / Lc, xc, yc, R
end
-- círculo profundo con φ = 0, tangente a la capa dura a D·H bajo la corona
function K.hondo(b, xc, yc, D)
  local R = yc + D - 1
  if yc < 1 or R * R - yc * yc < 0 then return nil end
  local x1, x2 = xc - sqrt(R * R - yc * yc), xc + sqrt(R * R - (yc - 1) ^ 2)
  local xb = cos(b) / sin(b)
  if x1 > 0 or x2 < xb then return nil end
  local function I(u) return -yc * u * u / 2 - (R * R - u * u) ^ 1.5 / 3 end
  local m = I(x2 - xc) - I(x1 - xc)
  if xb > 0 then local k = 1 / xb; m = m + k * (xb ^ 3 / 3 - xc * xb * xb / 2) end      -- ∫ y(x - xc) en el talud
  m = m + ((x2 - xc) ^ 2 - (xb - xc) ^ 2) / 2
  local th = asin((x2 - xc) / R) - asin((x1 - xc) / R)
  return m / (R * R * th), xc, yc, R
end
local function maximo(fn, a0, a1, b0, b1)
  local B = { -1 }
  for k = 1, 9 do
    local n = k == 1 and 14 or 4
    for i = 0, n do for j = 0, n do
      local a, b = a0 + (a1 - a0) * i / n, b0 + (b1 - b0) * j / n
      local v, x, y, R = fn(a, b)
      if v and v > B[1] then B = { v, x, y, R, a, b } end
    end end
    if B[1] < 0 then return nil end
    local da, db = (a1 - a0) / (k == 1 and 7 or 3), (b1 - b0) / (k == 1 and 7 or 3)
    a0, a1, b0, b1 = max(a0, B[5] - da / 1.2), min(a1, B[5] + da / 1.2), max(b0, B[6] - db / 1.2), min(b1, B[6] + db / 1.2)
  end
  return B
end
-- número de estabilidad m = c/(γH) y círculo crítico (para H = 1)
function K.m(bg, fg, D)
  local b, f = bg * RAD, fg * RAD
  if fg >= bg then return 0 end
  local lim = fg < 1e-6 and D or nil
  local P = maximo(function(i, t) return K.pie(b, f, i, t, lim) end, max(0.02, f * 0.5), b - 1e-3, 0.02, 1.5)
  if lim and lim > 1 then
    local xb = 1 / tan(b)
    local Q = maximo(function(x, y) return K.hondo(b, x, y, lim) end, -0.5, xb + 1, 1, 3 + 4 * lim)
    if Q and (not P or Q[1] > P[1]) then P = Q end
  end
  if not P then return 0 end
  return P[1], P
end
function K.fs(c, g, H, bg, fg, D)
  if fg < 1e-6 then return c / (g * H * K.m(bg, 0, D)) end
  local t = tan(fg * RAD)
  if c <= 0 then return t / tan(bg * RAD) end
  local a, b = t / tan(bg * RAD) * 1.0001, 60
  -- F creciente -> φd menor -> m mayor: h(F) = c/(γH m) - F cambia de signo una vez
  return M.raiz(function(F) local m = K.m(bg, atan(t / F) / RAD, D); if m <= 1e-9 then return 1 end; return c / (g * H * m) - F end, a, b, 32)
end
return {
  K = K,
  cod = "TA4", nom = "Taylor y Bishop-Morgenstern", que = "Número de estabilidad, m' y n'",
  datos = {
    { "met", "Método", { "Taylor", "Bishop-Morgenstern" }, 1 },
    { "bus", "Se busca", { "FS", "Altura para un FS", "Talud para un FS" }, 1, si = function(d) return d.met == 1 end },
    { "H", "Altura H", "long", 8, pos = true, si = function(d) return d.met == 2 or d.bus ~= 2 end }, { "b", "Talud β", "ang", 35, pos = true, max = 90, si = function(d) return d.met == 2 or d.bus ~= 3 end },
    { "g", "γ", "peso", 18, pos = true }, { "c", "c", "pres", 20, min = 0 }, { "f", "φ", "ang", 15, min = 0, max = 45, desc = "φ = 0: análisis no drenado con cu" },
    { "D", "Factor D", nil, 1.5, min = 1, max = 4, desc = "Capa dura a D·H bajo la corona", si = function(d) return d.met == 2 or d.f == 0 end },
    { "ru", "ru", nil, 0.25, min = 0, max = 0.7, si = function(d) return d.met == 2 end },
    { "FS", "FS buscado", nil, 1.5, pos = true },
  },
  modelo = function(g, d, v)
    local H = v and v.H or d.H
    local L = H / tan((v and v.b or d.b) * RAD)
    if d.b == 90 then L = 0 end
    local hondo = (d.met == 2 or d.f == 0) and d.D or 1.3
    g:mundo(-0.9 * H, L + 1.1 * H, -(hondo - 1) * H - 0.12 * H, H, { 2, 2, 8, 2 })
    local X = 99 * H
    g:pol({ -X, 0, 0, 0, L, H, X, H, X, -X, -X, -X }, G.SUELO[1])
    if d.met == 2 or d.f == 0 then g:rect(-X, -X, X, -(d.D - 1) * H, { 150, 150, 160 }) end
    g:linea({ -X, 0, 0, 0, L, H, X, H }, G.NEGRO)
    if v and v.C then
      local C, a = v.C, {}
      for k = 0, 80 do local x = C[1] + C[3] * (2 * k / 80 - 1); local y = C[2] - sqrt(max(0, C[3] ^ 2 - (x - C[1]) ^ 2)); local ys = x < 0 and 0 or x > L and H or L > 0 and x / L * H or 0; if y <= ys + 0.02 * H then a[#a + 1] = x; a[#a + 1] = min(y, ys) end end
      g:linea(a, G.ROJO, true)
    end
  end,
  calc = function(d, r, paso)
    M.exige(d.c > 0 or d.f > 0, "El suelo necesita c o φ.")
    local p = function(v) return U.n("pres", v) end
    if d.met == 1 then
      local F, H, b = d.FS, d.H, d.b
      r:tit("Número de estabilidad de Taylor")
      r:txt("m = cd/(γH). Se calcula con el círculo de fricción (radio K·R·sen φd, presión senoidal), buscando el círculo que exige más cohesión, en vez de leerlo del ábaco.")
      local t = tan(d.f * RAD)
      if d.bus == 1 then F = M.exige(K.fs(d.c, d.g, H, b, d.f, d.D), "FS mayor que 60 o sin solución.")
      elseif d.bus == 2 then
        M.exige(d.c > 0, "Con c = 0 la altura no influye: FS = tan φ/tan β.")
        local m = K.m(b, atan(t / F) / RAD, d.D)
        M.exige(m > 1e-9, "Con ese FS el talud es estable para cualquier altura (φd ≥ β).")
        H = d.c / F / (d.g * m)
      else
        M.exige(d.c > 0, "Con c = 0, use tan β = tan φ/FS.")
        local fd = atan(t / F) / RAD
        local obj = d.c / F / (d.g * H)
        M.exige(K.m(90, fd, d.D) > obj, "Aun con un corte vertical el FS es mayor que el buscado.")
        M.exige(K.m(max(5, fd + 0.05), fd, d.D) < obj, "Ni con taludes muy tendidos se llega a ese FS.")
        b = M.raiz(function(x) paso(0.5); return K.m(x, fd, d.D) - obj end, max(5, fd + 0.05), 90, 24)
      end
      paso(0.6)
      local fd = atan(t / F) / RAD
      local m, C = K.m(b, fd, d.D)
      if d.f > 0 then r:ec("φd", "atan(tan φ/FS)", "atan(tan " .. U.num(d.f) .. "°/" .. U.num(F) .. ")", fd, "ang") end
      r:ec("m", "para β = " .. U.num(b) .. "°" .. (d.f == 0 and ", D = " .. U.num(d.D) or ", φd = " .. U.num(fd) .. "°"), nil, m)
      if d.c > 0 then r:ec("cd", "m·γ·H", U.num(m) .. "·" .. U.n("peso", d.g) .. "·" .. U.n("long", H), m * d.g * H, "pres"); r:ec("FS", "c/cd, igual al de φ", p(d.c) .. "/" .. p(m * d.g * H), d.c / (m * d.g * H)) end
      r:sec("Taylor")
      r:dato("FS", F); r:dato("H", H, "long"); r:dato("β", b, "ang", "1 : " .. U.num(1 / tan(b * RAD), 3)); r:dato("m", m, nil, "c/(FS·γ·H)"); if d.f > 0 then r:dato("φd", fd, "ang") end
      local m1 = K.m(b, d.f, d.D)
      if d.c > 0 then
        if m1 > 1e-9 then r:dato("Altura crítica", d.c / (d.g * m1), "long", "FS = 1"); r:ec("Hcr", "c/(γ·m) con φd = φ", "m = " .. U.num(m1), d.c / (d.g * m1), "long") else r:dato("Altura crítica", "∞", nil, "φ ≥ β") end
      end
      if d.f == 0 then r:nota("Con φ = 0 y taludes de menos de 53° el círculo baja hasta la capa dura: m depende de D.") end
      if d.bus == 1 then r:cumple("FS = " .. U.num(F, 3) .. " ≥ " .. U.num(d.FS), F >= d.FS) end
      r:titular(d.bus == 1 and "FS = " .. U.num(F) or d.bus == 2 and "H = " .. U.t("long", H) or "β = " .. U.t("ang", b))
      local bs, ms = {}, {}
      for i = 0, 16 do bs[i + 1] = max(fd + 0.2, 10) + (90 - max(fd + 0.2, 10)) * i / 16; ms[i + 1] = K.m(bs[i + 1], fd, d.D); paso(0.65 + 0.35 * i / 16) end
      r.v = { F = F, H = H, b = b, m = m, fd = fd, bs = bs, ms = ms, C = C and { C[2] * H, C[3] * H, C[4] * H } }
    else
      M.exige(d.b < 80, "Bishop-Morgenstern: use taludes de menos de 80°.")
      local H, L = d.H, d.H / tan(d.b * RAD)
      local function mod(ru) return T.preparar({ X = { -4 * H - L, 0, L, 2 * L + 4 * H }, Y = { 0, 0, H, H }, e = { { yi = 0, yd = 0, g = d.g, gs = d.g, c = d.c, f = d.f } }, ru = ru, gw = 9.81, kh = 0 }) end
      local cot = 1 / tan(d.b * RAD)
      local filas, best = {}, nil
      local Ds = {}
      for _, q in ipairs({ 1, 1.25, 1.5 }) do if q <= d.D + 1e-9 then Ds[#Ds + 1] = q end end
      if Ds[#Ds] < d.D - 1e-9 then Ds[#Ds + 1] = d.D end
      for k, q in ipairs(Ds) do
        local o = { nx = 9, ny = 9, met = 1, n = 24, hmin = 0.03 * H, afinar = true, x0 = -0.3 * max(L, H), x1 = L + 0.2 * max(L, H), y0 = 1.05 * H, y1 = H + 2.4 * max(H, 0.6 * L),
          radios = function(x, y) local R = y + (q - 1) * H; if q == 1 then return { R, sqrt(x * x + y * y) } end; return { R } end }
        if q == 1 then local g0 = o.radios; o.radios = function(x, y) local a = g0(x, y); if x > 0 and a[2] > a[1] + 1e-9 then a[2] = nil end; return a end end
        local C0 = T.buscar(mod(0), o, function(x) paso((k - 1 + x / 2) / #Ds) end)
        local C1 = d.ru > 0 and T.buscar(mod(d.ru), o, function(x) paso((k - 0.5 + x / 2) / #Ds) end) or C0
        if C0 and C1 then
          local n1 = d.ru > 0 and (C0.F - C1.F) / d.ru or 0
          filas[#filas + 1] = { U.num(q), U.num(C0.F), d.ru > 0 and U.num(n1) or "-", U.num(C1.F) }
          if not best or C1.F < best.F then best = { F = C1.F, m = C0.F, n = n1, D = q, C = C1 } end
        end
      end
      M.exige(best, "No se encontró un círculo que deslice.")
      r:tit("Bishop y Morgenstern (1960)")
      r:txt("FS = m' - n'·ru. Los coeficientes se calculan con Bishop simplificado, con círculos tangentes a D·H, en vez de leerlos de las tablas.")
      r:ec("c'/(γH)", nil, p(d.c) .. "/(" .. U.n("peso", d.g) .. "·" .. U.n("long", H) .. ")", d.c / (d.g * H)); r:ec("cot β", nil, nil, cot)
      r:tabla({ "D", "m'", "n'", "FS" }, filas)
      r:ec("FS", "m' - n'·ru", U.num(best.m) .. " - " .. U.num(best.n) .. "·" .. U.num(d.ru), best.F)
      r:sec("Crítico"); r:dato("FS", best.F, nil, "D = " .. U.num(best.D)); r:dato("m'", best.m); r:dato("n'", best.n); r:dato("c'/(γH)", d.c / (d.g * H)); r:dato("Pendiente", U.num(cot, 3) .. " : 1")
      r:cumple("FS = " .. U.num(best.F, 3) .. " ≥ " .. U.num(d.FS), best.F >= d.FS)
      r:titular("FS = " .. U.num(best.F))
      r.v = { F = best.F, H = H, b = d.b, C = { best.C.xc, best.C.yc, best.C.R }, m = best.m, n = best.n }
    end
  end,
  vistas = {
    { "Talud y círculo crítico", function(g, d, v) require("mod.ta4").modelo(g, d, v) end },
    { "Número de estabilidad o FS(ru)", function(g, d, v)
      if d.met == 1 then g:xy({ s = { { x = v.bs, y = v.ms, nom = d.f > 0 and "φd = " .. U.num(v.fd, 3) .. "°" or "φ = 0, D = " .. U.num(d.D) } }, marcas = { { v.b, v.m, "m = " .. U.num(v.m, 3) } }, y0 = 0, ex = "β (°)", ey = "m", nx = "β", ny = "m" })
      else g:xy({ s = { { x = { 0, 0.7 }, y = { v.m, v.m - 0.7 * v.n } }, { x = { 0, 0.7 }, y = { 1, 1 }, c = G.ROJO, raya = true, nom = "FS = 1" } }, marcas = { { d.ru, v.F, "FS = " .. U.num(v.F, 3) } }, y0 = 0, ex = "ru", ey = "FS", nx = "ru", ny = "FS" }) end
    end },
  },
}
